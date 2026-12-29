from collections import Counter, defaultdict
from dataclasses import dataclass
from hashlib import sha256
from itertools import chain
from pathlib import Path

from .evidence import (MODES, Case, LaunchLog, Measurement, Work, distribution, is_confirmation, read_device, read_end,
                       read_fingerprint, read_footer, read_frames, read_setup, require, require_log_digest, summarize)
from .metadata import build_side, driven, has_text, same_json
from .native import WORK_FIELDS, added_work, mesh_draws, native_work, require_consistent, require_work
from .report import calibrate, grade, require_pinned, withhold_gains
from .scenes import check_focused_images, without_lit


METRICS = Path(__file__).with_name("focused-metrics.tsv")
METRICS_HASH = "7ef1917b5c7b1586117d18bf88a92cfb924b7cb2f1d6a2c495218bc6fa3c9254"
FULL = {"pairs": 10, "warmup": 15, "samples": 100}
SMOKE = {"pairs": 5, "warmup": 2, "samples": 3}
STAGES = ("ready", "textured", "uploaded", "warm", "measured")
CHECK_FRAMES = 2
OPT_IN = (("matched-lit", "matched-unlit"), ("grid-lit", "grid-unlit"), ("linear", "nearest"), ("trilinear", "nearest"))
COST_ROWS = tuple(dict.fromkeys(row for feature, plain in OPT_IN for row in (plain, feature, f"{feature} minus {plain}")))
COST_COLUMNS = {
    "serialized_cpu_ms": "Serialized CPU ms", "serialized_completed_ms": "Serialized completed frame ms",
    "throughput_ms": "Throughput ms per frame", "texture_ms": "Texture creation ms", "mesh_ms": "Mesh creation ms",
    "texture_bytes": "Texture memory", "mesh_bytes": "Mesh memory", "copied_image_bytes": "Copied texture bytes",
    "copied_mesh_bytes": "Copied mesh bytes", "pipelines": "Pipelines",
}


WHITE, FONT_ATLAS = (4,), (4 * 96 * 91,)
CHECKER = tuple(4 * (64 >> level) ** 2 for level in range(7))
COUNTED = ("allocations", "frees", "maps", "unmaps", "copies", "copied_buffer_bytes", "copied_image_bytes", "indexed_draws", "plain_draws")


@dataclass(frozen=True)
class Focused:
    work: Work
    mesh_bytes: int
    texture: tuple[int, ...]
    lit: bool = False
    plain_draws: int = 0
    drawn_textures: tuple[tuple[int, ...], ...] = ()

    @property
    def writes_per_frame(self):
        return int(bool(self.lit or self.plain_draws or any(count > 1 for count in self.work.instance_batches)))

    def draws(self, frames):
        return Counter(indexed_draws=frames * len(self.work.instance_batches), plain_draws=frames * self.plain_draws)

    def reference_textures(self, inspecting):
        return (CHECKER,) if inspecting and self.texture[0] == CHECKER[0] else ()


def focused(indices, batches, size, fingerprint, mesh_bytes, texture, **options):
    return Focused(Work(indices, batches, (), size, fingerprint), mesh_bytes, texture, **options)


