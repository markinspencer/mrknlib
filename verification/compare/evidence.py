from dataclasses import dataclass
from hashlib import sha256
from math import ceil
from pathlib import Path
import re
from statistics import median
import struct

from large_mesh import BACKENDS, GRIDS


MODES = ("normal", "serialized", "throughput")
BLOCKS = ("calibration", "comparison", "repeat")
SELECTIONS = ("quads", "small", "large", "upload")
DISTINCT_HANDLES = (1, 100, 1000)
DISTINCT_DIRECTIONS = ("forward", "reverse")
LIVE_MESHES = 1000
REUSED_SLOT = 500
TEXTURE_UPLOADS = 1
DISTINCT_INPUTS = "173:2187787880115451023:12977681969228753573:13120006017505028837:16112794849697168423:16951739866333807324"
REPLACEMENT_RGB = "7b05a5bf6ab2b941cebf314ec9c927f91ab1a7423f412695c9d2972cbd4b86c1"
CLEAR_RGB = "0cd7fb330b1cb539f3a7cf1e6511d7374c1907b6c66d482376425bf851652f9f"
PATHS = ("reference", "instanced", "culled")
QUAD_CAMERAS = {"full": "2187787880115451023", "sparse": "7316689863972460639"}
FRAME_FIELDS = (
    "number", "frame", "cpu", "slot", "blocked", "acquire", "submit", "present", "drain",
    "draws", "instances", "indices", "signature", "submitted", "completed", "drains",
)
INTERVALS = ("frame", "cpu", "slot", "blocked", "acquire", "submit", "present", "drain")
DISTINCT_INTERVALS = ("mesh_validation", "recording")
FNV_OFFSET = 14695981039346656037


@dataclass(frozen=True)
class Schema:
    distinct_meshes: bool
    equal_check_validation: bool
    d3d12_check_diagnostics: bool
    m12_policy: bool = False


SCHEMAS = {
    1: Schema(distinct_meshes=False, equal_check_validation=False, d3d12_check_diagnostics=False),
    2: Schema(distinct_meshes=True, equal_check_validation=False, d3d12_check_diagnostics=False),
    3: Schema(distinct_meshes=True, equal_check_validation=True, d3d12_check_diagnostics=True),
    4: Schema(distinct_meshes=True, equal_check_validation=True, d3d12_check_diagnostics=True, m12_policy=True),
}
M12_METRICS = "verification/compare/m12-metrics.tsv"
M12_METRICS_HASH = "e14c8e339ea50fbbaeee92ff84d5fb1d5a501a3ae4634091ef4b8d4b4d911c1d"


@dataclass(frozen=True)
class Work:
    indices: int
    instance_batches: tuple[int, ...]
    images: tuple[tuple[str, str], ...]
    size: tuple[int, int]
    fingerprint: str | None = None

    @property
    def signature(self):
        result = FNV_OFFSET
        for instances in self.instance_batches:
            for value in (self.indices, instances):
                result = ((result ^ value) * 1099511628211) % 2**64
        return result


def ordered(values, reverse):
    return reversed(values) if reverse else values


def distinct_workloads(reverse, inspecting):
    schedules = {f"distinct-{count}-{direction}": (count, direction)
                 for direction in ordered(DISTINCT_DIRECTIONS, reverse)
                 for count in ordered(DISTINCT_HANDLES, reverse)}
    if inspecting:
        schedules.update({"distinct-pending": (LIVE_MESHES, "forward"), "distinct-replacement": (1, "forward")})
        return {key: spec for name, schedule in schedules.items()
                for key, spec in ((f"{name}-clear", (0, "forward")), (name, schedule))}
    return schedules


