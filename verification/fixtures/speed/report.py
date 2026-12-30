import argparse
from collections import defaultdict
from pathlib import Path
from statistics import median

from build import BACKENDS


def require(ok, reason):
    if not ok:
        raise ValueError(reason)


def rows(folder, name):
    path = folder / f"{name}.txt"
    lines = path.read_text(errors="replace").splitlines()
    require("PASS" in lines and not any("FAIL" in line for line in lines), path)
    for line in lines:
        if line.startswith(("startup,", "clocks,", "frequency,", "frame,", "game,", "gpu,", "mix,", "load,", "music,")):
            yield line.split(",")


def startup(folder):
    row, = rows(folder, "startup")
    label, first, frequency, memory = row
    start_ns = int((folder / "startup.start").read_text())
    launch_ms = (int(first) * 1_000_000_000 // int(frequency) - start_ns) / 1_000_000
    require(label == "startup" and launch_ms > 0 and int(memory) > 0, folder)
    return {("program", "first ms"): [launch_ms], ("program", "working MiB"): [int(memory) / 2**20]}


def frames(folder, name, key):
    raw = iter(rows(folder / name, key))
    label, frequency, rate = next(raw)
    frequency, rate = int(frequency), int(rate)
    require(label == "clocks" and frequency > 0 and (rate > 0 or name == "plain"), (folder, key))
    prefix = "game " if name == "game" else ""
    expected = "game" if name == "game" else "frame"
    samples = defaultdict(list)
    for index, (tag, scene, count, i, cpu, interval, cycles) in enumerate(raw):
        require(tag == expected and key == f"{scene}-{count}" and index == int(i), (folder, key, tag, i))
        cpu, interval, cycles = int(cpu), int(interval), int(cycles)
        require(interval > 0, (folder, key, i))
        samples[key, prefix + "frame ms"].append(interval * 1000 / frequency)
        if name != "plain":
            require(0 < cpu <= interval and cycles > 0, (folder, key, i, cpu, interval, cycles))
            samples[key, prefix + "main thread ms"].append(cpu * 1000 / frequency)
            samples[key, prefix + "process CPU ms"].append(cycles * 1000 / rate)
    require(len(samples[key, prefix + "frame ms"]) == 120, (folder, name, key))
    return samples


def gpu(folder, scenes):
    samples = defaultdict(list)
    for tag, scene, count, i, ns in rows(folder, "gpu"):
        key = f"{scene}-{count}"
        values = samples[key, "gpu ms"]
        require(tag == "gpu" and len(values) == int(i) and int(ns) >= 0, (folder, key, i, ns))
        values.append(int(ns) / 1_000_000)
    observed = {key for key, metric in samples}
    require(observed == scenes, (folder, observed ^ scenes))
    for key, values in samples.items():
        require(len(values) == 120 and median(values) > 0, (folder, key, len(values), median(values)))
        if 0 in values:
            print(f"{folder} {key} has {values.count(0)} zero readings, kept in the distribution")
    return samples


def offline(folder, backend):
    samples = defaultdict(list)
    for name in (["offline", "extra"] if backend == "raylib" else ["offline"]):
        raw = iter(rows(folder, name))
        tag, frequency = next(raw)
        require(tag == "frequency" and int(frequency) > 0, folder)
        for kind, item, count, i, ticks in raw:
            key = f"{kind}-{item}-{count}"
            values = samples[key, "ms"]
            require(int(i) == len(values) and int(ticks) > 0, (folder, key, i, ticks))
            values.append(int(ticks) * 1000 / int(frequency))
    expected = {f"load-{ext}-1": 12 for ext in "png jpg wav ogg obj gltf font".split()}
    expected.update({f"music-{ext}-10": 3 for ext in "wav ogg mp3 flac qoa xm mod".split()})
    expected.update({f"mix-{mode}-{n}": 32 for mode in ("native", "resample", "pitch") for n in (1, 8, 64, 400)})
    require({key: len(v) for (key, _), v in samples.items()} == expected, f"Incomplete offline run in {folder}")
    return samples


def summarize(out, runs):
    scenes = {p.stem for p in (out / "images/raylib").glob("*.rgba")}
    groups = defaultdict(list)
    for run in range(1, runs + 1):
        for backend in BACKENDS:
            folder = out / str(run) / backend
            samples = startup(folder)
            for scene in sorted(scenes):
                for name in ("speed", "game"):
                    samples.update(frames(folder, name, scene))
            samples.update(gpu(folder, scenes))
            samples.update(offline(folder, backend))
            samples["program", "package MiB"] = [int((folder / "bytes.txt").read_text()) / 2**20]
            for (key, metric), values in samples.items():
                groups[key, metric, "median", backend].append(median(values))
                if len(values) > 1:
                    groups[key, metric, "p95", backend].append(sorted(values)[(95 * len(values) - 1) // 100])
    header = ["work", "metric", "stat", "runs"]
    for backend in BACKENDS:
        header.extend(f"{backend}_{field}" for field in ("median", "min", "max"))
    lines = [",".join(header + ["vulkan_vs_raylib", "d3d12_vs_raylib"])]
    for key, metric, stat, side in groups:
        if side != "vulkan":
            continue
        row = [key, metric, stat, str(runs)]
        for backend in BACKENDS:
            values = groups[key, metric, stat, backend]
            require(len(values) == runs, (backend, key, stat))
            row.extend(f"{value:.6f}" for value in (median(values), min(values), max(values)))
        ray = groups[key, metric, stat, "raylib"]
        for backend in ("vulkan", "d3d12"):
            values = groups[key, metric, stat, backend]
            if runs < 5:
                row.append("trial")
            elif max(values) < min(ray):
                row.append("lower")
            elif min(values) > max(ray):
                row.append("higher")
            else:
                row.append("equal within spread")
        lines.append(",".join(row))
    path = out / ("trial.csv" if runs < 5 else "comparison.csv")
    path.write_text("\n".join(lines) + "\n")
    print(path)


if __name__ == "__main__":
    parser = argparse.ArgumentParser()
    parser.add_argument("out", type=Path)
    parser.add_argument("--runs", type=int, default=1)
    args = parser.parse_args()
    summarize(args.out, args.runs)
