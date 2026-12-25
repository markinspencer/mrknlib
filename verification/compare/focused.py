from collections import defaultdict
from dataclasses import dataclass
from hashlib import sha256
from itertools import pairwise
from pathlib import Path

from .evidence import Work, distribution, require, summarize
from .native import added_work, mesh_draws, native_work, require_work


METRICS = Path(__file__).with_name("focused-metrics.tsv")
METRICS_HASH = "c5cce3f473730bc59f3b0dba061fadac57bf312e18a6d08c1449c4d4ee97ca5c"
STAGES = ("ready", "textured", "uploaded", "warm", "measured")
CHECK_FRAMES = 2
OPT_IN = (("matched-lit", "matched-unlit"), ("grid-lit", "grid-unlit"), ("linear", "nearest"), ("trilinear", "nearest"))


@dataclass(frozen=True)
class Focused:
    work: Work
    mesh_bytes: int
    lit: bool = False
    plain_draws: int = 0

    def maps_per_frame(self, backend):
        writes_transient_data = self.lit or self.plain_draws or any(count > 1 for count in self.work.instance_batches)
        return int(backend == "d3d12" and bool(writes_transient_data))


def focused(indices, batches, size, fingerprint, mesh_bytes, **options):
    return Focused(Work(indices, batches, (), size, fingerprint), mesh_bytes, **options)


WORKLOADS = {
    "caller-motion": focused(0, (), (320, 144), "14695981039346656037:14695981039346656037:5029019287359347734:11573569732163983077:14695981039346656037:15633443997133789019", 0, plain_draws=2),
    "caller-scene": focused(6, (1, 1, 4), (640, 360), "49195470569060965:16112794849697168423:4799636711859583870:18366599519270895379:1401758886085342077:15633443997133789019", 104, plain_draws=1),
    "caller-scene-white": focused(6, (1, 1, 4), (640, 360), "49195470569060965:16112794849697168423:4799636711859583870:18366599519270895379:1401758886085342077:15633443997133789019", 104, plain_draws=1),
    "matched-lit": focused(36, (1024, 1), (800, 600), "12739978059703238604:3176039697334075277:1838177847698775285:4544311560480648454:3446600717115005845:9713174640155239666", 848, lit=True),
    "matched-unlit": focused(36, (1024, 1), (800, 600), "12943992339681834520:3176039697334075277:1838177847698775285:4544311560480648454:3446600717115005845:9713174640155239666", 584),
    "nearest": focused(6, (3,), (384, 256), "15353713418824209749:16112794849697168423:13780361195829568293:16157540036692939359:15945428268011294596:15633443997133789019", 104),
    "linear": focused(6, (3,), (384, 256), "15353713418824209749:16112794849697168423:13780361195829568293:16157540036692939359:15945428268011294596:15633443997133789019", 104),
    "trilinear": focused(6, (3,), (384, 256), "15353713418824209749:16112794849697168423:13780361195829568293:16157540036692939359:15945428268011294596:15633443997133789019", 104),
    "grid-lit": focused(9289740, (1,), (1280, 720), "7714451786437396004:11685777228899089250:12706534349578957382:11512339679188433520:14695981039346656037:9866944709001416874", 86785872, lit=True),
    "grid-unlit": focused(9289740, (1,), (1280, 720), "18358945340558575469:11685777228899089250:12706534349578957382:11512339679188433520:14695981039346656037:9866944709001416874", 68175780),
    "grid-tiled": focused(145164, (64,), (1280, 720), "11447545346148435492:13672306412581278472:12706534349578957382:11512339679188433520:171667911391378829:9866944709001416874", 1071036),
}


@dataclass(frozen=True)
class Run:
    backend: str
    baseline: str
    workloads: tuple[str, ...]


FEATURES = ("caller-motion", "caller-scene", "matched-lit", "matched-unlit", "nearest", "linear", "trilinear",
            "grid-lit", "grid-unlit")
RUNS = {
    "F1": Run("vulkan", "5f35e98644538c5605a997f8dac5d232e8dcb4ba", FEATURES),
    "F2": Run("d3d12", "f2acce6beb6f5f2b6fe2103635ef2cbc980af16f", FEATURES),
    "F3": Run("d3d12", "5f35e98644538c5605a997f8dac5d232e8dcb4ba", ("caller-motion", "caller-scene-white")),
}


def pinned_metrics(run):
    text = METRICS.read_text(encoding="utf-8")
    require(sha256(text.encode()).hexdigest() == METRICS_HASH, f"changed focused metric keys in {METRICS.name}")
    rows = [line.split("\t") for line in text.splitlines()]
    return {key: role == "blocks" for name, key, role in rows if name == run}


@dataclass(frozen=True)
class FocusedLaunch:
    measurement: object
    works: list[dict[str, int]]
    draws: dict[int, list]


