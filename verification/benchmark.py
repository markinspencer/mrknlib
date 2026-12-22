import argparse
import csv
from math import ceil
from pathlib import Path
import re
from statistics import median


COUNTS = ["round", "objects", "view", "visible", "frame", "submissions", "native_draws"]
TIMING = ["frame_ticks", "submission_ticks", "frequency"]
SETTINGS = {"width": 800, "height": 600, "seed": 173, "warmup": 15}
HEADER = [*COUNTS, *TIMING, *SETTINGS, "backend"]
CASES = [
    (100, "full", 100),
    (100, "sparse", 10),
    (1000, "full", 1000),
    (1000, "sparse", 100),
    (10000, "full", 10000),
    (10000, "sparse", 1000),
]
SAMPLES = 90


def quantiles(ticks, frequency):
    ordered = sorted(ticks)
    p95 = ordered[ceil(0.95 * len(ordered)) - 1]
    return median(ordered) * 1000 / frequency, p95 * 1000 / frequency


def read_frame(rows, counts):
    line = rows.line_num + 1
    row = next(rows, [])
    if len(row) != len(HEADER):
        raise ValueError(f"line {line} missing or malformed frame")
    sample = dict(zip(HEADER, row))
    expected = dict(zip(COUNTS, counts), **SETTINGS)
    for name, value in expected.items():
        if sample[name] != str(value):
            raise ValueError(f"line {line} expected {name}={value}, got {sample[name]!r}")

    if not re.fullmatch(r"Vulkan .+ \S+ 800x600", sample["backend"]):
        raise ValueError(f"line {line} expected a Vulkan renderer at 800x600")
    if not all(re.fullmatch(r"[0-9]+", sample[key]) for key in TIMING):
        raise ValueError(f"line {line} expected integer tick counts and frequency")
    elapsed, submit, frequency = (int(sample[key]) for key in TIMING)
    if not (0 < submit <= elapsed < 2**63 and 0 < frequency < 2**63):
        raise ValueError(f"line {line} invalid frame ticks, submission ticks or frequency")
    return elapsed, submit, (sample["backend"], frequency)


def read_samples(file):
    rows = csv.reader(file, strict=True)
    if next(rows, None) != HEADER:
        raise ValueError("expected the benchmark time CSV header")

    device = None
    results = {case: [] for case in CASES}
    for run in range(1, 4):
        for case in CASES if run % 2 else reversed(CASES):
            objects, view, visible = case
            frames, submissions = [], []
            for frame in range(1, SAMPLES + 1):
                counts = (run, objects, view, visible, frame, objects, objects)
                elapsed, submit, current = read_frame(rows, counts)
                if device is None:
                    device = current
                if device != current:
                    raise ValueError(f"line {rows.line_num} renderer or timer frequency changed")
                frames.append(elapsed)
                submissions.append(submit)
            _, frequency = device
            results[case].append(quantiles(frames, frequency) + quantiles(submissions, frequency))
    if next(rows, None) is not None:
        raise ValueError("unexpected data after the last frame")
    return device, results


def main():
    parser = argparse.ArgumentParser(description="Summarize a reference run from benchmark.exe time.")
    parser.add_argument("csv", type=Path)
    path = parser.parse_args().csv
    try:
        with path.open(encoding="utf-8-sig", newline="") as file:
            (backend, frequency), results = read_samples(file)
    except (OSError, ValueError, csv.Error) as error:
        parser.error(f"{path}: {error}")

    print(f"{backend}, {frequency} ticks/s, seed {SETTINGS['seed']}, "
          f"{SETTINGS['warmup']} warm-up + {SAMPLES} measured frames per case per round")
    print("Milliseconds. Spread = highest minus lowest across rounds. GPU duration unavailable.")
    print("objects view   visible calls draws  round    frame_med    frame_p95   submit_med   submit_p95")
    for (objects, view, visible), rounds in results.items():
        spread = tuple(max(values) - min(values) for values in zip(*rounds))
        for label, times in zip(("1", "2", "3", "spread"), [*rounds, spread]):
            print(f"{objects:7} {view:6} {visible:7} {objects:5} {objects:5} {label:>6}",
                  " ".join(f"{time:12.6f}" for time in times))


if __name__ == "__main__":
    main()
