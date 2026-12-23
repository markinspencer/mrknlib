import argparse
import os
from pathlib import Path
import re
import shutil
import subprocess

ROOT = Path(__file__).resolve().parent.parent
BACKENDS = {"vulkan": "VULKAN", "d3d12": "D3D12"}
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
        replace(path, "#scope_file\n", "#scope_file\n\nstartup_probe_tripped: bool;\n")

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


def invoke(argv, output, allowed=0, env=None):
    with output.open("wb") as stream:
        result = subprocess.run(argv, cwd=output.parent, stdout=stream, stderr=subprocess.STDOUT,
                                env=env, timeout=90)
    if result.returncode != allowed:
        raise ValueError(f"{argv}: exit {result.returncode}, expected {allowed}. See {output}.")
    return output.read_text(encoding="utf-8", errors="replace")


def build(fixture, modules, backend, output):
    executable = output / f"{fixture}-{backend}.exe"
    invoke(["jaic", str(ROOT / f"verification/fixtures/{fixture}.jai"), "-import_dir",
            str(modules), "-exe", str(executable), "-", f"mrkn_backend={backend}"],
           output / f"build-{fixture}-{backend}.log")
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
        if active == "true":
            if native != (api, format_name, extent, device):
                raise ValueError(f"typed renderer differs from native swapchain for {step}")
        elif (format_name, extent, device) != ("NONE", "0x0", ""):
            raise ValueError(f"inactive query returned swapchain data for {step}")
        queries.append(step)

    if queries.count("startup-failed") != 1 or queries.count("closed") != 2 or queries.count("minimized") != 4:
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
    environment["MRKN_D3D12_DEBUG"] = "1"
    for backend, token in BACKENDS.items():
        binary = build("frames", probe / "modules", backend, probe)
        frames = probe / backend
        frames.mkdir()
        log = invoke([str(binary), backend], frames / "frames.log",
                     env={**environment, "MRKN_TEST_RENDERER_STARTUP": "1"})
        inspect_probe(log, token)

        binary = build("clear", renamed / "modules", backend, renamed)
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


if __name__ == "__main__":
    main()
