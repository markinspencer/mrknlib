import argparse
from math import cos, tau
from pathlib import Path
import re
from struct import pack
import wave


def tone(path, rate, frequency, frames, channels):
    period = rate // frequency
    cycle = bytearray()
    for frame in range(period):
        sample = round(8192 * cos(tau * frame / period))
        for enabled in channels:
            cycle.extend(pack("<h", sample if enabled else 0))
    with open(path, "xb") as file, wave.open(file, "wb") as output:
        output.setparams((len(channels), 2, rate, 0, "NONE", "not compressed"))
        output.writeframes(cycle * (frames // period))


def generate():
    tone("left.wav", 44100, 441, 441000, (True, False))
    tone("right.wav", 44100, 882, 441000, (False, True))
    tone("mono.wav", 22050, 630, 8820, (True,))


def channels(path):
    size = path.stat().st_size
    if not 0 < size <= 4 * 1024 * 1024 or size % 4:
        raise SystemExit(f"FAIL {path} expected complete stereo frames within 4 MiB, got {size} bytes")
    samples = memoryview(path.read_bytes()).cast("h")
    return samples[::2], samples[1::2]


LEVELS = [
    ("silence", 0, 0),
    ("left", 8192, 0),
    ("both", 8192, 8192),
    ("half-left", 4096, 8192),
    ("quarter-right", 4096, 2048),
    ("stop-left", 0, 2048),
    ("mute", 0, 0),
    ("restore", 0, 2048),
    ("stop-right", 0, 0),
    ("restart", 8192, 0),
]


def matches(sample, peak, frame, period):
    if not peak:
        return sample == 0
    return abs(sample - peak * cos(tau * frame / period)) <= 1


def check_mix(left, right):
    frame = left_start = right_start = 0
    for phase, left_peak, right_peak in LEVELS:
        start = frame
        if phase in ("left", "restart"):
            left_start = start
        if phase == "both":
            right_start = start
        while frame < len(left):
            if not matches(left[frame], left_peak, frame - left_start, 100):
                break
            if not matches(right[frame], right_peak, frame - right_start, 50):
                break
            frame += 1
        if frame - start < 4096:
            raise SystemExit(f"FAIL mix.raw {phase} at frame {frame}, expected peaks {left_peak}, {right_peak}")
        peaks = max(left[start:frame]), max(right[start:frame])
        print(f"mix.raw {phase} frames [{start}, {frame}) peaks {peaks}")
        if phase == "both":
            overlap = start, frame
    if any(left[frame:]) or any(right[frame:]):
        raise SystemExit(f"FAIL mix.raw unexpected tail from frame {frame}")
    return overlap


def check_input(log, start, end):
    data = log.read_bytes()
    text = data.decode("utf-16" if data.startswith(b"\xff\xfe") else "utf-8", errors="replace")
    markers = re.findall(r"mix\.raw (before|after)-input frames=(\d+)", text)
    if [label for label, _ in markers] != ["before", "after"]:
        raise SystemExit(f"FAIL {log} expected both input markers")
    before, after = (int(frame) for _, frame in markers)
    if not start <= before < after <= end:
        raise SystemExit(f"FAIL input frames {before}, {after} outside overlap [{start}, {end})")
    print(f"Input and drawing during overlap from frame {before} to {after}")


FILTER_REACH = 48


def tone_tolerance(frame):
    from_edge = min(frame, 17640 - 1 - frame)
    if from_edge >= FILTER_REACH or frame % 2 == 0:
        return 1
    return 164 if from_edge >= 16 else 8192


def check_mono(left, right):
    if left != right:
        raise SystemExit("FAIL reopen.raw mono channels differ")
    start = next((i for i, sample in enumerate(left) if sample), len(left))
    end = start + 17640
    if start < 4096 or len(left) - end < 4096 or any(left[end:]):
        raise SystemExit("FAIL reopen.raw expected silence around 17640 frames")
    for i, sample in enumerate(left[start:end]):
        if not 0 < abs(sample) <= 10240:
            raise SystemExit(f"FAIL reopen.raw missing or excessive sample at frame {start + i}")
        if abs(sample - 8192 * cos(tau * i / 70)) > tone_tolerance(i):
            raise SystemExit(f"FAIL reopen.raw expected 630 Hz at frame {start + i}")
    print(f"reopen.raw mono frames [{start}, {end}) 630 Hz for 400 ms, silence either side")


if __name__ == "__main__":
    parser = argparse.ArgumentParser()
    actions = parser.add_subparsers(required=True, dest="action")
    actions.add_parser("generate")
    actions.add_parser("check").add_argument("log", nargs="?", type=Path)
    args = parser.parse_args()
    if args.action == "generate":
        generate()
    else:
        overlap = check_mix(*channels(Path("mix.raw")))
        if args.log:
            check_input(args.log, *overlap)
        check_mono(*channels(Path("reopen.raw")))
        print("PASS playback samples")