WORKLOADS = {
    "caller-motion": focused(0, (), (320, 144), "14695981039346656037:14695981039346656037:5029019287359347734:11573569732163983077:14695981039346656037:15633443997133789019", 0, WHITE, drawn_textures=(FONT_ATLAS,), plain_draws=2),
    "caller-scene": focused(6, (1, 1, 4), (640, 360), "49195470569060965:16112794849697168423:4799636711859583870:18366599519270895379:1401758886085342077:15633443997133789019", 104, (16,), drawn_textures=(FONT_ATLAS, WHITE), plain_draws=1),
    "caller-scene-white": focused(6, (1, 1, 4), (640, 360), "49195470569060965:16112794849697168423:4799636711859583870:18366599519270895379:1401758886085342077:15633443997133789019", 104, (16,), drawn_textures=(FONT_ATLAS,), plain_draws=1),
    "matched-lit": focused(36, (1024, 1), (800, 600), "12739978059703238604:3176039697334075277:1838177847698775285:4544311560480648454:3446600717115005845:9713174640155239666", 848, (4,), lit=True),
    "matched-unlit": focused(36, (1024, 1), (800, 600), "12943992339681834520:3176039697334075277:1838177847698775285:4544311560480648454:3446600717115005845:9713174640155239666", 584, (4,)),
    "nearest": focused(6, (3,), (384, 256), "15353713418824209749:16112794849697168423:13780361195829568293:16157540036692939359:15945428268011294596:15633443997133789019", 104, CHECKER[:1]),
    "linear": focused(6, (3,), (384, 256), "15353713418824209749:16112794849697168423:13780361195829568293:16157540036692939359:15945428268011294596:15633443997133789019", 104, CHECKER[:1]),
    "trilinear": focused(6, (3,), (384, 256), "15353713418824209749:16112794849697168423:13780361195829568293:16157540036692939359:15945428268011294596:15633443997133789019", 104, CHECKER),
    "grid-lit": focused(9289740, (1,), (1280, 720), "7714451786437396004:11685777228899089250:12706534349578957382:11512339679188433520:14695981039346656037:9866944709001416874", 86785872, (24,), lit=True),
    "grid-unlit": focused(9289740, (1,), (1280, 720), "18358945340558575469:11685777228899089250:12706534349578957382:11512339679188433520:14695981039346656037:9866944709001416874", 68175780, (24,)),
    "grid-tiled": focused(145164, (64,), (1280, 720), "11447545346148435492:13672306412581278472:12706534349578957382:11512339679188433520:171667911391378829:9866944709001416874", 1071036, (24,)),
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


def plan_metrics(plan):
    pinned = pinned_metrics(plan.get("run", plan["profile"]))
    modes = (plan["confirms"]["mode"],) if is_confirmation(plan) else MODES
    scopes = tuple(f"{backend}/{mode}/" for backend in plan["backends"] for mode in modes)
    return {key: blocks for key, blocks in pinned.items() if key.startswith(scopes) and key.split("/")[2] in plan["workloads"]}


def sampling_fields(args, workloads):
    settings = {name: value if getattr(args, name) is None else getattr(args, name)
                for name, value in (SMOKE if args.smoke else FULL).items()}
    fields = {"profile": args.profile, **settings, "smoke": args.smoke, "workloads": [*workloads], "metrics_sha256": METRICS_HASH}
    return fields if args.smoke else {**fields, "full_reason": args.full_reason}


def focused_workloads(plan):
    return RUNS[plan["run"]].workloads


def focused_fields(args):
    run = RUNS[args.run]
    return {"backends": [args.backend or run.backend], **sampling_fields(args, run.workloads), "run": args.run}


def check_sampling(plan):
    settings = SMOKE if plan["smoke"] else FULL
    require(all(plan[name] == value for name, value in settings.items()),
            f"a {'smoke' if plan['smoke'] else 'full'} {plan['profile']} run needs exactly "
            + ", ".join(f"{value} {name}" for name, value in settings.items()))
    require(plan["smoke"] != has_text(plan.get("full_reason")), f"a full {plan['profile']} run needs --full-reason, a smoke run has none")
    require(plan.get("metrics_sha256") == METRICS_HASH, "the plan does not pin the focused metric keys")


def validate_focused_plan(plan):
    name = plan.get("run")
    require(name in RUNS, f"unknown focused run {name!r}")
    run = RUNS[name]
    require(plan["baseline"] == run.baseline, f"{name} needs the baseline {run.baseline}, got {plan['baseline']}")
    require(plan["backends"] == [run.backend], f"{name} runs on {run.backend}, got {', '.join(plan['backends'])}")
    require(plan.get("workloads") in ([*run.workloads], without_lit(run.workloads)), f"{name} needs the workloads {', '.join(run.workloads)}")
    require(plan.keys().isdisjoint(("placement", "control")), "a focused run changes no mesh placement and has no control")
    require("confirms" not in plan or isinstance(plan["confirms"], dict) and plan["confirms"].get("mode") in MODES,
            "a confirmation covers one mode of its original run")
    check_sampling(plan)


@dataclass
class FocusedLaunch(Measurement):
    works: list[dict[str, int]]
    draws: dict[int, list]


def read_focused_launch(root, plan, launch, receipt, build, oracle):
    raw_log = Path(root, launch.log).read_bytes()
    require_log_digest(plan, receipt, raw_log)
    plan, launch = driven(plan, launch)
    name, scene, work = launch.selection, WORKLOADS[launch.selection], WORKLOADS[launch.selection].work
    log = LaunchLog(raw_log.decode("utf-8-sig").splitlines(), launch, plan["schema"])
    count = CHECK_FRAMES if log.inspecting else plan["samples"]
    device, frequency, timeline = read_device(log, plan, launch, receipt, build, work.size)
    setup = read_setup(log, timeline, int(scene.mesh_bytes > 0), scene.mesh_bytes)
    fingerprint = read_fingerprint(log, name, CHECK_FRAMES if log.inspecting else 0)
    require(fingerprint == work.fingerprint, f"{name}: changed scene inputs or camera")

    timeline.warm_up(launch, plan["warmup"])
    frames = read_frames(log, launch, name, work, count, fingerprint.split(":")[3], timeline, has_view=scene.mesh_bytes > 0)
    total, drain = read_end(log, launch, name, frames, timeline)
    works = native_work([log.record("NATIVE", 1 + len(WORK_FIELDS)) for _ in STAGES], STAGES)
    check_work(works, scene, launch.backend, plan["warmup"], count, log.inspecting)
    traced = CHECK_FRAMES if log.inspecting else 1
    draws = check_draws([log.record("DRAW", 10) for _ in range(traced * len(work.instance_batches))], scene, traced,
                        works[-1]["allocations"])
    if log.inspecting:
        check_focused_images(Path(root, launch.images), name)
    textures = (WHITE, *scene.reference_textures(log.inspecting), scene.texture, *scene.drawn_textures)
    memory = read_footer(log, timeline.submitted + len(textures) + added_work(works[1], works[2])["copies"])
    return FocusedLaunch(device, frequency, setup, memory, {name: Case(fingerprint, frames, total, drain)}, works, draws)


def upload_work(textures, backend):
    count = len(textures)
    return Counter(allocations=2 * count, frees=count, maps=count, copied_image_bytes=sum(map(sum, textures)),
                   copies=sum(map(len, textures)) if backend == "d3d12" else count)


def check_work(works, scene, backend, warmup, frames, inspecting):
    ready, textured, uploaded, warm, measured = works
    meshes, writes = int(scene.mesh_bytes > 0), scene.writes_per_frame
    created, warmed = added_work(textured, uploaded), added_work(textured, warm)
    copied = min(int(warmed["copied_buffer_bytes"] > 0), meshes)
    early, freed = min(created["copies"], copied), min(created["frees"], copied)
    target, mesh = Counter(allocations=1, frees=1), Counter(allocations=meshes + copied, maps=meshes, unmaps=meshes)
    dynamic = Counter(allocations=meshes + writes, maps=writes * (warmup if backend == "d3d12" else 1))
    for where, before, after, expected in (
        ("setup", dict.fromkeys(WORK_FIELDS, 0), ready, target + upload_work((WHITE, *scene.reference_textures(inspecting)), backend)),
        ("texture", ready, textured, target + upload_work((scene.texture,), backend)),
        ("creation", textured, uploaded, mesh + Counter(frees=freed, copies=early, copied_buffer_bytes=early * scene.mesh_bytes)),
        ("warm-up", textured, warm, mesh + dynamic + upload_work(scene.drawn_textures, backend) + scene.draws(warmup)
         + Counter(frees=copied, copies=copied, copied_buffer_bytes=copied * scene.mesh_bytes)),
        ("frames", warm, measured, scene.draws(frames) + Counter(maps=writes * frames * (backend == "d3d12"))),
    ):
        added = added_work(before, after)
        if backend == "d3d12":
            expected["unmaps"] = expected["maps"]
        require_work(where, added, {field: expected[field] for field in COUNTED})
        require(where == "warm-up" or not added["pipelines"], f"{where}: {added['pipelines']} native pipelines, expected 0")
        require_consistent(where, added, after)
    require_consistent("warm-up", added_work(uploaded, warm), warm)
    for field in ("vertex_bindings", "index_bindings"):
        require(warmed[field] * frames == added[field] * warmup,
                f"warm-up: {warmed[field]} native {field} in {warmup} frames, but {added[field]} in {frames} measured frames")
    require(created["live_bytes"] >= scene.mesh_bytes, f"creation: {created['live_bytes']} live bytes for {scene.mesh_bytes} mesh bytes")


def check_draws(rows, scene, traced, allocations):
    draws = mesh_draws(rows, scene.mesh_bytes, scene.mesh_bytes - 4 * scene.work.indices, allocations)
    expected = [(scene.work.indices, instances) for instances in scene.work.instance_batches]
    require([*draws] == [*range(1, traced + 1)] * bool(expected), "missing or extra native draw frames")
    for frame, meshes in draws.items():
        drawn = [(mesh.indices, mesh.instances) for mesh in meshes]
        require(drawn == expected, f"frame {frame}: drew {drawn} indices and instances, expected {expected}")
    require(len({mesh.allocation for meshes in draws.values() for mesh in meshes}) == bool(expected),
            "the mesh moved to another allocation between draws")
    return draws


def launch_costs(run, mode, name):
    ready, textured, uploaded, warm, _ = run.works
    texture, mesh, first_frames = added_work(ready, textured), added_work(textured, uploaded), added_work(uploaded, warm)
    milliseconds = 1000 / run.frequency
    stats = summarize(run, mode, run.cases[name])
    draw = {}
    if mode == "serialized":
        draw = {"serialized_cpu_ms": stats["cpu"]["median"], "serialized_completed_ms": stats["completed_frame"]["median"]}
    if mode == "throughput":
        draw = {"throughput_ms": stats["completed_ms_per_frame"]}
    return {
        **draw, "texture_ms": run.setup[2] * milliseconds, "mesh_ms": run.setup[3] * milliseconds,
        "texture_bytes": texture["live_bytes"], "mesh_bytes": mesh["live_bytes"],
        "copied_image_bytes": texture["copied_image_bytes"],
        "copied_mesh_bytes": mesh["copied_buffer_bytes"] + first_frames["copied_buffer_bytes"],
        "pipelines": first_frames["pipelines"],
    }


def opt_in_costs(costs):
    samples = defaultdict(lambda: defaultdict(list))
    for (*build, pair, name), used in costs.items():
        rows = {name: used}
        for feature, plain in OPT_IN:
            if name == feature:
                require((*build, pair, plain) in costs, f"{feature} has no {plain} launch in pair {pair} of {build}")
                unused = costs[*build, pair, plain]
                rows[f"{feature} minus {plain}"] = {column: value - unused[column] for column, value in used.items()}
        for row, values in rows.items():
            for column, value in values.items():
                samples[*build, row][column].append(value)
    return {(*build, row): {column: distribution(values) for column, values in samples[*build, row].items()}
            for build in dict.fromkeys(key[:-1] for key in samples) for row in COST_ROWS if (*build, row) in samples}


def focused_bands(plan, runs):
    limits = calibrate(runs)
    require_pinned(limits.keys(), plan_metrics(plan))
    return {"limits": limits}


def require_one_flag_per_memory_type(runs):
    flags = {}
    for launch, run in runs.items():
        for mesh in chain.from_iterable(run.draws.values()):
            require(flags.setdefault((launch.backend, mesh.kind), mesh.device_local) == mesh.device_local,
                    f"{launch.log}: memory type {mesh.kind} is device-local in some draws of the run but not in all")


def paired_report(plan, runs, calibration, same_revision):
    require_one_flag_per_memory_type(runs)
    timed = {launch: run for launch, run in runs.items() if launch.block != "checks"}
    require(same_json(calibration.get("limits"), focused_bands(plan, timed)["limits"]), "calibration bands differ from the saved controls")
    report = grade(timed, calibration["limits"], allow_gain=True, same_revision=same_revision, pinned=plan_metrics(plan))
    if plan["smoke"]:
        withhold_gains(report["decisions"])
    return report


def focused_report(plan, runs, calibration):
    report = paired_report(plan, runs, calibration, plan["baseline"] == plan["candidate"])
    costs = {(launch.backend, build_side(launch), (launch.block, launch.mode, launch.side, launch.pair), launch.selection):
             launch_costs(run, launch.mode, launch.selection) for launch, run in runs.items() if launch.mode != "check"}
    report["opt_in_costs"] = [{"backend": backend, "side": side, "revision": plan[side], "case": case, "costs": columns}
                              for (backend, side, case), columns in opt_in_costs(costs).items()]
    return report


def cost_cell(column, values):
    digits = 4 if column.endswith("_ms") else 0
    middle, low, high = (f"{values[name]:.{digits}f}" for name in ("median", "min", "max"))
    return middle if low == high else f"{middle} [{low}, {high}]"


def focused_section(report):
    builds = defaultdict(list)
    for row in report["opt_in_costs"]:
        builds[row["backend"], row["side"], row["revision"]].append(row)
    lines = []
    for (backend, side, revision), rows in builds.items():
        columns = [column for column in COST_COLUMNS if column in rows[0]["costs"]]
        lines += ["", f"## Opt-in cost on {backend}, {side} `{revision}`", "",
                  "A row with minus subtracts two launches of the same pair and side. These costs never change the verdict.", "",
                  "| Workload | " + " | ".join(COST_COLUMNS[column] for column in columns) + " |",
                  "| --- |" + " ---: |" * len(columns),
                  *["| " + " | ".join((row["case"], *(cost_cell(column, row["costs"][column]) for column in columns))) + " |"
                    for row in rows]]
    return "\n".join([*lines, ""])
