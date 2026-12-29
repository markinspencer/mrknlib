from collections import defaultdict
from dataclasses import dataclass, replace
from fractions import Fraction
from math import isfinite
from pathlib import Path
from statistics import median

from fixtures.startup_controls import CONTROLS, OWNER_CONTROLS

from .driver import FRAME_OWNER
from .evidence import (BACKENDS, BLOCKS, TEXTURE_UPLOADS, Case, Launch, LaunchLog, Measurement, Work, block_sides,
                       check_launches, distribution, is_confirmation, read_device, read_end, read_fingerprint, read_footer,
                       read_frames, require, require_log_digest, workloads)
from .instrument import patch_sources, renderer_sources
from .load import outside_cores
from .metadata import build_side, has_text, same_json
from .native import STAGES, STARTUP_FRAMES, added_work, check_startup_draws, check_startup_work, native_work
from .report import nearest_rank_p80
from .scenes import STARTUP_SCENES, check_startup_images, without_lit


MODE = "startup"
SETTINGS = {"pairs": 20, "warmup": 1, "samples": STARTUP_FRAMES}
APPROVED_LIMITS = {"burst": 1.0}
PROPOSABLE_SIZES = {"small", "large"}
OUTSIDE_LOAD = {"cores": 2.0, "launches": 10}
CONTROL_WORKLOADS = [name for name in STARTUP_SCENES if name.startswith("burst")]
UNAPPROVED = {"within-budget": "within-proposed-limit", "over-budget": "over-proposed-limit"}


def mesh_size(workload):
    return workload.partition("-")[0]


def approved_limits(sizes):
    return {size: limit for size, limit in APPROVED_LIMITS.items() if size in sizes}


def read_proposed_limits(entries):
    limits = {}
    for entry in entries:
        size, _, value = entry.partition("=")
        require(size not in limits, f"more than one limit for {size}")
        require(size not in APPROVED_LIMITS, f"the {size} limit is approved and cannot be proposed again")
        limits[size] = float(value)
    return limits


def plan_fields(args):
    settings = {name: value if getattr(args, name) is None else getattr(args, name) for name, value in SETTINGS.items()}
    workloads = CONTROL_WORKLOADS if args.control else [*STARTUP_SCENES]
    fields = {"profile": "startup", **settings, "smoke": args.smoke, "limits": approved_limits(set(map(mesh_size, workloads))),
              "proposed_limits": read_proposed_limits(args.proposed_limit or ()), "outside_load": OUTSIDE_LOAD,
              "workloads": workloads}
    if args.control:
        fields["control"] = args.control
    if args.full_reason:
        fields["full_reason"] = args.full_reason
    return fields


def is_limit(value):
    return type(value) is float and isfinite(value) and value > 0


def validate_limits(plan):
    sizes = set(map(mesh_size, plan["workloads"]))
    approved, proposed = plan.get("limits"), plan.get("proposed_limits")
    require(isinstance(approved, dict) and same_json(approved, approved_limits(approved)),
            "the plan claims other approved limits than the source")
    require(isinstance(proposed, dict) and proposed.keys() <= PROPOSABLE_SIZES and all(map(is_limit, proposed.values()))
            and approved.keys().isdisjoint(proposed) and approved.keys() | proposed.keys() == sizes,
            f"the plan needs exactly one limit for each of {', '.join(sorted(sizes))}. "
            f"Only {' and '.join(sorted(PROPOSABLE_SIZES))} can be proposed with --proposed-limit")


def startup_workloads(plan):
    return CONTROL_WORKLOADS if "control" in plan else [*STARTUP_SCENES]


def validate_startup_plan(plan):
    workloads = startup_workloads(plan)
    drawn = plan.get("workloads") in (workloads, without_lit(workloads))
    require(all(plan[name] == value for name, value in SETTINGS.items()),
            f"the startup profile needs exactly 20 pairs, 1 warmup and {STARTUP_FRAMES} samples")
    if "control" in plan:
        require(plan["control"] in CONTROLS and plan["smoke"] and drawn
                and plan.keys().isdisjoint(("full_reason", "confirms")),
                "a startup control draws the two bursts and needs --smoke")
    else:
        require(not plan["smoke"] and has_text(plan.get("full_reason")) and drawn,
                "a startup comparison needs every workload and --full-reason. Only a control uses --smoke")
        if "confirms" in plan:
            require(isinstance(plan["confirms"], dict) and plan["confirms"].get("mode") == MODE and len(plan["backends"]) == 1,
                    "a startup confirmation covers one backend of its original run")
        else:
            require(plan["backends"] == [*BACKENDS], "a startup comparison needs both backends")
    validate_limits(plan)
    require(plan.get("outside_load") == OUTSIDE_LOAD, "the plan does not state the limit for other processes")


