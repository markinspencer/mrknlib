import argparse
import csv
from math import ceil
from pathlib import Path
import re
from statistics import median
import sys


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


def call_and_draw_counts(objects, visible, path):
    if path == "reference":
        return objects, objects
    retained = visible if path == "culled" else objects
    return 1, {10: 1, 100: 1, 1000: 1, 10000: 10}[retained]


def quantiles(ticks, frequency):
    ordered = sorted(ticks)
    p95 = ordered[ceil(0.95 * len(ordered)) - 1]
    return median(ordered) * 1000 / frequency, p95 * 1000 / frequency


def read_frame(rows, header, expected):
    line = rows.line_num + 1
    row = next(rows, [])
    if len(row) != len(header):
        raise ValueError(f"line {line} missing or malformed frame")
    sample = dict(zip(header, row))
    for name, value in expected.items():
        if sample[name] != str(value):
            raise ValueError(f"line {line} expected {name}={value}, got {sample[name]!r}")

    if not re.fullmatch(r"(?:Vulkan|Direct3D 12) .+ \S+ 800x600", sample["backend"]):
        raise ValueError(f"line {line} expected a Vulkan or Direct3D 12 renderer at 800x600")
    if not all(re.fullmatch(r"[0-9]+", sample[key]) for key in TIMING):
        raise ValueError(f"line {line} expected integer tick counts and frequency")
    elapsed, submit, frequency = (int(sample[key]) for key in TIMING)
    if not (0 < submit <= elapsed < 2**63 and 0 < frequency < 2**63):
        raise ValueError(f"line {line} invalid frame ticks, submission ticks or frequency")
    return elapsed, submit, (sample["backend"], frequency)


def read_samples(file, paths):
    rows = csv.reader(file, strict=True)
    paired = len(paths) == 2
    header = ["path", "accepted", *HEADER] if paired else HEADER
    if next(rows, None) != header:
        if not paired:
            raise ValueError("expected the benchmark time CSV header")
        raise ValueError("expected the paired CSV header starting with path,accepted")

    device = None
    results = {(case, path): [] for case in CASES for path in paths}
    for run in range(1, 4):
        for case, path in results if run % 2 else reversed(results):
            objects, view, visible = case
            calls, draws = call_and_draw_counts(objects, visible, path)
            expected = {"path": path, "accepted": objects} if paired else {}
            expected.update(SETTINGS, round=run, objects=objects, view=view, visible=visible,
                            submissions=calls, native_draws=draws)
            frames, submissions = [], []
            for frame in range(1, SAMPLES + 1):
                expected["frame"] = frame
                elapsed, submit, current = read_frame(rows, header, expected)
                if device is None:
                    device = current
                if device != current:
                    raise ValueError(f"line {rows.line_num} renderer or timer frequency changed")
                frames.append(elapsed)
                submissions.append(submit)
            _, frequency = device
            results[case, path].append(quantiles(frames, frequency) + quantiles(submissions, frequency))
    if next(rows, None) is not None:
        raise ValueError("unexpected data after the last frame")
    return device, results


def load(filename, paths):
    try:
        with filename.open(encoding="utf-8-sig", newline="") as file:
            return read_samples(file, paths)
    except (OSError, ValueError, csv.Error) as error:
        raise ValueError(f"{filename}: {error}") from error


def format_times(times):
    return " ".join(f"{time:12.6f}" for time in times)


def main():
    parser = argparse.ArgumentParser(description="Summarize benchmark.exe time or two counterbalanced runs.")
    parser.add_argument("--visibility", action="store_true", help="compare instanced and culled draws")
    parser.add_argument("csv", type=Path, help="time, pair reference or visibility instanced CSV")
    parser.add_argument("repeat", type=Path, nargs="?", help="pair instanced or visibility culled CSV")
    args = parser.parse_args()
    if args.visibility:
        if not args.repeat:
            parser.error("--visibility requires both runs")
        command, paths = "visibility", ("instanced", "culled")
    elif args.repeat:
        command, paths = "pair", ("reference", "instanced")
    else:
        command, paths = "time", ("reference",)
    try:
        device, results = load(args.csv, paths)
        if args.repeat:
            other, repeat = load(args.repeat, paths[::-1])
            if device != other:
                parser.error("renderer or timer frequency changed between processes")
            for key, rounds in repeat.items():
                results[key].extend(rounds)
    except ValueError as error:
        parser.error(str(error))

    backend, frequency = device
    print(f"{backend}, {frequency} ticks/s, seed {SETTINGS['seed']}, "
          f"{SETTINGS['warmup']} warm-up + {SAMPLES} measured frames per case per round")
    print("Milliseconds. Spread = highest minus lowest across rounds. GPU duration unavailable.")
    if args.repeat:
        print(f"Rounds 1-3 come from '{command} {paths[0]}'. Rounds 4-6 come from '{command} {paths[1]}'.")
        print("Each process reverses the case and path order in its second round.")
    print("Accepted = objects in successful calls.")
    print("objects view   visible path      calls accepted draws  round    frame_med    frame_p95   submit_med   submit_p95")
    for ((objects, view, visible), path), rounds in results.items():
        calls, draws = call_and_draw_counts(objects, visible, path)
        spread = tuple(max(values) - min(values) for values in zip(*rounds))
        for label, times in [*enumerate(rounds, 1), ("spread", spread)]:
            print(f"{objects:7} {view:6} {visible:7} {path:9} {calls:5} {objects:8} {draws:5} {label:>6}",
                  format_times(times))

    if args.repeat:
        print(f"Matched differences in ms. {paths[1].capitalize()} minus {paths[0]} across six round pairs.")
        print("objects view    statistic    frame_med    frame_p95   submit_med   submit_p95")
        for case in CASES:
            pairs = zip(results[case, paths[0]], results[case, paths[1]])
            deltas = [tuple(b - a for a, b in zip(before, after)) for before, after in pairs]
            for statistic in (min, median, max):
                print(f"{case[0]:7} {case[1]:6} {statistic.__name__:>9}",
                      format_times(statistic(column) for column in zip(*deltas)))


if __name__ == "__main__":
    if sys.argv[1:2] == ["compare"]:
        from compare.runner import main as compare
        sys.exit(compare(sys.argv[2:]))
    main()
