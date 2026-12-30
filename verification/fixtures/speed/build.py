import argparse
import json
import os
from pathlib import Path
import shutil
import struct
import subprocess


HERE = Path(__file__).resolve().parent
ROOT = HERE.parents[2]
BACKENDS = ("vulkan", "raylib", "d3d12")


def hook(source, anchor, before="", after=""):
    if source.count(anchor) != 1:
        raise ValueError(f"Review the timing boundary at {anchor!r}")
    return source.replace(anchor, before + anchor + after)


def probe(modules, backend, gpu):
    path = modules / "mrknlib" / backend / "module.jai"
    source = (ROOT / "modules/mrknlib" / backend / "module.jai").read_text()
    fence = '    result := wait_for_frame();\n    if result != .SUCCESS return failure("frame fence wait", result);'
    idle = "    work = .IDLE;"
    if gpu:
        begin = "begin_timer(image.framebuffer)" if backend == "vulkan" else "begin_timer()"
        source = hook(source, "    if lists.mesh_draws.count record_mesh_copies();", f"    {begin};\n")
        if backend == "vulkan":
            source = hook(source, fence, after="\n    read_timer();")
            source = hook(source, "    wait_stage: VkPipelineStageFlags = .COLOR_ATTACHMENT_OUTPUT_BIT;", "    end_timer();\n")
            source = hook(source, "        vkDestroyDevice(device, null);", "        if timer vkDestroyQueryPool(device, timer, null);\n")
        else:
            source = hook(source, idle, "    read_timer();\n")
            source = hook(source, "    move(buffer, .PRESENT);", after="\n    end_timer();")
            source = hook(source, "    release(commands);", "    release(results);\n    release(timer);\n")
        path.write_text(source + "\n" + (HERE / f"{backend}.jai").read_text())
        return
    submitted = "    speed.submitted = speed.now();\n"
    wait = "    waiting := speed.now();\n"
    waited = "\n    speed.waited += speed.now() - waiting;"
    if backend == "vulkan":
        source = hook(source, fence, wait, waited)
        source = hook(source, "    result := vkAcquireNextImageKHR(device, swapchain, 0xffffffffffffffff, acquired, acquisition, *index);",
                      wait, waited)
        source = hook(source, "    result = vkQueuePresentKHR(queue, *presentation);", submitted)
    else:
        source = hook(source, "    completed := ID3D12Fence_GetCompletedValue(fence);", wait)
        source = hook(source, idle, waited.lstrip("\n") + "\n")
        source = hook(source, "    hr := IDXGISwapChain_Present(", submitted)
    path.write_text(source + '\nspeed :: #import "speed_clock";\n')


def reference(src, modules, build):
    if '#define RAYLIB_VERSION  "6.2"' not in (src / "raylib.h").read_text():
        raise ValueError("Supply the raylib 6.2 src directory")
    jacket = Path(shutil.which("jaic")).parent
    bindings = modules / "ReleaseRaylib"
    shutil.copytree(jacket / "stdlib/Extensions/Raylib", bindings)
    declarations = bindings / "declarations.jai"
    api = declarations.read_text(encoding="utf8")
    api = api.replace('#library,system "raylib"', '#library,system "speed62"')
    declarations.write_text(api.replace("CloseWindow ::", "SpeedCloseWindow ::"), encoding="utf8")
    units = ["rcore", "rshapes", "rtextures", "rtext", "rglfw"]
    sources = [src / f"{unit}.c" for unit in units] + [HERE / "audio.c", HERE / "models.c"]
    flags = ["cl", "/nologo", "/c", "/O2", "/MD", "/DNDEBUG", "/DPLATFORM_DESKTOP", "/DGRAPHICS_API_OPENGL_33",
             "/D_CRT_SECURE_NO_WARNINGS", f"/I{src}"]
    subprocess.run([*flags, "/DCloseWindow=SpeedCloseWindow", f"/I{src}/external/glfw/include", f"/I{src}/external/glfw/deps/mingw",
                    *sources], cwd=build, check=True)
    objects = [file.with_suffix(".obj").name for file in sources]
    subprocess.run(["lib", "/nologo", "/out:speed62.lib", *objects], cwd=build, check=True)
    extra = build / "extra"
    extra.mkdir(exist_ok=True)
    subprocess.run([*flags, "/DSUPPORT_FILEFORMAT_JPG=1", "/DSUPPORT_FILEFORMAT_FLAC=1",
                    src / "rtextures.c", HERE / "audio.c"], cwd=extra, check=True)
    subprocess.run(["lib", "/nologo", "/out:speed62.lib", *(obj if obj in ("audio.obj", "rtextures.obj") else build / obj
                                                           for obj in objects)], cwd=extra, check=True)