def inject_control(prepared, name):
    sources = prepared.patched | prepared.drivers
    controls = OWNER_CONTROLS if prepared.adapter == FRAME_OWNER else CONTROLS
    faulty = {}
    for path, patches in controls[name].items():
        faulty |= patch_sources(renderer_sources(sources.__getitem__, path), patches)
    patched, drivers = ({path: faulty.get(path, data) for path, data in files.items()}
                        for files in (prepared.patched, prepared.drivers))
    return replace(prepared, patched=patched, drivers=drivers)


def startup_launches(plan):
    if not is_confirmation(plan):
        yield from check_launches(plan["backends"], plan["workloads"])
    for block in BLOCKS:
        for backend in plan["backends"]:
            for workload in plan["workloads"]:
                for pair in range(1, plan["pairs"] + 1):
                    for side in block_sides(block, pair):
                        yield Launch(block, backend, "serialized", pair, side, workload)


@dataclass
class Startup(Measurement):
    intervals: dict[str, Fraction]
    frames: list[float]
    storage: dict[str, int]
    primers: int
    zeroed_pages: int
    outside_cores: float


def require_all(*checks):
    problems = []
    for check, *evidence in checks:
        try:
            check(*evidence)
        except ValueError as error:
            problems.append(str(error))
    require(not problems, ". ".join(problems))


def mesh_storage(scene, native):
    primed, *_, last = native_work(native, STAGES)
    added = added_work(primed, last)
    peak = last["peak_bytes"] if added["peak_bytes"] else last["live_bytes"]
    return {"mesh_bytes": scene.meshes * scene.mesh_bytes, "resident_bytes": added["live_bytes"],
            "temporary_bytes": peak - last["live_bytes"], "copies": added["copies"],
            "copied_bytes": added["copied_buffer_bytes"] + added["copied_image_bytes"]}


def read_startup_launch(root, plan, launch, receipt, build, oracle):
    raw_log = Path(root, launch.log).read_bytes()
    require_log_digest(plan, receipt, raw_log)
    lines = raw_log.decode("utf-8-sig").splitlines()
    native, draws = ([line.split("\t")[1:] for line in lines if line.startswith(f"{label}\t")] for label in ("NATIVE", "DRAW"))
    log = LaunchLog([line for line in lines if not line.startswith(("NATIVE\t", "DRAW\t"))], launch, plan["schema"])
    name, scene = launch.selection, STARTUP_SCENES[launch.selection]
    device, frequency, timeline = read_device(log, plan, launch, receipt, build, scene.size, unpaced=True)
    composed, primed, due, primers, zeroed_pages, *_ = map(int, log.record("SETTLE", 9))
    start, created = map(int, log.record("START", 2))
    require(timeline.start <= composed < primed < due <= start and primers > 0,
            "the first creation call did not follow the settled primer frames")
    fingerprint = read_fingerprint(log, name, 2 if log.inspecting else 0)
    require(fingerprint == workloads(scene.grid, reverse=False)[scene.grid].fingerprint, f"{name}: changed scene inputs or camera")

    if log.inspecting:
        allocations = native_work(native, STAGES)[-1]["allocations"]
        require_all((check_startup_work, native, scene, launch.backend), (check_startup_draws, draws, scene, allocations),
                    (check_startup_images, Path(root, launch.images), name))
    else:
        require(not draws, "unexpected draw records in a timed launch")
        check_startup_work(native, scene, launch.backend)

    timeline.warm_up(launch, plan["warmup"] + primers)
    work = Work(scene.indices, (1,) * scene.meshes, (), scene.size)
    frames = read_frames(log, launch, name, work, plan["samples"], fingerprint.split(":")[3], timeline)
    require(start < created, f"{name}: the last creation call did not return after the start")
    require(created <= frames[0]["started"], f"{name}: frame 1 started before the last creation call returned")
    total, drain = read_end(log, launch, name, frames, timeline)
    require(start + total == frames[-1]["finished"],
            f"{name}: the measured block does not span the first creation call to completion of the last frame")
    memory = read_footer(log, timeline.submitted + TEXTURE_UPLOADS)

    ends = {"creation": created, "frame_1": frames[0]["finished"], f"frame_{STARTUP_FRAMES}": frames[-1]["finished"]}
    return Startup(device, frequency, (), memory, {name: Case(fingerprint, frames, total, drain)},
                   intervals={interval: Fraction(1000 * (end - start), frequency) for interval, end in ends.items()},
                   frames=[frame["completed_frame"] * 1000 / frequency for frame in frames],
                   storage=mesh_storage(scene, native), primers=primers, zeroed_pages=zeroed_pages,
                   outside_cores=outside_cores(receipt))


def timed(runs):
    return {launch: run for launch, run in runs.items() if launch.mode != "check"}


def outside_load(plan, runs):
    loads, count = [run.outside_cores for run in timed(runs).values()], plan["outside_load"]["launches"]
    return max((sum(loads[end - count:end]) / count for end in range(count, len(loads) + 1)), default=0)


