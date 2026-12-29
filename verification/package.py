import argparse
import csv
from hashlib import sha256
import os
from pathlib import Path
import re
import shutil
import struct
import subprocess

from compare.metadata import SHADER_SETS

ROOT = Path(__file__).resolve().parents[1]
FORMATS = {"vulkan": ("shaders", "spv", "Vulkan SPIR-V"), "d3d12": ("dxil", "dxil", "Direct3D 12 DXIL")}
POWERSHELL = ("powershell.exe", "-NoProfile", "-File")
NATIVE_LIBRARIES = (
    ("package_c_library.c", "/MD", "text of the C library", False),
    ("package_c_library.c", "/MT", "text of the C library", False),
    ("package_cpp_library.cpp", "/MD", "text of the C++ library", True),
    ("package_cpp_library.cpp", "/MT", "text of the C++ library", None),
    ("package_own_memcpy.c", "/MD", "text of a library with its own memcpy", None),
    ("package_exception_library.cpp", "/MD", "text of a DLL that sees the exception", None),
)
EXCEPTION_DLL = "package_exception_dll"
RUNTIME_FILE = re.compile(r"^ +((?:vcruntime|msvcp|msvcr|vccorlib|concrt|vcomp|vcamp|mfcm?|atl)\d\w*\.dll)$", re.IGNORECASE | re.MULTILINE)


def require(condition, failure):
    if not condition:
        raise RuntimeError(failure)


def command(args, *, cwd, log, expected_exit=0, env=None):
    result = subprocess.run(args, cwd=cwd, env=env, stdout=subprocess.PIPE, stderr=subprocess.STDOUT,
                            timeout=120, text=True, errors="replace")
    log.write_text(subprocess.list2cmdline([str(arg) for arg in args]) + "\n" + result.stdout, encoding="utf-8")
    require(result.returncode == expected_exit, f"exit {result.returncode}, expected {expected_exit}. See {log}")
    return result.stdout


def tree(directory):
    return {path.relative_to(directory).as_posix(): sha256(path.read_bytes()).hexdigest() if path.is_file() else None
            for path in directory.rglob("*")}


def tile(path, rgb):
    path.parent.mkdir(parents=True, exist_ok=True)
    pixels = bytes((*reversed(rgb), 0))
    path.write_bytes(struct.pack("<2sIHHI", b"BM", 54 + len(pixels), 0, 0, 54)
                     + struct.pack("<IiiHHIIiiII", 40, 1, 1, 1, 24, 0, len(pixels), 0, 0, 0, 0)
                     + pixels)


def check_shaders(package, backend):
    directory, extension, _ = FORMATS[backend]
    shader_dir = package / directory
    expected_shaders = {f"{module}.{extension}" for modules in SHADER_SETS.values() for module in modules}
    expected_shaders.update(f"{name}.sha256" for name in SHADER_SETS)
    files = {path.name for path in shader_dir.iterdir()}
    require(files == expected_shaders, f"incomplete or unexpected shader files: {files ^ expected_shaders}")
    for name, modules in SHADER_SETS.items():
        hashes = b"".join(sha256((shader_dir / f"{module}.{extension}").read_bytes()).digest() for module in modules)
        require((shader_dir / f"{name}.sha256").read_bytes() == hashes, f"incorrect shader digests for {shader_dir / name}")


def libraries(package):
    return {"SDL3.dll"} if b"SDL3.dll" in (package / "main.exe").read_bytes() else set()


def runtime_files(package):
    programs = [*package.glob("*.exe"), *package.glob("*.dll")]
    imports = subprocess.check_output(["dumpbin.exe", "/nologo", "/dependents", *programs], text=True, errors="replace")
    return set(RUNTIME_FILE.findall(imports))


def check_needs_no_runtime(package):
    needed = runtime_files(package)
    require(not needed, f"{package} needs {needed} of the Visual C++ runtime")


