import argparse
import os
from pathlib import Path
import re
import shutil
import subprocess

ROOT = Path(__file__).resolve().parent.parent
BACKENDS = {"vulkan": "VULKAN", "d3d12": "D3D12"}
RENDERER_DECLARATION = "\nrenderer: Renderer;\n"
FORMATS = {"R8G8B8A8_UNORM": "RGBA8_UNORM", "B8G8R8A8_UNORM": "BGRA8_UNORM"}
RESULT = re.compile(r"RESULT (\S+) active (true|false) backend (\S+) format (\S+) extent (\d+x\d+) device \[(.*)\]")
NATIVE = re.compile(r"NATIVE swapchain (\S+) (\S+) (\d+x\d+) \[(.*)\]")


def replace(path, original, replacement):
    source = path.read_text(encoding="utf-8")
    if source.count(original) != 1:
        raise ValueError(f"{path}: expected one probe anchor {original.strip()}")
    path.write_text(source.replace(original, replacement), encoding="utf-8")


def trace_calls(path, calls):
    source = path.read_text(encoding="utf-8")
    for call in calls:
        source, found = re.subn(rf"^( +)([^\n]*\b{call}\([^\n]*)$",
                                rf'\1print("NATIVE call {call}\\n");\n\1\2', source, flags=re.MULTILINE)
        if found != 1:
            raise ValueError(f"{path}: expected one call to {call}, got {found}")
    path.write_text(source, encoding="utf-8")


def prepare_probe(modules):
    source = modules / "mrknlib"
    vulkan = source / "vulkan/module.jai"
    d3d12 = source / "d3d12/module.jai"
    for path, calls in (
        (vulkan, ("vkCreateDevice", "vkWaitForFences", "vkAcquireNextImageKHR")),
        (d3d12, ("D3D12CreateDevice", "ID3D12Fence_SetEventOnCompletion")),
    ):
        trace_calls(path, calls)
        replace(path, RENDERER_DECLARATION, RENDERER_DECLARATION + "startup_probe_tripped: bool;\n")

    startup_probe = """    if !startup_probe_tripped {
        startup_probe_tripped = true;
        return "Renderer startup probe.";
    }
"""
    begin_swapchain = "    result := vkCreateSwapchainKHR(device, *swap_info, null, *swapchain);\n"
    replace(vulkan, begin_swapchain, startup_probe + begin_swapchain)
    vk_swapchain_ok = '    if result != .SUCCESS return creation_failure("swapchain creation", result, *swapchain);\n'
    replace(vulkan, vk_swapchain_ok, vk_swapchain_ok + """
    native_device: VkPhysicalDeviceProperties;
    vkGetPhysicalDeviceProperties(physical, *native_device);
    print("NATIVE swapchain VULKAN % %x% [%]\\n", swap_info.imageFormat,
          swap_info.imageExtent.width, swap_info.imageExtent.height, to_string(native_device.deviceName));
""")
    read_adapter_name = "    if !Win.WideCharToMultiByte(Win.CP_UTF8, 0, xx info.Description.data, -1, adapter_name.data,"
    replace(d3d12, read_adapter_name, """
    native_adapter: DXGI_ADAPTER_DESC1;
    native_hr := IDXGIAdapter1_GetDesc1(adapter, *native_adapter);
    if native_hr < 0 return failure("native adapter probe GetDesc1", native_hr);
    native_name: [512] u8;
    if !Win.WideCharToMultiByte(Win.CP_UTF8, 0, xx native_adapter.Description.data, -1,
                               native_name.data, native_name.count, null, null) {
        return "Native adapter probe name conversion failed.";
    }
    print("NATIVE adapter [%]\\n", to_string(native_name));
""" + read_adapter_name)
    begin_swapchain = "    chain: *IDXGISwapChain1;\n"
    replace(d3d12, begin_swapchain, startup_probe + begin_swapchain)
    dxgi_swapchain_ok = "    renderer.swapchain_format = .RGBA8_UNORM;\n"
    replace(d3d12, dxgi_swapchain_ok, dxgi_swapchain_ok + """
    native_swapchain: DXGI_SWAP_CHAIN_DESC1;
    native_hr := IDXGISwapChain1_GetDesc1(xx renderer.swapchain, *native_swapchain);
    if native_hr < 0 return failure("native probe GetDesc1", native_hr);
    print("NATIVE swapchain D3D12 % %x% []\\n", native_swapchain.Format,
          native_swapchain.Width, native_swapchain.Height);
""")