def grid(folder):
    points = [(x, y, 0) for y in range(33) for x in range(33)]
    corners = []
    for y in range(32):
        for x in range(32):
            i = y * 33 + x
            corners.extend((i, i+1, i+34, i, i+34, i+33))
    with (folder / "grid.obj").open("w") as file:
        for x, y, z in points:
            print("v", x, y, z, file=file)
        for i in range(0, len(corners), 3):
            print("f", *(j+1 for j in corners[i:i+3]), file=file)
    data = b"".join(struct.pack("<fff", *point) for point in points)
    indices = struct.pack(f"<{len(corners)}H", *corners)
    (folder / "grid.bin").write_bytes(data + indices)
    model = {"asset": {"version": "2.0"}, "scene": 0, "scenes": [{"nodes": [0]}], "nodes": [{"mesh": 0}],
             "meshes": [{"primitives": [{"attributes": {"POSITION": 0}, "indices": 1}]}],
             "buffers": [{"uri": "grid.bin", "byteLength": len(data) + len(indices)}],
             "bufferViews": [{"buffer": 0, "byteLength": len(data)},
                             {"buffer": 0, "byteOffset": len(data), "byteLength": len(indices)}],
             "accessors": [{"bufferView": 0, "componentType": 5126, "count": len(points), "type": "VEC3",
                            "min": [0, 0, 0], "max": [32, 32, 0]},
                           {"bufferView": 1, "componentType": 5123, "count": len(corners), "type": "SCALAR"}]}
    (folder / "grid.gltf").write_text(json.dumps(model))


def offline(out, backend):
    package = out / backend
    package.mkdir(exist_ok=True)
    for name in (["offline", "extra"] if backend == "raylib" else ["offline"]):
        env = os.environ.copy()
        if name == "extra":
            env["LIB"] = str(out / "build/extra") + ";" + env["LIB"]
        subprocess.run(["jaic", HERE / "offline.jai", "-o", "-no_debug_info", "-import_dir", out / "modules",
                        "-exe", f"{name}.exe", "-", "raylib" if backend == "raylib" else f"mrkn_backend={backend}"],
                       cwd=package, check=True, env=env)
    if backend == "vulkan":
        inputs = out / "inputs"
        inputs.mkdir(exist_ok=True)
        grid(inputs)
        for ext in ("mp3", "flac", "ogg"):
            shutil.copy2(HERE.parent / f"tones/seconds.{ext}", inputs)
        subprocess.run([package / "offline.exe", inputs, "make"], cwd=ROOT, check=True)


def build_programs(out, src):
    out.mkdir(parents=True)
    modules = out / "modules"
    build = out / "build"
    build.mkdir(parents=True, exist_ok=True)
    os.environ["LIB"] = str(build) + ";" + os.environ["LIB"]
    shutil.copytree(ROOT / "modules/mrknlib", modules / "mrknlib", ignore=shutil.ignore_patterns("*.dll"))
    (modules / "speed_clock").mkdir(exist_ok=True)
    shutil.copyfile(HERE / "clock.jai", modules / "speed_clock/module.jai")
    reference(src, modules, build)
    for backend in BACKENDS:
        package = out / backend
        offline(out, backend)
        options = ["raylib"] if backend == "raylib" else [f"mrkn_backend={backend}"]
        if backend != "raylib":
            subprocess.run(["powershell", "-NoProfile", "-File", ROOT / "tools/build-shaders.ps1", "-Backend", backend,
                            "-OutputDirectory", package], cwd=build, check=True)
            for folder in ["shader_compiler", "shader_translator"][:1 if backend == "vulkan" else 2]:
                for file in (ROOT / "modules/mrknlib" / folder).glob("*.dll"):
                    shutil.copy2(file, package)
        for name in ("pictures", "speed", "gpu", "plain"):
            flags = options.copy()
            if name == "pictures":
                flags.append("pictures")
            if name in ("speed", "gpu"):
                flags.append(name)
                if backend != "raylib":
                    probe(modules, backend, name == "gpu")
            imports = ROOT / "modules" if name == "plain" and backend != "raylib" else modules
            subprocess.run(["jaic", HERE / "speed.jai", "-o", "-no_debug_info", "-import_dir", imports,
                            "-exe", f"{name}.exe", "-", *flags], cwd=package, check=True)
        imports = subprocess.check_output(["dumpbin", "/dependents", "plain.exe"], cwd=package)
        (package / "imports.txt").write_bytes(imports)


if __name__ == "__main__":
    parser = argparse.ArgumentParser()
    parser.add_argument("out", type=Path)
    parser.add_argument("src", type=Path)
    args = parser.parse_args()
    build_programs(args.out.resolve(), args.src.resolve())