def check_without_window(library, project, launch, logs, includes_notice):
    project.mkdir()
    shutil.copyfile(ROOT / "verification" / "fixtures" / "package_without_window.jai", project / "main.jai")
    expected_files = {".mrknlib-project", "main.exe"} | ({"FreeType-NOTICE.txt"} if includes_notice else set())
    for backend in FORMATS:
        package = project / backend
        command([*POWERSHELL, library / "tools/build-project.ps1", "-Source", "main.jai", "-Backend", backend,
                 "-OutputDirectory", package.name], cwd=project, log=logs / f"{backend}-without-window-build.log")
        files = {path.name for path in package.iterdir()}
        require(files == expected_files, f"{backend} package without a window contains {files}")
        check_needs_no_runtime(package)
        output = command([package / "main.exe"], cwd=launch, log=logs / f"{backend}-without-window.log")
        require("PASS without a window {230, 41, 55, 255}" in output, f"wrong output: {output}")


def check_kept_runtime(library, project, launch, logs):
    project.mkdir()
    source = project / "Space [x64].jai"
    shutil.copyfile(ROOT / "verification" / "fixtures" / "package_without_window.jai", source)
    for case, options, needs_runtime in (("brackets", [], False), ("kept-runtime", ["-KeepRuntime"], True)):
        build = command([*POWERSHELL, library / "tools/build-project.ps1", "-Source", source.name, *options],
                        cwd=project, log=logs / f"{case}-build.log")
        needed = runtime_files(project / "build")
        require(bool(needed) == needs_runtime, f"{case} needs {needed} of the Visual C++ runtime")
        require(all(name in build for name in needed), f"the build of {case} does not name {needed}")
        output = command([project / "build" / "Space [x64].exe"], cwd=launch, log=logs / f"{case}.log")
        require("PASS without a window {230, 41, 55, 255}" in output, f"wrong output of {case}: {output}")


def check_native_libraries(library, project, launch, logs):
    fixtures = ROOT / "verification" / "fixtures"
    project.mkdir()
    shutil.copyfile(fixtures / "package_native_library.jai", project / "main.jai")
    dlls = project / "dlls"
    dlls.mkdir()
    command(["cl.exe", "/nologo", "/O2", "/EHsc", "/LD", "/MD", fixtures / f"{EXCEPTION_DLL}.cpp"],
            cwd=dlls, log=logs / f"{EXCEPTION_DLL}.log")
    for source, runtime, text, needs_runtime in NATIVE_LIBRARIES:
        case = f"{Path(source).stem}-{runtime[1:]}"
        native = project / f"{case}-library"
        native.mkdir()
        command(["cl.exe", "/nologo", "/O2", "/EHsc", "/c", runtime, fixtures / source, "/Fonative_library.obj"],
                cwd=native, log=logs / f"{case}-compile.log")
        command(["lib.exe", "/nologo", "native_library.obj"], cwd=native, log=logs / f"{case}-library.log")
        build = command([*POWERSHELL, library / "tools/build-project.ps1", "-Source", "main.jai", "-OutputDirectory", case],
                        cwd=project, log=logs / f"{case}-build.log", env=os.environ | {"LIB": f"{native};{dlls};{os.environ['LIB']}"})
        needed = runtime_files(project / case)
        require(needs_runtime in (None, bool(needed)), f"{case} needs {needed} of the Visual C++ runtime")
        require(all(name in build for name in needed), f"the build of {case} does not name {needed}")
        shutil.copy(dlls / f"{EXCEPTION_DLL}.dll", project / case)
        output = command([project / case / "main.exe"], cwd=launch, log=logs / f"{case}.log")
        for expected in ("PASS with a native library {230, 41, 55, 255} 37", text):
            require(expected in output, f"wrong output of {case}: {output}")


