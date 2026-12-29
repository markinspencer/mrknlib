import argparse
from contextlib import contextmanager
import os
from pathlib import Path
import subprocess
import time

from build import BACKENDS, ROOT
from pictures import compare
from report import graphics, summarize


@contextmanager
def claim(directory, timed):
    if not directory:
        yield
        return
    names = ["desktop.lock", "timing.lock"] if timed else ["desktop.lock"]
    while True:
        owned = []
        try:
            for name in names:
                path = directory / name
                try:
                    file = path.open("x")
                except FileExistsError:
                    break
                with file:
                    file.write("144")
                owned.append(path)
            else:
                yield
                return
        finally:
            for path in reversed(owned):
                if path.exists() and path.read_text() == "144":
                    path.unlink()
        time.sleep(0.05)


def launch(out, backend, name, folder, locks, debug=False):
    folder.mkdir(parents=True, exist_ok=True)
    exe = out / backend / f"{name}.exe"
    args = [exe]
    env = os.environ.copy()
    for key in ("MRKN_D3D12_DEBUG", "VK_INSTANCE_LAYERS", "VK_LOADER_DEBUG", "VK_LAYER_VALIDATE_SYNC"):
        env.pop(key, None)
    if name in ("offline", "extra"):
        args += [out / "inputs", "time" if name == "offline" else "extra"]
    if name == "pictures":
        args.append(folder)
        if debug:
            env.update(MRKN_D3D12_DEBUG="1", VK_ADD_LAYER_PATH=str(Path(env["VULKAN_SDK"]) / "Bin"),
                       VK_INSTANCE_LAYERS="VK_LAYER_KHRONOS_validation", VK_LOADER_DEBUG="layer", VK_LAYER_VALIDATE_SYNC="1")
    log = folder / f"{name}.txt"
    with claim(locks, name != "pictures"):
        with log.open("wb") as file:
            start = time.perf_counter_ns()
            result = subprocess.run(args, env=env, cwd=ROOT, stdout=file, stderr=subprocess.STDOUT, timeout=120)
        if result.returncode or "PASS" not in log.read_text(errors="replace").splitlines():
            raise RuntimeError(f"Inspect {log}, exit {result.returncode}")
    (folder / f"{name}.start").write_text(str(start))
    print(log, flush=True)


def package_bytes(package):
    imports = (package / "imports.txt").read_text(errors="replace").lower().split()
    files = [package / "plain.exe", *package.glob("shaders/*.spv"), *package.glob("dxil/*.dxil")]
    for dll in package.glob("*.dll"):
        if dll.name.lower() in imports or dll.name in ("shaderc_shared.dll", "spirv-cross-c-shared.dll"):
            files.append(dll)
    files.extend(ROOT / "assets/models/guy" / name for name in ("guy.iqm", "guyanim.iqm"))
    return sum(file.stat().st_size for file in files)


def run(out, evidence, locks, debug, runs, plain):
    images = evidence / "images"
    images.mkdir(parents=True)
    for backend in BACKENDS:
        launch(out, backend, "pictures", images / backend, locks, debug)
    compare(images)
    print("All pictures match", flush=True)
    if not runs:
        return
    scenes = {p.stem for p in (images / "raylib").glob("*.rgba")}
    for run in range(1, runs + 1):
        for backend in BACKENDS:
            folder = evidence / str(run) / backend
            launch(out, backend, "speed", folder, locks)
            graphics(folder, "speed", scenes)
            (folder / "bytes.txt").write_text(str(package_bytes(out / backend)))
            launch(out, backend, "offline", folder, locks)
            if backend == "raylib":
                launch(out, backend, "extra", folder, locks)
            if plain:
                launch(out, backend, "plain", folder, locks)
                graphics(folder, "plain", scenes)
    summarize(evidence, runs)


if __name__ == "__main__":
    parser = argparse.ArgumentParser()
    parser.add_argument("out", type=Path)
    parser.add_argument("evidence", type=Path)
    parser.add_argument("--locks", type=Path)
    parser.add_argument("--debug", action="store_true", help="Enable validation for pictures only")
    parser.add_argument("--plain", action="store_true", help="Also collect frame intervals without the probes")
    parser.add_argument("--runs", type=int, default=1, help="0 for pictures, 1 for a trial, at least 5 for a comparison")
    args = parser.parse_args()
    if args.runs not in (0, 1) and args.runs < 5:
        parser.error("Use 0, 1 or at least 5 runs")
    run(args.out.resolve(), args.evidence.resolve(), args.locks, args.debug, args.runs, args.plain)