def prepare_expiry_probe(vulkan, fixture):
    replace(vulkan, RENDERER_DECLARATION, RENDERER_DECLARATION + "acquisition_attempts, presentations: int;\n")
    acquire = "vkAcquireNextImageKHR(device, swapchain, 0xffffffffffffffff, acquired, acquisition, *index)"
    replace(vulkan, f"    result := {acquire};\n", f"""    acquisition_attempts += 1;
    result: VkResult;
    if acquisition_attempts == 2 || acquisition_attempts == 3 {{
        print("Simulated out-of-date acquisition %\\n", acquisition_attempts);
        result = .ERROR_OUT_OF_DATE_KHR;
    }} else {{
        result = {acquire};
        if acquisition_attempts == 4 && result == .SUCCESS {{
            print("Simulated suboptimal acquisition\\n");
            result = .SUBOPTIMAL_KHR;
        }}
    }}
""")
    present = '    accepted, reason := swapchain_result("presentation", result);\n'
    replace(vulkan, present, """    presentations += 1;
    if presentations == 3 && (result == .SUCCESS || result == .SUBOPTIMAL_KHR) {
        print("Simulated out-of-date status after native presentation\\n");
        result = .ERROR_OUT_OF_DATE_KHR;
    }
""" + present)
    replace(fixture, "main :: () {\n", """check_expired :: (step: string) {
    info := mrknlib.renderer_info();
    print("% active % backend % format % extent %x% device [%]\\n",
          step, info.active, info.backend, info.format, info.width, info.height, info.device_name);
    check(same_renderer(info, .{backend = .VULKAN}), step);
}

main :: () {
""")
    before_orange = "    reset_temporary_storage();\n"
    replace(fixture, before_orange, """    previous := mrknlib.renderer_info();
    previous.device_name = copy_string(previous.device_name);
    defer free(previous.device_name);
    ok, error = present_clear(.{r = 255, b = 255});
    check(!ok && !error, tprint("expected skipped clear, got % %", ok, error));
    check(capture.check_clear(title, "retained.bmp", .[17, 83, 211]), "last frame after skipped acquisition");
    check_expired("After out-of-date acquisition");

""" + before_orange)
    after_orange = '    check(capture.check_clear(title, "orange.bmp", .[229, 121, 34]), "second frame");\n'
    replace(fixture, after_orange, after_orange + """    check(same_renderer(mrknlib.renderer_info(), previous), "renderer metadata after suboptimal acquisition");

    target, reason := mrknlib.load_render_texture(1, 1);
    check(target.id != 0 && !reason, reason);
    owner: mrknlib.FrameOwner;
    owner, error = mrknlib.begin_frame(.{r = 255, b = 255});
    check(owner.status == .READY && !error, error);
    ok, error = mrknlib.begin_texture_mode(target);
    check(ok && !error, error);
    ok, error = mrknlib.clear_background(.{39, 170, 99, 255});
    check(ok && !error, error);
    ok, error = mrknlib.end_texture_mode();
    check(ok && !error, error);
    _, error, ok = mrknlib.end_frame(owner);
    check(!ok && !error, tprint("expected unpresented target frame, got % %", ok, error));
    check_expired("After out-of-date presentation");

    owner, error = mrknlib.begin_frame(.{});
    check(owner.status == .READY && !error, error);
    ok, error = mrknlib.draw_texture(target.texture, .{0, 0, 1, 1}, .{0, 0, 400, 240}, .{}, 0);
    check(ok && !error, error);
    _, error, ok = mrknlib.end_frame(owner);
    check(ok && !error, error);
    check(same_renderer(mrknlib.renderer_info(), previous), "renderer metadata after recreation");
    check(capture.check_clear(title, "target.bmp", .[39, 170, 99]), "submitted target after recreation");
    check(mrknlib.unload_render_texture(target), "release submitted target");
""")


def invoke(argv, output, allowed=0, env=None):
    with output.open("wb") as stream:
        result = subprocess.run(argv, cwd=output.parent, stdout=stream, stderr=subprocess.STDOUT,
                                env=env, timeout=90)
    if result.returncode != allowed:
        raise ValueError(f"{argv}: exit {result.returncode}, expected {allowed}. See {output}.")
    return output.read_text(encoding="utf-8", errors="replace")


def build(fixture, modules, backend, output):
    executable = output / f"{fixture.stem}-{backend}.exe"
    invoke(["jaic", str(fixture), "-import_dir",
            str(modules), "-exe", str(executable), "-", f"mrkn_backend={backend}"],
           output / f"build-{fixture.stem}-{backend}.log")
    return executable