def check_build_code(library, project, launch, logs):
    fixtures = ROOT / "verification" / "fixtures"
    project.mkdir()
    shutil.copyfile(fixtures / "package_build_code.jai", project / "main.jai")
    shutil.copy(fixtures / "package_without_window.jai", project)
    command([*POWERSHELL, library / "tools/build-project.ps1", "-Source", "main.jai"], cwd=project, log=logs / "build-code-build.log")
    program = project / "build" / "main.exe"
    require(program.read_bytes().endswith(b"changed by the build code"), f"{program} lost the change of its build code")
    output = command([program], cwd=launch, log=logs / "build-code.log")
    require("PASS without a window {230, 41, 55, 255}" in output, f"wrong output: {output}")


def check_own_shader(library, project, launch, logs, includes_notice, build_only):
    project.mkdir()
    shutil.copyfile(ROOT / "verification" / "fixtures" / "package_own_shader.jai", project / "main.jai")
    shutil.copytree(ROOT / "verification" / "fixtures" / "capture", project / "capture")
    compiler, translator = "shaderc_shared.dll", "spirv-cross-c-shared.dll"
    needed = {
        "vulkan": {compiler: f"Own shaders need {compiler} beside the program"},
        "d3d12": {compiler: f"Own shaders need {compiler} beside the program",
                  translator: f"Own shaders on Direct3D 12 need {translator} beside the program"},
    }
    licenses = {compiler: "shaderc-LICENSE.txt", translator: "spirv-cross-LICENSE.txt"}
    for backend, (directory, _, _) in FORMATS.items():
        package = project / backend
        command([*POWERSHELL, library / "tools/build-project.ps1", "-Source", "main.jai", "-Backend", backend,
                 "-OutputDirectory", package.name], cwd=project, log=logs / f"{backend}-own-shader-build.log")
        expected_files = {".mrknlib-project", "main.exe", directory} | libraries(package) | set(needed[backend])
        expected_files |= {licenses[name] for name in needed[backend]}
        if includes_notice:
            expected_files.add("FreeType-NOTICE.txt")
        files = {path.name for path in package.iterdir()}
        require(files == expected_files, f"{backend} package with an own shader contains {files}")
        check_needs_no_runtime(package)
        if build_only:
            continue
        launched = [package / "main.exe", logs / f"{backend}-own-shader.bmp"]
        output = command(launched, cwd=launch, log=logs / f"{backend}-own-shader.log")
        require("PASS package with an own shader" in output, f"wrong output: {output}")
        for name, error in needed[backend].items():
            payload = (package / name).read_bytes()
            (package / name).unlink()
            output = command(launched, cwd=launch, log=logs / f"{backend}-own-shader-without-{Path(name).stem}.log", expected_exit=1)
            (package / name).write_bytes(payload)
            require(error in output, f"wrong output without {name}: {output}")


def check_package(package, backend, expected_assets, includes_notice):
    check_shaders(package, backend)
    check_needs_no_runtime(package)
    directory = FORMATS[backend][0]
    expected_files = {".mrknlib-project", "main.exe", "assets", directory, "unrelated.txt"} | libraries(package)
    if includes_notice:
        expected_files.add("FreeType-NOTICE.txt")
        require("work of the FreeType Team" in (package / "FreeType-NOTICE.txt").read_text(),
                "package is missing the FreeType attribution")
    require({path.name for path in package.iterdir()} == expected_files,
            f"temporary files or missing package outputs in {package}")
    require((package / "unrelated.txt").read_text() == "leave this file in place", f"lost an unrelated file in {package}")
    require(tree(package / "assets") == expected_assets,
            f"{backend} packaged assets differ from the selected source directory: {package / 'assets'}")


def launch_package(package, backend, launch, logs, case, *, error=(), image=None):
    capture = logs / f"{backend}-{case}.bmp"
    args = [package / "main.exe", backend, capture]
    if image:
        args.append(image)
    log = logs / f"{backend}-{case}.log"
    output = command(args, cwd=launch, log=log, expected_exit=int(bool(error)))
    require(f"working directory {launch}".casefold() in output.casefold(), f"working directory changed. See {log}")
    if error:
        require(all(text.casefold() in output.casefold() for text in error), f"incorrect failure. See {log}")
        require(not capture.exists(), f"unexpected frame capture {capture}")
    else:
        require("PASS package" in output and "18432 pixels matched" in output and capture.is_file(),
                f"missing verified frame. See {log}")