def require_quiet(plan, runs):
    load, limit = outside_load(plan, runs), plan["outside_load"]
    require(load < limit["cores"], f"other processes used {load:.2f} cores on average over {limit['launches']} launches in a row. "
                                   f"The limit is {limit['cores']:.2f}. The whole run is invalid")


def startup_samples(runs):
    groups = defaultdict(dict)
    for launch, run in timed(runs).items():
        for interval, value in run.intervals.items():
            groups[launch.backend, launch.selection, interval][launch.block, launch.pair, launch.side] = value
    return groups


def differences(samples, block):
    side = "calibration" if block == "calibration" else "candidate"
    return [value - samples[block, pair, "baseline"]
            for (phase, pair, lane), value in sorted(samples.items()) if (phase, lane) == (block, side)]


def exact_limit(plan, workload):
    limits = plan["limits"] | plan["proposed_limits"]
    return Fraction(str(limits[mesh_size(workload)]))


def startup_bands(plan, runs):
    controls = {}
    for key, samples in startup_samples(runs).items():
        deltas, limit = differences(samples, "calibration"), exact_limit(plan, key[1])
        center, spread = median(deltas), nearest_rank_p80([abs(delta) for delta in deltas])
        controls["/".join(key)] = {"limit_ms": float(limit), "approved": mesh_size(key[1]) in plan["limits"],
                                   "median_ms": float(center), "p80_ms": float(spread),
                                   "resolves": abs(center) <= limit / 4 and spread < limit}
    return {"controls": controls}


def block_passes(deltas, limit):
    return median(deltas) <= limit and sum(delta <= limit for delta in deltas) * 5 >= 4 * len(deltas)


def decide(control, blocks, limit):
    if not control["resolves"]:
        return "unresolved"
    passed = [block_passes(block, limit) for block in blocks]
    return "within-budget" if all(passed) else "inconclusive" if any(passed) else "over-budget"


def startup_verdict(plan, rows):
    results = {row["result"] for row in rows if row["approved"]}
    verdict = ("regression" if "over-budget" in results else "inconclusive" if results - {"within-budget"}
               else "pass" if all(row["approved"] for row in rows) else "unapproved")
    if "control" in plan:
        return "undetected" if verdict in ("pass", "unapproved") else verdict
    same_revision = plan["baseline"] == plan["candidate"]
    return "rejected" if same_revision and verdict in ("regression", "inconclusive") else verdict


def startup_report(plan, runs, calibration):
    bands = startup_bands(plan, runs)
    require(same_json(calibration.get("controls"), bands["controls"]), "the published controls differ from the saved launches")
    decisions = []
    for (backend, workload, interval), samples in startup_samples(runs).items():
        control = bands["controls"][f"{backend}/{workload}/{interval}"]
        limit, approved = exact_limit(plan, workload), control["approved"]
        deltas = {block: differences(samples, block) for block in BLOCKS}
        result = decide(control, [deltas[block] for block in BLOCKS[1:]], limit)
        if not approved:
            result = UNAPPROVED.get(result, result)
        lanes = defaultdict(list)
        for (block, _, side), value in samples.items():
            lanes[f"{block}/{side}"].append(float(value))
        decisions.append({
            "backend": backend, "mode": MODE, "case": workload, "metric": interval, "result": result,
            "blocks": result != "within-budget", "limit_ms": float(limit), "approved": approved,
            "control": control, "paired_deltas_ms": {block: [*map(float, values)] for block, values in deltas.items()},
            "launch_statistic_distributions_ms": {lane: distribution(values) for lane, values in lanes.items()},
        })
    storage = dict.fromkeys((launch.backend, launch.selection, build_side(launch), *run.storage.items())
                            for launch, run in timed(runs).items())
    return {
        "verdict": startup_verdict(plan, decisions), "profile": MODE, "decisions": decisions, "long_frames": [],
        "reported_only": 0,
        "blocking": [{field: row[field] for field in ("backend", "mode", "case", "metric", "result")}
                     for row in decisions if row["blocks"]],
        "outside_load_cores": outside_load(plan, runs),
        "storage": [{"backend": backend, "case": workload, "side": side, **dict(sizes)}
                    for backend, workload, side, *sizes in storage],
        "launch_statistics": [{
            "backend": launch.backend, "mode": MODE, "case": launch.selection, "block": launch.block, "pair": launch.pair,
            "side": launch.side, "log": launch.log, "completed_frame_ms": run.frames,
            "milliseconds": {interval: float(value) for interval, value in run.intervals.items()},
            "primer_frames": run.primers, "zeroed_pages": run.zeroed_pages, "outside_cores": run.outside_cores,
            "working_set_bytes": run.memory,
        } for launch, run in timed(runs).items()],
        "missing_intervals": {"all.gpu_duration": "GPU timestamps are unavailable"},
    }