def inspect_probe(log, backend):
    rows = log.splitlines()
    native = None
    adapter = None
    queries = []
    for index, row in enumerate(rows):
        if row.startswith("NATIVE adapter [") and row.endswith("]"):
            adapter = row.removeprefix("NATIVE adapter [")[:-1]
        match = NATIVE.fullmatch(row)
        if match:
            api, format_name, extent, device = match.groups()
            native = (api, FORMATS[format_name], extent, adapter if api == "D3D12" else device)
        if not row.startswith("QUERY "):
            continue

        result = RESULT.fullmatch(rows[index + 1])
        if not result:
            raise ValueError(f"native work during renderer query or missing result: {row}")
        step, active, api, format_name, extent, device = result.groups()
        if row != f"QUERY {step}" or api != backend:
            raise ValueError(f"unexpected typed renderer for {row}: {result.group()}")
        if step in {"minimized", "minimized-skips"} and active != "true":
            raise ValueError(f"{backend}: {step} lost the active swapchain")
        if active == "true":
            if native != (api, format_name, extent, device):
                raise ValueError(f"typed renderer differs from native swapchain for {step}")
        elif (format_name, extent, device) != ("NONE", "0x0", ""):
            raise ValueError(f"inactive query returned swapchain data for {step}")
        queries.append(step)

    counts = {"startup-failed": 1, "closed": 2, "minimized": 4, "minimized-skips": 4}
    if any(queries.count(step) != count for step, count in counts.items()):
        raise ValueError("startup failure, close, or minimize checks missing")
    for call in ("vkCreateDevice", "vkWaitForFences") if backend == "VULKAN" else (
            "D3D12CreateDevice", "ID3D12Fence_SetEventOnCompletion"):
        if f"NATIVE call {call}" not in rows:
            raise ValueError(f"missing native control call {call}")
    if not any(row.startswith("PASS ") and row.endswith(" frame cycles") for row in rows):
        raise ValueError("missing frame cycle success")


def main():
    parser = argparse.ArgumentParser(description="Check typed renderer diagnostics on both Windows backends.")
    parser.add_argument("output", type=Path)
    args = parser.parse_args()
    output = args.output.resolve()
    output.mkdir(parents=True)
    probe = output / "probe"
    renamed = output / "renamed"
    for variant in (probe, renamed):
        variant.mkdir()
        shutil.copytree(ROOT / "modules", variant / "modules")

    prepare_probe(probe / "modules")
    replace(renamed / "modules/mrknlib/renderer_types/module.jai", 'then "Vulkan" else "Direct3D 12"',
            'then "Desktop graphics A" else "Desktop graphics B"')
    environment = dict(os.environ)
    environment["VK_INSTANCE_LAYERS"] = "VK_LAYER_KHRONOS_validation"
    environment["VK_LAYER_VALIDATE_SYNC"] = "1"
    environment["VK_KHRONOS_VALIDATION_REPORT_FLAGS"] = "error,warn,info"
    environment["MRKN_D3D12_DEBUG"] = "1"
    fixtures = ROOT / "verification/fixtures"
    for backend, token in BACKENDS.items():
        binary = build(fixtures / "frames.jai", probe / "modules", backend, probe)
        frames = probe / backend
        frames.mkdir()
        log = invoke([str(binary), backend], frames / "frames.log",
                     env={**environment, "MRKN_TEST_RENDERER_STARTUP": "1"})
        inspect_probe(log, token)

        binary = build(fixtures / "clear.jai", renamed / "modules", backend, renamed)
        captures = renamed / backend
        captures.mkdir()
        log = invoke([str(binary), backend], captures / "clear.log", env=environment)
        label = "Desktop graphics A" if backend == "vulkan" else "Desktop graphics B"
        if label not in log or not all((captures / name).is_file() for name in ("blue.bmp", "orange.bmp")):
            raise ValueError(f"{backend}: renamed display label or visible frames missing")
        opposite = "d3d12" if backend == "vulkan" else "vulkan"
        log = invoke([str(binary), opposite], captures / "wrong-backend.log", allowed=1, env=environment)
        if "FAIL expected" not in log or label not in log:
            raise ValueError(f"{backend}: wrong backend did not fail with the renamed label")
        print(f"PASS {backend} native renderer data, startup retry, and label controls")

    expiry = output / "expiry"
    shutil.copytree(ROOT / "modules", expiry / "modules")
    shutil.copytree(fixtures, expiry / "fixtures")
    expiry_fixture = expiry / "fixtures/clear.jai"
    prepare_expiry_probe(expiry / "modules/mrknlib/vulkan/module.jai", expiry_fixture)
    invoke(["powershell.exe", "-NoProfile", "-File", str(ROOT / "tools/build-shaders.ps1"),
            "-Backend", "vulkan", "-OutputDirectory", str(expiry)], expiry / "build-shaders.log")
    binary = build(expiry_fixture, expiry / "modules", "vulkan", expiry)
    log = invoke([str(binary), "vulkan"], expiry / "clear.log", env=environment)
    for marker in ("Simulated out-of-date acquisition 2", "Simulated out-of-date acquisition 3",
                   "Simulated suboptimal acquisition", "Simulated out-of-date status after native presentation"):
        if marker not in log.splitlines():
            raise ValueError(f"Vulkan expiry probe did not reach {marker!r}")
    print("PASS vulkan skipped acquisition, suboptimal recovery, and target after swapchain expiry")


if __name__ == "__main__":
    main()