def check_relocated(package, backend, launch, logs, decoy):
    directory, extension, format_name = FORMATS[backend]
    vertex = package / directory / f"rectangle.vert.{extension}"
    fragment = package / directory / f"rectangle.frag.{extension}"
    image = package / "assets" / "tile.bmp"
    effect = package / directory / f"rectangle.effect.frag.{extension}"
    other_directory, other_extension, _ = FORMATS["d3d12" if backend == "vulkan" else "vulkan"]
    wrong_format = decoy / other_directory / f"rectangle.frag.{other_extension}"
    old_effect = decoy / directory / effect.name
    launch_package(package, backend, launch, logs, "relocated")
    launch_package(package, backend, launch, logs, "explicit-image", image="tile.bmp")

    for case, path, replacement, diagnostic in (
        ("missing-shader", vertex, None, (format_name, vertex.name, "could not load")),
        ("wrong-format", fragment, wrong_format, (format_name, fragment.name, "invalid shader format")),
        ("stale-effect", effect, old_effect, (format_name, effect.name, "does not match", "effects.sha256")),
        ("missing-image", image, None, (str(image.parent), "tile.bmp", "could not read", "does not exist")),
    ):
        original = path.read_bytes()
        try:
            if replacement:
                payload = replacement.read_bytes()
                require(payload != original, f"ineffective {case} control")
                path.write_bytes(payload)
            else:
                path.unlink()
            launch_package(package, backend, launch, logs, case, error=diagnostic)
        finally:
            path.write_bytes(original)
    launch_package(package, backend, launch, logs, "restored")


