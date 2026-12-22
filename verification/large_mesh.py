import argparse
from dataclasses import dataclass
from math import ceil
from pathlib import Path
import re
from statistics import median


@dataclass(frozen=True)
class Grid:
    vertices: int
    indices: int
    vertex_hash: int
    index_hash: int


GRIDS = {
    "small": Grid(24519, 145164, 11447545346148435492, 13672306412581278472),
    "large": Grid(1550841, 9289740, 18358945340558575469, 11685777228899089250),
}
BACKENDS = {"vulkan": "Vulkan", "d3d12": "Direct3D 12"}
SAMPLES = 120
LAUNCHES = 5


@dataclass
class Run:
    renderer: str
    frequency: int
    setup: dict[str, int]
    working_set: int
    peak_working_set: int
    foreground_frames: int
    submission_ticks: list[int]
    frame_ticks: list[int]


def cleared_hash(size):
    return 0xCBF29CE484222325 * pow(0x100000001B3, size, 2**64) % 2**64


def check_inputs(lines, size):
    grid = GRIDS[size]
    vb, ib = grid.vertices * 20, grid.indices * 4
    if lines[0] != (f"scene {size} width 1280 height 720 vertices {grid.vertices} "
                    f"indices {grid.indices} triangles {grid.indices // 3}"):
        raise ValueError("wrong grid, extent or counts")
    if lines[1] != f"bytes vertices {vb} indices {ib} rgba 24":
        raise ValueError("wrong payload size")
    bounds, _, camera = lines[2].partition(" camera ")
    if bounds != "bounds {-576, -315, -360} {576, 315, -180}":
        raise ValueError("wrong mesh bounds")
    coordinates = [float(value) for value in re.findall(r"-?\d+(?:\.\d+)?", camera)]
    if coordinates != [0, 0, 0, 0, 0, -1, 0, 1, 0, 1.570796, 1, 1000]:
        raise ValueError("wrong camera")
    if lines[3] != (f"fnv1a64 vertices {grid.vertex_hash} indices {grid.index_hash} "
                    "rgba 12706534349578957382 camera 11512339679188433520"):
        raise ValueError("unexpected geometry, material or camera hash")
    if lines[4] != (f"overwritten_fnv1a64 vertices {cleared_hash(vb)} indices {cleared_hash(ib)} "
                    f"rgba {cleared_hash(24)}"):
        raise ValueError("source data was not cleared")


def counters(line, label, keys, limit):
    fields = line.split()
    if (fields[:1] != [label] or fields[1::2] != keys or len(fields) != 1 + 2 * len(keys)
            or not all(re.fullmatch("[0-9]+", value) for value in fields[2::2])):
        raise ValueError(f"invalid {label} record")
    values = dict(zip(keys, map(int, fields[2::2])))
    for key, value in values.items():
        if value >= limit:
            raise ValueError(f"{key} exceeds the maximum of {limit - 1}")
    return values


def parse_run(lines, backend, size):
    if len(lines) != 11 + SAMPLES:
        raise ValueError(f"expected launch metadata and {SAMPLES} samples")
    check_inputs(lines, size)
    renderer = lines[5]
    if not re.fullmatch(rf"{BACKENDS[backend]} .+ \S+ 1280x720", renderer):
        raise ValueError("wrong renderer or extent")
    runtime = re.fullmatch(r"Loaded vulkan-1\.dll (true|false) d3d12\.dll (true|false)", lines[6])
    if not runtime or runtime[1 if backend == "vulkan" else 2] != "true":
        raise ValueError("missing runtime")
    setup_keys = ["generate", "window", "renderer_texture", "mesh", "frequency"]
    setup = counters(lines[7], "setup_ticks", setup_keys, 2**63)
    frequency = setup.pop("frequency")
    if not frequency:
        raise ValueError("timer frequency must be positive")
    memory = counters(lines[8], "bytes", ["working_set", "peak_working_set"], 2**64)
    if not 0 < memory["working_set"] <= memory["peak_working_set"]:
        raise ValueError("working set must be positive and cannot exceed the peak")
    header = "frame,submission_ticks,frame_ticks,native_draws,foreground"
    if lines[9] != f"warmup 30 samples {SAMPLES}" or lines[10] != header:
        raise ValueError("unexpected timing plan or header")

    submissions, frames = [], []
    foreground = 0
    for frame, row in enumerate(lines[11:], 1):
        match = re.fullmatch(rf"{frame},([0-9]+),([0-9]+),1,(true|false)", row)
        if not match:
            raise ValueError(f"expected frame {frame} with one native draw and a focus record")
        submit, elapsed = map(int, match.group(1, 2))
        if not (0 <= submit <= elapsed < 2**63 and elapsed > 0):
            raise ValueError(f"invalid intervals at frame {frame}")
        submissions.append(submit)
        frames.append(elapsed)
        foreground += match[3] == "true"
    return Run(renderer, frequency, setup, **memory, foreground_frames=foreground,
               submission_ticks=submissions, frame_ticks=frames)


def summarize(run):
    metrics = {key: value * 1000 / run.frequency for key, value in run.setup.items()}
    for name, samples in (("submission", run.submission_ticks), ("frame", run.frame_ticks)):
        ordered = sorted(samples)
        metrics[f"{name}_median"] = median(ordered) * 1000 / run.frequency
        for rank in (95, 99):
            metrics[f"{name}_p{rank}"] = ordered[ceil(len(ordered) * rank / 100) - 1] * 1000 / run.frequency
    return metrics


def main():
    parser = argparse.ArgumentParser(description="Summarize five normal presentation launches per grid and renderer.")
    parser.add_argument("directory", type=Path)
    args = parser.parse_args()
    reports = []
    for backend in BACKENDS:
        device = None
        for size, grid in GRIDS.items():
            runs = []
            launches = {}
            for number in range(1, LAUNCHES + 1):
                path = args.directory / f"{backend}-{size}-{number}.log"
                try:
                    lines = tuple(path.read_text(encoding="utf-8-sig").splitlines())
                    run = parse_run(lines, backend, size)
                except (OSError, ValueError) as error:
                    parser.error(f"{path}: {error}")
                if lines in launches:
                    parser.error(f"{path}: duplicate launch, identical to {launches[lines]}")
                launches[lines] = path.name
                current = (run.renderer, run.frequency)
                if device and device != current:
                    parser.error(f"{path}: renderer or timer frequency changed")
                device = current
                runs.append(run)
            reports.append((size, grid, runs))

    print("Milliseconds, 30 warmups and 120 samples per launch. Each row summarizes the five launch statistics.")
    print("Separate acquisition, slot wait, presentation and GPU duration unavailable.")
    for size, grid, runs in reports:
        print(f"\n{runs[0].renderer} {size}, {grid.vertices * 20 + grid.indices * 4} mesh bytes and 24 RGBA bytes")
        print("Foreground frames per launch", [run.foreground_frames for run in runs])
        print("Peak process working set in bytes", [run.peak_working_set for run in runs])
        print("metric                median         min         max      spread")
        results = [summarize(run) for run in runs]
        for name in results[0]:
            values = [result[name] for result in results]
            print(f"{name:18} {median(values):11.6f} {min(values):11.6f} {max(values):11.6f} {max(values)-min(values):11.6f}")


if __name__ == "__main__":
    main()