def workloads(selection, reverse, inspecting=False):
    if selection == "distinct":
        result = {}
        for name in distinct_workloads(reverse, inspecting):
            draws, image = LIVE_MESHES, "1000-full.bmp"
            if name.endswith("-clear"):
                draws, image = 0, CLEAR_RGB
            elif name == "distinct-replacement":
                draws, image = 1, REPLACEMENT_RGB
            result[name] = Work(6, (1,) * draws, ((f"{name}.bmp", image),), (800, 600), DISTINCT_INPUTS)
        return result
    require(selection in SELECTIONS, f"unknown workload selection {selection!r}")
    if selection != "quads":
        grid = GRIDS["large" if selection == "large" else "small"]
        fingerprint = f"{grid.vertex_hash}:{grid.index_hash}:12706534349578957382:11512339679188433520"
        return {selection: Work(grid.indices, (1,), (
            (f"{selection}-1.bmp", "small-1.bmp"), (f"{selection}-2.bmp", "small-9.bmp")),
            (1280, 720), fingerprint)}

    result = {}
    views = [(n, view) for n in (100, 1000, 10000) for view in ("full", "sparse")]
    entries = [(n, view, path) for n, view in ordered(views, reverse) for path in ordered(PATHS, reverse)]
    entries += [(n, "full", path) for n in (1023, 1024, 1025) for path in ("instanced", "culled")]
    for count, view, path in entries:
        retained = count // 10 if path == "culled" and view == "sparse" else count
        if path == "reference":
            batches = (1,) * retained
        else:
            batches = (1024,) * (retained // 1024)
            if retained % 1024:
                batches += (retained % 1024,)
        prefix = "" if path == "reference" else f"{path}-"
        name = f"quad-{count}-{view}-{path}"
        result[name] = Work(6, batches, ((f"{name}.bmp", f"{prefix}{count}-{view}.bmp"),), (800, 600))
    return result


@dataclass(frozen=True)
class Launch:
    block: str
    backend: str
    mode: str
    pair: int
    side: str
    selection: str

    @property
    def reverse(self):
        return self.pair % 2 == 0

    @property
    def log(self):
        return f"logs/{self.block}/{self.backend}/{self.mode}/{self.pair}-{self.side}-{self.selection}.tsv"

    @property
    def images(self):
        return f"images/{self.side}/{self.backend}"

    @property
    def driver(self):
        return {"quads": "quad", "distinct": "distinct"}.get(self.selection, "grid")


def is_confirmation(plan):
    return SCHEMAS[plan.get("schema", 1)].m12_policy and "confirms" in plan


def launches(plan):
    backends = plan["backends"]
    selections = (*SELECTIONS, "distinct") if SCHEMAS[plan.get("schema", 1)].distinct_meshes else SELECTIONS
    modes = MODES
    if is_confirmation(plan):
        modes = (plan["confirms"]["mode"],)
    else:
        for side in ("baseline", "candidate"):
            for backend in backends:
                for selection in selections:
                    yield Launch("checks", backend, "check", 1, side, selection)
    for block in BLOCKS:
        for backend in backends:
            for mode in modes:
                for pair in range(1, plan["pairs"] + 1):
                    baseline, candidate = (("baseline", "calibration") if block == "calibration"
                                           else ("baseline", "candidate"))
                    sides = (candidate, baseline) if (pair % 2 == 0) != (block == "repeat") else (baseline, candidate)
                    for selection in ordered(selections, pair % 2 == 0):
                        for side in sides:
                            yield Launch(block, backend, mode, pair, side, selection)


def require(condition, message):
    if not condition:
        raise ValueError(message)


def pinned_metrics(path):
    text = path.read_text(encoding="utf-8")
    require(sha256(text.encode()).hexdigest() == M12_METRICS_HASH, f"changed M12 metric keys in {path.name}")
    return {key: role == "blocks" for key, role in (line.split("\t") for line in text.splitlines())}


def rgb_digest(path, size):
    data = path.read_bytes()
    width, height = size
    require(len(data) == 54 + width * height * 4 and data[:2] == b"BM", f"wrong BMP size or signature in {path.name}")
    offset, header, w, h, planes, depth, compression = struct.unpack_from("<IIiiHHI", data, 10)
    require((offset, header, w, h, planes, depth, compression) == (54, 40, width, -height, 1, 32, 0),
            f"wrong BMP layout in {path.name}")
    bgr = data[offset:]
    rgb = bytearray(width * height * 3)
    rgb[0::3], rgb[1::3], rgb[2::3] = bgr[2::4], bgr[1::4], bgr[0::4]
    return sha256(rgb).hexdigest()


@dataclass
class Case:
    fingerprint: str
    rows: list[dict]
    total: int
    final_drain: int


@dataclass
class Measurement:
    device: tuple[str, ...]
    frequency: int
    setup: tuple[int, ...]
    memory: tuple[int, ...]
    cases: dict[str, Case]


def check_mesh_trace(name, ids, allocated, schedule, replacement):
    if name.endswith("-clear"):
        expected = []
    elif name == "distinct-pending":
        expected = allocated
    elif name == "distinct-replacement":
        expected = [replacement]
    else:
        count, direction = schedule
        slots = {
            1: [REUSED_SLOT],
            100: [*range(5, 496, 10), *range(506, 997, 10)],
            LIVE_MESHES: range(1, LIVE_MESHES + 1),
        }[count]
        cycle = [allocated[slot - 1] for slot in ordered(slots, direction == "reverse")]
        expected = cycle * (LIVE_MESHES // count)
    if ids != expected:
        first = next((i for i, (actual, wanted) in enumerate(zip(ids, expected), 1) if actual != wanted), None)
        raise ValueError(f"{name}: wrong native mesh IDs ({len(set(ids))} distinct, expected {len(set(expected))}, "
                         f"first mismatch at draw {first})")


def receipt_times(receipt):
    started = receipt.get("started_ns")
    finished = receipt.get("finished_ns")
    require(type(started) is int and type(finished) is int and 0 < started < finished,
            "missing or invalid launch receipt clock bounds")
    return started, finished


def launch_clock_bounds(receipt, frequency):
    started, finished = receipt_times(receipt)
    ns_per_second = 1_000_000_000
    first = started * frequency // ns_per_second
    last = (finished * frequency + ns_per_second - 1) // ns_per_second
    require(0 <= first < last < 2**63, "invalid launch receipt QPC bounds")
    return first, last


def parse_debug_adapter(row):
    match = re.fullmatch(r"(Direct3D 12 .+) RGBA8_UNORM (\d+x\d+) buffers (\d+), "
                         r"RTV stride [1-9]\d*, completed fence 0", row)
    require(match, f"expected the Direct3D 12 debug adapter, got {row!r}")
    adapter, extent, buffers = match.groups()
    return f"{adapter} DXGI_FORMAT_R8G8B8A8_UNORM {extent}", buffers


def read_launch(root, plan, launch, receipt, build, oracle):
    raw_log = Path(root, launch.log).read_bytes()
    lines = raw_log.decode("utf-8-sig").splitlines()
    rows = iter(lines)
    schema = SCHEMAS[plan.get("schema", 1)]
    inspecting = launch.mode == "check"
    debug_layer = (schema.d3d12_check_diagnostics and inspecting and launch.backend == "d3d12"
                   and lines[1:2] == ["Direct3D 12 debug layer enabled."])

    def record(label, fields):
        for raw in rows:
            diagnostic = schema.d3d12_check_diagnostics and raw.startswith("Direct3D 12 ")
            if inspecting and raw.endswith(" pixels matched") and not diagnostic:
                continue
            row = raw.split("\t")
            require(row[0] == label and len(row) == fields + 1,
                    f"expected {label} with {fields} fields, got {row[0]} with {len(row) - 1}")
            return row[1:]
        raise ValueError(f"missing {label} record")

    header = ["3", build["identity"], receipt["nonce"], launch.mode, str(plan["warmup"]),
              str(plan["samples"]), str(receipt["pid"])]
    require(record("RUN", 7) == header, "stale artifact or launch identity mismatch")
    if debug_layer:
        next(rows)
        debug_adapter = parse_debug_adapter(next(rows, "end of log"))
    device = tuple(record("DEVICE", 7))
    renderer, present, buffers, slots, ticks, display, refresh = device
    distinct = launch.selection == "distinct"
    family = workloads(launch.selection, launch.reverse, inspecting)
    width, height = next(iter(family.values())).size
    require(re.fullmatch(rf"{BACKENDS[launch.backend]} .+ \S+ {width}x{height}", renderer), "wrong backend, GPU, format or extent")
    expected_mode = {
        "vulkan": ("fifo", "immediate"), "d3d12": ("sync-1", "sync-0-tearing"),
    }[launch.backend][launch.mode in ("serialized", "throughput")]
    require(present == expected_mode and slots == "1" and int(buffers) >= 2,
            "wrong presentation mode or frame slot count")
    if debug_layer:
        require(debug_adapter == (renderer, buffers),
                "Direct3D 12 debug adapter, extent or buffer count disagrees with DEVICE")
    frequency = int(ticks)
    require(0 < frequency < 2**63 and int(display) > 0 and re.fullmatch(r"[1-9]\d*/[1-9]\d*", refresh),
            "missing timer frequency or active display timing")
    launch_start, launch_end = launch_clock_bounds(receipt, frequency)
    setup = tuple(map(int, record("SETUP", 6)))
    mesh_bytes = {"quads": 104, "distinct": 104, "small": 1071036, "large": 68175780, "upload": 1071036}[launch.selection]
    uploads = {"distinct": LIVE_MESHES, "upload": 8}.get(launch.selection, 1)
    require(setup[4:] == (uploads, mesh_bytes * uploads) and all(0 <= value < 2**63 for value in setup[:4]),
            "wrong setup or mesh upload count and bytes")
    cases = {}
    serial = launch.mode in ("check", "serialized")
    final = launch.mode == "throughput"
    finish_wait = not serial
    submitted = drains = 0
    previous_case_end = 0
    allocated, replacement = [], None
    if distinct and inspecting:
        allocated = list(map(int, record("ALLOCATED", LIVE_MESHES)))
        require(len(set(allocated)) == LIVE_MESHES and all(0 < mesh < 2**64 for mesh in allocated),
                "check requires 1000 different live mesh IDs")
    schedules = distinct_workloads(launch.reverse, inspecting) if distinct else {}
    equal_validation = inspecting and schema.equal_check_validation
    for name, work in family.items():
        images = len(work.images) if inspecting else 0
        actual_name, fingerprint, image_count = record("CASE", 3)
        require(actual_name == name and int(image_count) == images, f"wrong workload or image count for {name}")
        require(re.fullmatch(r"\d+(?::\d+){3,5}", fingerprint), f"{name}: missing input fingerprint")
        camera = fingerprint.split(":")[1 if launch.selection in ("quads", "distinct") else 3]
        if launch.selection == "quads":
            require(camera == QUAD_CAMERAS[name.split("-")[2]], f"{name}: changed quad camera")
        else:
            require(work.fingerprint == fingerprint, f"{name}: changed scene inputs or camera")
        if inspecting and not distinct:
            for file, expected in work.images:
                require(rgb_digest(Path(root, launch.images, file), work.size) == oracle[expected], f"{name}: wrong image {file}")

        count = images if inspecting else plan["samples"]
        if not inspecting:
            submitted += plan["warmup"]
            drains += plan["warmup"] if serial else 1
        samples = []
        present_bounds = []
        frame_start = frame_end = 0
        for number in range(1, count + 1):
            *fields, focus = record("FRAME", len(FRAME_FIELDS) + 1)
            frame = dict(zip(FRAME_FIELDS, map(int, fields)))
            first, cpu_first, cpu_last, last, wait_first, wait_last = map(int, record("CLOCK", 6))
            require(0 < first <= cpu_first <= cpu_last <= last < 2**63 and first >= frame_end
                    and frame["frame"] == last - first and frame["cpu"] == cpu_last - cpu_first,
                    f"{name} frame {number}: CPU submission or frame interval disagrees with clock boundaries")
            *api_clocks, active_camera = record("API", 7)
            open_enter, open_exit, view_enter, view_exit, present_enter, present_exit = map(int, api_clocks)
            require(first <= open_enter <= open_exit <= cpu_first <= view_enter
                    <= view_exit <= cpu_last <= present_enter <= present_exit <= last,
                    f"{name} frame {number}: caller clocks disagree with public API clock bounds")
            require(active_camera == camera, f"{name} frame {number}: changed active camera")
            if distinct:
                present_bounds.append((present_enter, present_exit))
            waited = last <= wait_first <= wait_last < 2**63 and frame["drain"] == wait_last - wait_first
            require(waited if serial else (wait_first, wait_last) == (0, 0),
                    f"{name} frame {number}: explicit wait disagrees with clock boundaries")
            if number == 1:
                frame_start = first
            frame_end = wait_last if serial else last
            frame["completed_frame"] = frame_end - first if serial else None
            submitted += 1
            drains += serial
            require(frame["number"] == number and frame["frame"] > 0, f"{name}: invalid frame {number}")
            require(focus in ("true", "false") and (launch.mode != "normal" or focus == "true"),
                    f"{name} frame {number}: missing foreground presentation")
            frame["foreground"] = focus == "true"
            ticks = [frame[key] for key in INTERVALS if key != "acquire"]
            require(all(0 <= tick < 2**63 for tick in ticks)
                    and frame["blocked"] <= frame["slot"]
                    and sum(frame[key] for key in ("cpu", "slot", "submit", "present")) + max(0, frame["acquire"]) <= frame["frame"]
                    and (frame["acquire"] == -1 if launch.backend == "d3d12" else frame["acquire"] >= 0)
                    and (serial or frame["drain"] == 0),
                    f"{name} frame {number}: invalid timing boundaries or absent interval")
            require((frame["draws"], frame["instances"], frame["indices"], frame["signature"])
                    == (len(work.instance_batches), sum(work.instance_batches),
                        work.indices * sum(work.instance_batches), work.signature if inspecting else FNV_OFFSET),
                    f"{name} frame {number}: wrong native indexed work")
            require((frame["submitted"], frame["completed"], frame["drains"]) ==
                    (submitted, submitted if serial else submitted - 1, drains),
                    f"{name} frame {number}: missing or unexpected native submission or completion wait")
            samples.append(frame)
        total, drain, sent, completed, waits, first, last, wait_first, wait_last = map(int, record("END", 9))
        drains += finish_wait
        require((sent, completed, waits) == (submitted, submitted, drains),
                f"{name}: missing or unexpected final completion wait")
        require(0 < first <= frame_start <= frame_end <= last < 2**63 and total == last - first,
                f"{name}: measured block disagrees with clock boundaries")
        if final:
            valid_wait = frame_end <= wait_first <= wait_last <= last and drain == wait_last - wait_first
        elif launch.mode == "normal":
            valid_wait = last <= wait_first <= wait_last < 2**63 and drain == 0
        else:
            valid_wait = (drain, wait_first, wait_last) == (0, 0, 0)
        require(valid_wait, f"{name}: invalid final drain timing boundary")
        case_end = max(last, wait_last)
        require(first >= previous_case_end, f"{name}: measured block overlaps the previous case or its completion wait")
        require(launch_start <= first <= case_end <= launch_end,
                f"{name}: measured block or final wait is outside launch receipt QPC bounds")
        if not cases:
            require(sum(setup[:4]) <= first - launch_start, f"{name}: setup durations exceed time before the first case")
        previous_case_end = case_end
        require(inspecting or any(row["cpu"] for row in samples), f"{name}: collapsed CPU submission measurement")
        if distinct:
            for frame, (enter, exit) in zip(samples, present_bounds):
                validate_start, validate_end, record_start, record_end = map(int, record("ENCODE", 4))
                after_validation = validate_end + frame["slot"] + max(0, frame["acquire"])
                after_recording = record_end + frame["submit"] + frame["present"]
                require(enter <= validate_start <= validate_end <= after_validation <= record_start < record_end
                        <= after_recording <= exit
                        and (equal_validation or not work.instance_batches or validate_start < validate_end),
                        f"{name} frame {frame['number']}: invalid native clock boundaries")
                frame.update(mesh_validation=validate_end - validate_start, recording=record_end - record_start)
            if inspecting:
                ids = list(map(int, record("MESHES", len(work.instance_batches))))
                check_mesh_trace(name, ids, allocated, schedules[name], replacement)
                if name == "distinct-pending":
                    retired, replacement = map(int, record("RETIRED", 2))
                    require(retired == allocated[0] and 0 < replacement < 2**64 and replacement not in allocated,
                            "expected the first queued mesh to retire and a new handle to replace it")
                for file, expected in work.images:
                    require(rgb_digest(Path(root, launch.images, file), work.size) == oracle.get(expected, expected),
                            f"{name}: wrong image {file}")
        cases[name] = Case(fingerprint, samples, total, drain)
    memory = tuple(map(int, record("MEMORY", 2)))
    require(0 < memory[0] <= memory[1] < 2**64, "invalid working set")
    if debug_layer:
        fence = submitted + TEXTURE_UPLOADS
        expected = f"Direct3D 12 shutdown fence {fence}/{fence}, device references 0"
        shutdown = next(rows, "end of log")
        require(shutdown == expected, f"expected {expected!r}, got {shutdown!r}")
    record("PASS", 0)
    require(next(rows, None) is None, "unexpected evidence after PASS")
    if "driver_adapters" in plan or "log_sha256" in receipt:
        require(receipt.get("log_sha256") == sha256(raw_log).hexdigest(), "missing or mismatched launch log digest")
    return Measurement(device, frequency, setup, memory, cases)


def distribution(samples):
    values = sorted(samples)
    return {
        "median": median(values),
        "p95": values[ceil(95 * len(values) / 100) - 1],
        "p99": values[ceil(99 * len(values) / 100) - 1],
        "min": values[0],
        "max": values[-1],
        "spread": values[-1] - values[0],
        "count": len(values),
    }


def summarize(measurement, mode, case):
    scale = 1000 / measurement.frequency
    metrics = {}
    for name in (*INTERVALS, *(name for name in DISTINCT_INTERVALS if name in case.rows[0])):
        if mode != "serialized" and name == "drain" or case.rows[0][name] == -1:
            metrics[name] = None
        else:
            metrics[name] = distribution([row[name] * scale for row in case.rows])
    if mode == "serialized":
        metrics["completed_frame"] = distribution([row["completed_frame"] * scale for row in case.rows])
    metrics["block_ticks"] = case.total
    metrics["final_drain_ticks"] = case.final_drain
    if mode == "throughput":
        metrics["completed_ms_per_frame"] = case.total * scale / len(case.rows)
    metrics["gpu_duration"] = None
    return metrics