def scenario(out, build_only):
    out.mkdir(parents=True)
    library = out / "Read Only Library"
    caller = out / "Separate Jai Project"
    launch = out / "Unrelated Launch"
    moved = out / "Moved Packages"
    logs = out / "evidence"
    for directory in (library, caller, launch, moved, logs):
        directory.mkdir()
    for name in ("modules", "shaders", "tools"):
        shutil.copytree(ROOT / name, library / name)
    fixtures = ROOT / "verification" / "fixtures"
    shutil.copyfile(fixtures / "package.jai", caller / "main.jai")
    shutil.copytree(fixtures / "capture", caller / "capture")
    effect = caller / "custom effect.hlsl"
    good_hlsl = (fixtures / "package_effect.hlsl").read_bytes()
    effect.write_bytes(good_hlsl)
    tile(caller / "assets" / "tile.bmp", (45, 176, 127))
    tile(caller / "Other Assets" / "tile.bmp", (45, 176, 127))
    tile(caller / "Other Assets" / "variants" / "alternate.bmp", (197, 28, 65))
    tile(launch / "tile.bmp", (84, 91, 204))
    tile(launch / "assets" / "tile.bmp", (197, 28, 65))
    user = subprocess.check_output(["whoami.exe", "/user", "/fo", "csv", "/nh"], text=True).strip()
    sid = "*" + next(csv.reader([user]))[1]
    compiler_path = shutil.which("jaic.exe")
    require(compiler_path, "jaic.exe must be on PATH")
    compiler = Path(compiler_path).parent
    includes_notice = (compiler / "native-libs" / "windows-x64" / "freetype.lib").is_file()
    before_library = tree(library)
    before_caller = tree(caller)
    command(["icacls.exe", library, "/deny", f"{sid}:(OI)(CI)(WD,AD,WEA,WA,DE,DC)"], cwd=out, log=logs / "deny-write.log")
    try:
        try:
            (library / "must-not-write").touch()
        except PermissionError:
            pass
        else:
            raise RuntimeError("library export remained writable")
        for backend, (directory, _, _) in FORMATS.items():
            backend_option = "Vulkan" if backend == "vulkan" else "D3D12"
            options = [] if backend == "vulkan" else ["-OutputDirectory", "Custom Build"]
            package = caller / ("build" if not options else options[-1])
            package.mkdir()
            (package / "unrelated.txt").write_text("leave this file in place", encoding="utf-8")
            args = [*POWERSHELL, library / "tools/build-project.ps1", "-Source", "main.jai", "-Backend", backend_option,
                    "-Effect", effect.name, *options]
            asset_source = caller / ("assets" if backend == "vulkan" else "Other Assets")
            expected_assets = tree(asset_source)
            if backend == "d3d12":
                args += ["-Assets", asset_source.name]
            command(args, cwd=caller, log=logs / f"{backend}-build.log")
            check_package(package, backend, expected_assets, includes_notice)

            unknown = package / directory / "unrelated directory"
            unknown.mkdir()
            command(args, cwd=caller, log=logs / f"{backend}-collision.log", expected_exit=1)
            require(unknown.is_dir(), f"removed an unrelated directory in {package}")
            unknown.rmdir()

            previous_notice = (package / "FreeType-NOTICE.txt").read_bytes() if includes_notice else None
            effect.write_text("float4 effect(float4 color, float4 parameters) { return ???; }", encoding="utf-8")
            log = logs / f"{backend}-bad-source.log"
            try:
                diagnostics = command(args, cwd=caller, log=log, expected_exit=1)
                require(backend in diagnostics and effect.name in diagnostics and "rectangle.effect.frag" in diagnostics,
                        f"compile failure omitted backend or source. See {log}")
                if includes_notice:
                    require((package / "FreeType-NOTICE.txt").read_bytes() == previous_notice,
                            "failed build changed the previous FreeType attribution")
                require(not (package / "main.exe").exists(), f"failed build left a runnable stale package at {package}")
                require(not any(path.name.startswith(".mrkn-") for path in package.iterdir()),
                        f"failed build leaked build files in {package}")
            finally:
                effect.write_bytes(good_hlsl)
            command(args, cwd=caller, log=logs / f"{backend}-rebuild.log")
            check_package(package, backend, expected_assets, includes_notice)
            package.rename(moved / f"Moved {backend} Package")

            args = [*POWERSHELL, library / "tools/build-shaders.ps1", "-Backend", backend_option]
            command(args, cwd=launch, log=logs / f"{backend}-decoy-build.log")
            check_shaders(launch / "build", backend)
            shutil.copytree(launch / "build" / directory, launch / directory)
        check_without_window(library, out / "Console Project", launch, logs, includes_notice)
        check_kept_runtime(library, out / "Kept Runtime Project", launch, logs)
        check_native_libraries(library, out / "Native Project", launch, logs)
        check_build_code(library, out / "Build Code Project", launch, logs)
        check_own_shader(library, out / "Shader Project", launch, logs, includes_notice, build_only)

        require(tree(library) == before_library, "library files changed during the build")
        require(tree(caller) == before_caller, "build wrote outside the selected caller output areas")
    finally:
        command(["icacls.exe", library, "/remove:d", sid], cwd=out, log=logs / "restore-acl.log")

    if build_only:
        print(f"PASS package builds, compile failure and recovery. Runtime checks skipped. Evidence in {logs}")
        return
    for backend in FORMATS:
        check_relocated(moved / f"Moved {backend} Package", backend, launch, logs, launch / "build")
    print(f"PASS package builds and relocated pixels on both backends. Evidence in {logs}")


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description="Build and check standalone Vulkan and Direct3D 12 packages")
    parser.add_argument("--out", type=Path, required=True, help="new directory for disposable inputs and evidence")
    parser.add_argument("--build-only", action="store_true", help="check packaging without opening windows")
    options = parser.parse_args()
    scenario(options.out.resolve(), options.build_only)