def read_focused(lines, name, backend, inspecting, warmup, samples, read_common):
    scene = WORKLOADS[name]
    labels = [line.partition("\t")[0] for line in lines]
    require("END" in labels and "MEMORY" in labels, "missing END or MEMORY record")
    first, last = labels.index("END") + 1, labels.index("MEMORY")
    rows = {"NATIVE": [], "DRAW": []}
    for line in lines[first:last]:
        label, *fields = line.split("\t")
        require(label in rows, f"expected native work between END and MEMORY, got {label}")
        rows[label].append(fields)
    works = native_work(rows["NATIVE"], STAGES)
    require(inspecting or not rows["DRAW"], "a timed launch traced its native draws")
    frames = CHECK_FRAMES if inspecting else samples
    check_work(works, scene, backend, warmup, frames)
    draws = check_draws(rows["DRAW"], scene) if inspecting else {}
    measurement = read_common([*lines[:first], *lines[last:]], scene.work, frames)
    return FocusedLaunch(measurement, works, draws)


def check_work(works, scene, backend, warmup, frames):
    _, textured, uploaded, warm, measured = works
    creation = added_work(textured, uploaded)
    copied = warm["copied_buffer_bytes"] - textured["copied_buffer_bytes"]
    meshes = int(scene.mesh_bytes > 0)
    live = creation["allocations"] - creation["frees"]
    require(live == meshes, f"creation: {live} live mesh allocations, expected {meshes}")
    require(creation["live_bytes"] >= scene.mesh_bytes,
            f"creation: {creation['live_bytes']} live bytes for {scene.mesh_bytes} mesh bytes")
    if copied:
        require(copied == scene.mesh_bytes, f"creation: {copied} copied bytes for {scene.mesh_bytes} mesh bytes")
    else:
        require_work("creation", creation, {"allocations": meshes, "maps": meshes, "unmaps": meshes, "copies": 0})
    require_work("creation", creation, {"pipelines": 0, "indexed_draws": 0, "plain_draws": 0})
    for where, before, after, count in (("warm-up", uploaded, warm, warmup), ("frames", warm, measured, frames)):
        require_work(where, added_work(before, after), {
            "indexed_draws": count * len(scene.work.instance_batches), "plain_draws": count * scene.plain_draws})
    maps = frames * scene.maps_per_frame(backend)
    require_work("frames", added_work(warm, measured), {
        "allocations": 0, "frees": 0, "copies": 0, "pipelines": 0, "maps": maps, "unmaps": maps})


def check_draws(rows, scene):
    draws = mesh_draws(rows, scene.mesh_bytes)
    expected = [(scene.work.indices, instances) for instances in scene.work.instance_batches]
    require([*draws] == [*range(1, CHECK_FRAMES + 1)] * bool(expected), "missing or extra native draw frames")
    for frame, meshes in draws.items():
        drawn = [(mesh.indices, mesh.instances) for mesh in meshes]
        require(drawn == expected, f"frame {frame}: drew {drawn} indices and instances, expected {expected}")
    require(len({mesh.allocation for meshes in draws.values() for mesh in meshes}) == bool(expected),
            "the mesh moved to another allocation between draws")
    return draws


def launch_costs(launch, mode, name):
    ready, textured, uploaded, warm, measured = launch.works
    texture, mesh = added_work(ready, textured), added_work(textured, uploaded)
    first_frames = added_work(uploaded, warm)
    milliseconds = 1000 / launch.measurement.frequency
    stats = summarize(launch.measurement, mode, launch.measurement.cases[name])
    draw = {"draw_cpu_ms": stats["cpu"]["median"], "draw_frame_ms": stats["frame"]["median"]}
    if mode == "serialized":
        draw["draw_completed_ms"] = stats["completed_frame"]["median"]
    if mode == "throughput":
        draw["draw_completed_ms"] = stats["completed_ms_per_frame"]
    return {
        "texture_ms": launch.measurement.setup[2] * milliseconds, "mesh_ms": launch.measurement.setup[3] * milliseconds,
        "texture_bytes": texture["live_bytes"], "mesh_bytes": mesh["live_bytes"],
        "copied_image_bytes": texture["copied_image_bytes"],
        "copied_mesh_bytes": mesh["copied_buffer_bytes"] + first_frames["copied_buffer_bytes"],
        "live_bytes": measured["live_bytes"], "pipelines": first_frames["pipelines"], **draw,
    }


def opt_in_costs(costs):
    differences = defaultdict(list)
    for (*group, pair, name), used in costs.items():
        for feature, plain in OPT_IN:
            if name != feature:
                continue
            require((*group, pair, plain) in costs, f"{feature} has no {plain} launch in pair {pair} of {group}")
            unused = costs[*group, pair, plain]
            for column, value in used.items():
                differences[*group, feature, plain, column].append(value - unused[column])
    return {key: distribution(values) for key, values in differences.items()}
