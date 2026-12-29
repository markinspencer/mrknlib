import argparse
from collections.abc import Callable
from contextlib import nullcontext
from dataclasses import dataclass
from datetime import datetime, timezone
from hashlib import sha256
import json
import os
import shutil
from pathlib import Path
import re
import subprocess
import sys
import time
from uuid import uuid4
from zipfile import BadZipFile, ZipFile

from .driver import SUN_SHADERS, reconstruct
from .evidence import (BACKENDS, BLOCKS, M12_METRICS, M12_METRICS_HASH, MODES, SCHEMAS, is_confirmation, launches,
                       pinned_metrics, plan_profile, queue_rows, queue_workloads, read_launch, receipt_times, require)
from .focused import (RUNS, focused_bands, focused_fields, focused_report, focused_section, focused_workloads,
                      read_focused_launch, validate_focused_plan)
from .instrument import MODULE, digest
from .metadata import (SHADER_MANIFESTS, build_artifacts, build_commands, build_side,
                       has_offset_timestamp, has_text, launch_binary, launch_command, positive_int, runtime_libraries, same_json,
                       validate_build_metadata, validate_host_settings, validate_launch_command, validate_matching_runtime)
from .load import busy_time, process_time
from .placement import (placement_fields, placement_launches, placement_report, placement_section, read_placement_launch,
                        validate_placement_plan, watch_placement)
from .redraw import RECORD, check_record, followed, read_record, redrawing
from .report import (calibrate, confirmation_report, contrast_limits, distinct_report, grade, left_out_rows, readable_report,
                     require_pinned, verify_matches)
from .scenes import without_lit
from .startup import (CONTROLS, MODE as STARTUP_MODE, inject_control, plan_fields, read_startup_launch, require_quiet,
                      startup_bands, startup_launches, startup_report, startup_workloads, validate_startup_plan)


SUPPORT = Path(__file__).resolve().parents[2]
TIMING_PATHS = (
    MODULE, "shaders", "build", "packaging",
    ":(glob)tools/build-*", ":(glob)tools/package-*", ":(glob)**/.gitattributes", ".gitmodules",
    "verification/benchmark.py", "verification/large_mesh.py", "verification/compare",
    "verification/lighting.py", "verification/filtering.py", "assets/fonts/6x13.bdf",
    "verification/fixtures/benchmark*.jai", "verification/fixtures/large_mesh*.jai",
    "verification/fixtures/compare_*.jai", "verification/fixtures/capture", "verification/fixtures/renderer_check.jai",
    "verification/fixtures/lighting", "verification/fixtures/lighting_scene.jai", "verification/fixtures/mesh_shared.jai",
    "verification/fixtures/sunlight.jai", "assets/shaders/sun.vs", "assets/shaders/sun.fs",
    ":(exclude,glob,icase)**/*.md",
    *(f":(exclude,glob){MODULE}{name}" for name in (
        "input.jai", "sdl_events/module.jai", "audio.jai", "wave/module.jai",
    )),
)
LIT_MESH_SHADER = "shaders/lit_mesh.vert.hlsl"
SMOKE_SETTINGS = {"pairs": 5, "warmup": 2, "samples": 3}
FULL_SETTINGS = {"pairs": 5, "warmup": 15, "samples": 100}
M12_SETTINGS = {"pairs": 10, "warmup": 15, "samples": 100}
CONFIRMED_EVIDENCE = (
    "plan.json", "calibration.json", "launches.jsonl", "host.json",
    *(f"{phase}-host.json" for phase in ("checks", *BLOCKS, "finish")),
    "baseline/build.json", "candidate/build.json",
)
HOST_QUERY = r"""
$ErrorActionPreference = 'Stop'
[ordered]@{
    os = Get-CimInstance Win32_OperatingSystem | Select-Object Version, OSArchitecture
    cpu = @(Get-CimInstance Win32_Processor | Select-Object Name, NumberOfCores, NumberOfLogicalProcessors, LoadPercentage)
    gpu = @(Get-CimInstance Win32_VideoController | Select-Object Name, DriverVersion,
            CurrentHorizontalResolution, CurrentVerticalResolution, CurrentRefreshRate)
    power = (powercfg.exe /getactivescheme | Out-String).Trim()
} | ConvertTo-Json -Compress -Depth 4
"""


def dump(path, value):
    path.write_text(json.dumps(value, indent=2, allow_nan=False) + "\n", encoding="utf-8")


def unique_names(entries):
    result = dict(entries)
    require(len(result) == len(entries), "duplicate names in a JSON record")
    return result


def load(path, unique=False):
    return json.loads(path.read_text(encoding="utf-8"), object_pairs_hook=unique_names if unique else None)


def git(repo, *args):
    return subprocess.check_output(["git", "-C", repo, *args]).decode("utf-8").strip()


def clock():
    return datetime.now(timezone.utc).isoformat()


def host(phase="initial host"):
    result = subprocess.check_output(["powershell.exe", "-NoProfile", "-Command", HOST_QUERY])
    data = json.loads(result.decode("utf-8"))
    validate_host_settings(data, phase)
    return data


def host_snapshot(root, phase, plan):
    snapshot = {"run_id": plan["run_id"], "utc": clock(), "host": host(phase), "monotonic_ns": time.perf_counter_ns()}
    dump(root / f"{phase}-host.json", snapshot)
    return snapshot


def validate_host(root, plan):
    metadata = load(root / "host.json")
    require(isinstance(metadata, dict) and metadata.get("run_id") == plan["run_id"] and has_text(metadata.get("python"))
            and has_text(metadata.get("jacket")),
            "missing tool versions or mismatched host record")
    require(has_offset_timestamp(metadata.get("started")), "missing or invalid initial host timestamp")
    require(metadata.get("timing_environment") == {"VK_LOADER_LAYERS_DISABLE": "~all~"},
            "wrong timing diagnostics environment")
    initial = validate_host_settings(metadata.get("initial"), "initial host")
    snapshots = {}
    checks = () if is_confirmation(plan) else ("checks",)
    for phase in (*checks, *BLOCKS, "finish"):
        snapshot = load(root / f"{phase}-host.json")
        require(isinstance(snapshot, dict) and snapshot.get("run_id") == plan["run_id"], f"{phase}: mismatched host record")
        require(validate_host_settings(snapshot.get("host"), phase) == initial,
                f"{phase}: host GPU driver, display, OS, CPU or power settings changed")
        require(has_offset_timestamp(snapshot.get("utc")) and positive_int(snapshot.get("monotonic_ns")),
                f"{phase}: missing or invalid host timestamp")
        snapshots[phase] = snapshot["monotonic_ns"]
    require(list(snapshots.values()) == sorted(set(snapshots.values())), "host snapshots are out of order")
    return snapshots


def command(args, cwd, log, env=None):
    with log.open("wb") as output:
        result = subprocess.run(args, cwd=cwd, env=env, stdout=output, stderr=subprocess.STDOUT, timeout=180)
    require(result.returncode == 0, f"command exited {result.returncode}. See {log}")


def prepared_sources(archive, plan, side, identity):
    prepared = reconstruct(archive, SUPPORT, plan[side], identity, plan["smoke"], plan["schema"], plan_profile(plan),
                           plan.get("placement", {}).get(side, "host"), queue_rows(plan))
    return inject_control(prepared, plan["control"]) if side == "candidate" and "control" in plan else prepared


def prepare_build(root, repo, side, plan):
    revision = plan[side]
    destination = root / side
    destination.mkdir()
    archive = destination / "source.zip"
    git(repo, "-c", "core.autocrlf=false", "archive", "--format=zip", f"--output={archive}", revision)
    stage = destination / "source"
    identity = f"{revision}-{uuid4().hex}"
    try:
        with ZipFile(archive) as source:
            prepared = prepared_sources(source, plan, side, identity)
            source.extractall(stage)
    except (BadZipFile, KeyError, ValueError) as error:
        raise ValueError(f"{side}: {error}") from error
    for file, contents in (prepared.patched | prepared.drivers).items():
        path = stage / file
        path.parent.mkdir(parents=True, exist_ok=True)
        path.write_bytes(contents)
    record = {
        "identity": identity,
        "revision": revision,
        "archive_sha256": digest(archive),
        "sources": {"before": prepared.before, "after": {file: digest(stage / file) for file in prepared.patched}},
        "drivers": {file: digest(stage / file) for file in prepared.drivers},
        "driver_origin": prepared.origin,
        "commands": {},
        "artifacts": {},
    }
    if "placement" in plan:
        record["placement"] = plan["placement"][side]
    return record, prepared


def verify_shader_sources(archive, stage):
    expected = {name for name in archive.namelist() if name.startswith("shaders/") and not name.endswith("/")}
    actual = {path.relative_to(stage).as_posix() for path in (stage / "shaders").rglob("*") if path.is_file()}
    require(expected and expected == actual, "staged shader source inventory differs from the archive")
    require("tools/build-shaders.ps1" in archive.namelist(), "missing archived shader build script")
    for name in sorted(expected | {"tools/build-shaders.ps1"}):
        require((stage / name).is_file() and (stage / name).read_bytes() == archive.read(name),
                f"staged shader build input differs from the archive: {name}")


ARCHIVED_SHADER_MANIFESTS = {
    "822a0a52be7b52438c78a96330fc1c85807038858f0125a75dbea0ab496857ec": {
        "vulkan": ("effects",), "d3d12": ("defaults", "effects")},
    "b11f33c29cf5dbc0092b7aa09e775363f5c09bc8dab3ed6a974bcf304a0672df": {
        "vulkan": ("defaults", "effects"), "d3d12": ("defaults", "effects")},
    "5d869995408d135041201a92b19d9ecbd909c365ce428beb871784eda70f911b": {
        "vulkan": ("defaults", "effects"), "d3d12": ("defaults", "effects")},
    "018882d3732eb050e878bbad1a181d5c41fc9f0fb0ee65dbb8c9eefe5044367c": {
        "vulkan": ("defaults", "effects", "lighting"), "d3d12": ("defaults", "effects")},
    "509af557bf51055e350f537e8f49f0c32e3d21a22ca7e8707f02b660e5cc9ecd": {
        "vulkan": ("defaults", "effects", "lighting", "filtering"), "d3d12": ("defaults", "effects")},
    "4840db585ab8779028955b058b48336ff5f0c84ed744890af4727d7245aa4a34": {
        "vulkan": ("defaults", "effects", "lighting", "filtering"), "d3d12": ("defaults", "effects", "lighting", "filtering")},
    "2b135f52e8fd38dcb9bf1d406e88c8498a5876fb41db53705f9fc5bd1cce670b": {
        "vulkan": ("defaults", "effects", "lighting", "filtering"), "d3d12": ("defaults", "effects", "lighting", "filtering")},
    "b4cef07fe2776c7ea72965a40c961e0ee27a6ff54f27d507e91c46496c2d9f8c": {
        "vulkan": ("defaults", "effects", "lighting", "filtering", "vertex-colors"),
        "d3d12": ("defaults", "effects", "lighting", "filtering", "vertex-colors")},
}


def archive_shader_manifests(archive):
    script = archive.read("tools/build-shaders.ps1").replace(b"\r\n", b"\n")
    return ARCHIVED_SHADER_MANIFESTS.get(sha256(script).hexdigest(), SHADER_MANIFESTS)


def compile_build(root, side, plan, record, prepared):
    backends, schema, profile = plan["backends"], plan["schema"], plan_profile(plan)
    destination = root / side
    stage = destination / "source"
    prepared.verify(stage)
    with ZipFile(destination / "source.zip") as archive:
        verify_shader_sources(archive, stage)
        shader_manifests = archive_shader_manifests(archive)
    (stage / "build").mkdir(exist_ok=True)
    libraries = {name for backend in backends for name in runtime_libraries(backend, queue_rows(plan))}
    for name in sorted(libraries):
        runtime = next((Path(entry) / name for entry in os.get_exec_path() if (Path(entry) / name).is_file()), None)
        require(runtime is not None, f"Missing {name} on PATH")
        shutil.copyfile(runtime, stage / "build" / name)
    for name, args in build_commands(backends, schema, profile, queue_rows(plan)).items():
        command(args, stage, destination / name)
        record["commands"][name] = args
    for backend in backends:
        names = build_artifacts(backend, schema, shader_manifests, profile, queue_rows(plan))
        record["artifacts"][backend] = {name: digest(stage / name) for name in names}
    record["build_logs"] = {name: digest(destination / name) for name in record["commands"]}
    dump(destination / "build.json", record)
    verify_build(root, side, plan, record)
    return record


def verify_build(root, side, plan, record):
    revision, backends = plan[side], plan["backends"]
    require(isinstance(record, dict) and record.get("revision") == revision
            and isinstance(record.get("identity"), str) and record["identity"].startswith(revision + "-"),
            f"{side}: missing or stale build revision")
    destination = root / side
    stage = destination / "source"
    archive = destination / "source.zip"
    require(digest(archive) == record["archive_sha256"], f"{side}: stale source archive")
    try:
        with ZipFile(archive) as source:
            prepared = prepared_sources(source, plan, side, record["identity"])
            verify_shader_sources(source, stage)
            shader_manifests = archive_shader_manifests(source)
        prepared.verify(stage)
    except (BadZipFile, KeyError, ValueError) as error:
        raise ValueError(f"{side}: {error}") from error
    require(record.get("placement") == plan.get("placement", {}).get(side), f"{side}: the build names a different mesh placement")
    validate_build_metadata(side, record, backends, plan["schema"], shader_manifests, plan_profile(plan), queue_rows(plan))
    require(prepared.before == record["sources"]["before"], f"{side}: incomplete or stale pre-instrumentation hashes")
    require(set(prepared.patched) == set(record["sources"]["after"]),
            f"{side}: incomplete or stale instrumented hashes")
    require(set(prepared.drivers) == set(record["drivers"]), f"{side}: missing driver hashes")
    require(record["driver_origin"] == prepared.origin, f"{side}: driver origin differs from the reviewed adapter")
    for name, hash_value in record["build_logs"].items():
        require(digest(destination / name) == hash_value, f"{side}: stale build log {name}")
    for entries in (record["sources"]["after"], record["drivers"]):
        for file, hash_value in entries.items():
            require(digest(stage / file) == hash_value, f"{side}: stale build source {file}")
    for backend in backends:
        for file, hash_value in record["artifacts"][backend].items():
            require(digest(stage / file) == hash_value, f"{side}: stale artifact {file}")
    return prepared.adapter


def environment():
    env = os.environ.copy()
    for key in list(env):
        if key.startswith(("VK_LOADER_", "VK_LAYER_", "VK_APIDUMP_", "VK_KHRONOS_")) or key in (
                "VK_INSTANCE_LAYERS", "MRKN_D3D12_DEBUG", "SDL_WINDOW_ACTIVATE_WHEN_RAISED"):
            env.pop(key)
    env["VK_LOADER_LAYERS_DISABLE"] = "~all~"
    return env


def collect(root, source, plan, launch, records, build_record, env, desktop=None):
    path = root / launch.log
    path.parent.mkdir(parents=True, exist_ok=True)
    output = root / launch.images
    if launch.mode == "check":
        output.mkdir(parents=True, exist_ok=True)
    stage = source / build_side(launch) / "source"
    binary = launch_binary(plan, launch)
    binary_hash = build_record["artifacts"][launch.backend][binary]
    require(digest(stage / binary) == binary_hash, f"{launch.log}: stale executable")
    nonce = uuid4().hex
    args = launch_command(source, plan, launch, nonce)
    load_limited = "outside_load" in plan
    busy = busy_time() if load_limited else 0
    started = time.perf_counter_ns()
    watch = PROFILES[plan_profile(plan)].watch
    with watch(root, plan, launch) as watched, path.open("wb") as log, subprocess.Popen(
            args, cwd=stage, env=env, stdout=log, stderr=subprocess.STDOUT) as proc, followed(desktop, launch, proc):
        try:
            code = proc.wait(timeout=300)
        except subprocess.TimeoutExpired:
            proc.kill()
            proc.wait()
            raise ValueError(f"{launch.log}: timed out waiting for renderer or requested presentation mode") from None
    finished = time.perf_counter_ns()
    processors = {"cpu_100ns": {"busy": busy_time() - busy, "own": process_time(proc)}} if load_limited else {}
    receipt = {"log": launch.log, "pid": proc.pid, "nonce": nonce, "exit": code,
               "binary_sha256": binary_hash, "started_ns": started, "finished_ns": finished,
               "log_sha256": digest(path),
               "command": args, **processors, **watched}
    with records.open("a", encoding="utf-8") as file:
        file.write(json.dumps(receipt) + "\n")
    if code:
        last = path.read_text(encoding="utf-8", errors="replace").splitlines()[-5:]
        raise ValueError(f"{launch.log}: process exited {code}. {' '.join(last)}")
    require(digest(stage / binary) == binary_hash, f"{launch.log}: stale executable after launch")
    return receipt


def checked_launch(root, plan, launch, receipt, record, oracle, original_root=None):
    try:
        require(isinstance(receipt, dict) and receipt.get("log") == launch.log,
                "missing or out-of-order launch receipt")
        require(type(receipt.get("exit")) is int and receipt["exit"] == 0,
                f"missing or unsuccessful launch exit status: {receipt.get('exit')!r}")
        require(positive_int(receipt.get("pid")), "missing or invalid launch PID")
        validate_launch_command(plan, launch, receipt, original_root)
        binary = launch_binary(plan, launch)
        require(receipt.get("binary_sha256") == record["artifacts"][launch.backend][binary],
                "stale executable receipt")
        return PROFILES[plan_profile(plan)].read_launch(root, plan, launch, receipt, record, oracle)
    except (OSError, ValueError) as error:
        raise ValueError(f"{launch.log}: {error}") from error


def plan_metrics(plan):
    if not SCHEMAS[plan["schema"]].m12_policy:
        return None
    pinned = pinned_metrics(SUPPORT / M12_METRICS)
    for row in queue_rows(plan):
        backend, name = row.split("/")
        reference = "/quad-10000-full-reference/"
        pinned.update({key.replace(reference, f"/{name}/"): blocks for key, blocks in pinned.items()
                       if key.startswith(backend + "/") and reference in key})
    if is_confirmation(plan):
        scope = f"{plan['backends'][0]}/{plan['confirms']['mode']}/"
        pinned = {key: blocks for key, blocks in pinned.items() if key.startswith(scope)}
    return pinned


def needs_redraw(plan):
    return SCHEMAS[plan["schema"]].m12_policy and any(
        launch.mode == "normal" for launch in PROFILES[plan_profile(plan)].launches(plan))


def replay(root):
    plan = load(root / "plan.json", unique=True)
    validate_plan(plan)
    if needs_redraw(plan):
        read_record(root, plan)
    if is_confirmation(plan):
        return replay_confirmation(root, plan)
    report, *_ = read_run(root, plan)
    return report


def read_run(root, plan):
    oracle = load(root / "rgb-hashes.json")
    require(digest(root / "rgb-hashes.json") == digest(SUPPORT / "verification/compare/rgb-hashes.json"), "wrong image oracle")
    builds = read_builds(root, plan)
    runs, calibration = read_timings(root, plan, builds, oracle)
    return report_runs(plan, builds, runs, calibration, verify_matches(runs)), builds, runs


def left_out(plan):
    return [name for name in PROFILES[plan_profile(plan)].workloads(plan) if name not in plan["workloads"]]


DEFAULT_FONT_HASHES = {
    MODULE + "default_font/module.jai": "e4a2891b779b38f78e8fcfb0e9c0c38a6dad98ad1d35ac4bde612933bce29e64",
    MODULE + "font_files/builtin_masks.jai": "97db51da957756c2af559f45c91d782dbff71ecc5f31f9d9a2e30819aefb7fb9",
}
SUN_RENDERERS = {"vulkan": MODULE + "vulkan/shaders.jai", "d3d12": MODULE + "d3d12/meshes.jai"}
MATERIALS = MODULE + "materials.jai"
QUEUE_INPUTS = (MODULE + "shapes.jai", MODULE + "textures.jai", *DEFAULT_FONT_HASHES, MATERIALS, *SUN_RENDERERS.values())


def available_rows(profile, rows, sources):
    if profile != "common":
        return rows if all(LIT_MESH_SHADER in source for source in sources) else without_lit(rows)
    if not all(MODULE + "shapes.jai" in source and b"load_texture_from_image ::" in source.get(MODULE + "textures.jai", b"")
               for source in sources):
        return []
    same_font = all(any(sha256(source.get(path, b"")).hexdigest() == expected for path, expected in DEFAULT_FONT_HASHES.items())
                    for source in sources)
    sun = {backend for backend, path in SUN_RENDERERS.items()
           if all(b"draw_shaded_mesh ::" in source.get(path, b"") for source in sources)}
    if any(b'refused_without_vulkan("draw_mesh", " with a shader in the material")' in source.get(MATERIALS, b"")
           for source in sources):
        sun.discard("d3d12")
    return [row for row in rows if (same_font or not row.endswith("/text"))
            and ("/sun-" not in row or row.split("/")[0] in sun)]


def selected_rows(repo, settings, rows):
    profile = plan_profile(settings)
    paths = QUEUE_INPUTS if profile == "common" else (LIT_MESH_SHADER,)
    sources = []
    for revision in (settings["baseline"], settings["candidate"]):
        names = git(repo, "ls-tree", "--name-only", revision, "--", *paths).splitlines()
        sources.append({name: subprocess.check_output(["git", "-C", repo, "show", f"{revision}:{name}"]) for name in names})
    return available_rows(profile, rows, sources)


def read_builds(root, plan):
    builds, adapters = {}, {}
    for side in ("baseline", "candidate"):
        builds[side] = load(root / side / "build.json")
        adapters[side] = verify_build(root, side, plan, builds[side])
    validate_matching_runtime(builds, plan["backends"])
    adapter_labels = plan.get("driver_adapters", adapters if plan["schema"] == 1 else None)
    require(adapter_labels == adapters, "reviewed driver labels differ from the plan")
    if SCHEMAS[plan["schema"]].queue or left_out(plan):
        sources = []
        for side in builds:
            with ZipFile(root / side / "source.zip") as archive:
                sources.append({name: archive.read(name) for name in (*QUEUE_INPUTS, LIT_MESH_SHADER) if name in archive.namelist()})
        profile = plan_profile(plan)
        expected = available_rows(profile, PROFILES[profile].workloads(plan), sources)
        require(plan["workloads"] == expected, "queue workloads differ from the two archived revisions" if profile == "common" else
                f"the plan leaves out {', '.join(left_out(plan))}, but both revisions have the calls for lit meshes")
    if SCHEMAS[plan["schema"]].m12_policy:
        require(builds["baseline"]["identity"] != builds["candidate"]["identity"],
                "both sides use one build. The M12 profile needs two independent clean builds")
    return builds


def saved_receipts(root):
    return (root / "launches.jsonl").read_text(encoding="utf-8").splitlines()


def reject_stopped_run(root, plan, builds, oracle):
    profile = PROFILES[plan_profile(plan)]
    slots, receipts = list(profile.launches(plan)), saved_receipts(root)
    if len(receipts) >= len(slots):
        return
    profile.check_runs(plan, {
        launch: checked_launch(root, plan, launch, json.loads(payload), builds[build_side(launch)], oracle)
        for launch, payload in zip(slots, receipts)})
    raise ValueError(f"the run stopped after {len(receipts)} of {len(slots)} launches")


def read_timings(root, plan, builds, oracle):
    if plan_profile(plan) != "common":
        reject_stopped_run(root, plan, builds, oracle)
    snapshots = validate_host(root, plan)
    block_end = dict(zip(snapshots, list(snapshots.values())[1:]))
    calibration = load(root / "calibration.json", unique=SCHEMAS[plan["schema"]].m12_policy)
    require(isinstance(calibration, dict) and calibration.get("run_id") == plan["run_id"]
            and positive_int(calibration.get("published_ns")) and
            snapshots["calibration"] < calibration["published_ns"] <= snapshots["comparison"],
            "calibration was not published before the candidate timings")
    profile = PROFILES[plan_profile(plan)]
    slots = list(profile.launches(plan))
    receipts = saved_receipts(root)
    require(len(receipts) == len(slots), f"missing or extra launches: expected {len(slots)}, got {len(receipts)}")
    runs, seen = {}, set()
    original_root = None
    end = 0
    for launch, payload in zip(slots, receipts):
        receipt = json.loads(payload)
        require(isinstance(receipt, dict), f"{launch.log}: malformed launch receipt")
        try:
            started, finished = receipt_times(receipt)
        except ValueError as error:
            raise ValueError(f"{launch.log}: {error}") from error
        nonce = receipt.get("nonce")
        require(isinstance(nonce, str) and nonce not in seen and end <= started,
                f"{launch.log}: invalid nonce or duplicate or overlapping launch")
        require(snapshots[launch.block] <= started < finished <= block_end[launch.block],
                f"{launch.log}: launch outside its host snapshot window")
        if launch.block == "calibration":
            require(finished <= calibration["published_ns"], "calibration includes later measurements")
        seen.add(nonce)
        end = finished
        runs[launch] = checked_launch(root, plan, launch, receipt, builds[build_side(launch)], oracle, original_root)
        if original_root is None:
            original_root = validate_launch_command(plan, launch, receipt)
    if needs_redraw(plan):
        check_record(root, plan, [json.loads(payload) for payload in receipts], runs)
    profile.check_runs(plan, runs)
    return runs, calibration


def common_bands(plan, runs):
    bands = {"limits": calibrate(runs)}
    pinned = plan_metrics(plan)
    if pinned is not None:
        require_pinned(bands["limits"].keys(), pinned)
    if SCHEMAS[plan["schema"]].distinct_meshes:
        bands["distinct_limits"] = contrast_limits(runs)
    return bands


def common_report(plan, runs, calibration):
    require(same_json(calibration.get("limits"), calibrate(runs)), "calibration bands differ from the saved controls")
    same_revision = plan["baseline"] == plan["candidate"]
    result = grade(runs, calibration["limits"], allow_gain=not plan["smoke"] and not same_revision,
                   same_revision=same_revision, pinned=plan_metrics(plan))
    if SCHEMAS[plan["schema"]].distinct_meshes:
        noise = contrast_limits(runs)
        require(noise and same_json(calibration.get("distinct_limits"), noise),
                "distinct calibration bands differ from the saved controls")
        result["distinct_meshes"] = distinct_report(runs, noise)
    return result


def report_runs(plan, builds, runs, calibration, inputs):
    result = PROFILES[plan_profile(plan)].report(plan, runs, calibration)
    result.update(plan=plan, inputs=inputs, launches=len(runs), build_revisions={side: builds[side]["revision"] for side in builds})
    if SCHEMAS[plan["schema"]].m12_policy:
        result["build_identities"] = {side: builds[side]["identity"] for side in builds}
    if any("/sun-" in row for row in queue_rows(plan)):
        result["sun_shaders"] = {path: builds["baseline"]["drivers"][path] for path in SUN_SHADERS}
    if missing := left_out(plan):
        result["left_out"] = missing
    return result


def confirmation_root(original, backend, mode):
    return original / "confirmations" / f"{backend}-{mode}"


def confirmation_plan(original, original_plan, backend, mode, run_id, reason):
    names = (*CONFIRMED_EVIDENCE, RECORD) if (original / RECORD).is_file() else CONFIRMED_EVIDENCE
    evidence = {name: digest(original / name) for name in names}
    return {**original_plan, "run_id": run_id, "backends": [backend], "full_reason": reason,
            "confirms": {"run_id": original_plan["run_id"], "mode": mode, "sha256": evidence}}


def load_original_plan(original):
    plan = load(original / "plan.json", unique=True)
    validate_plan(plan)
    require(SCHEMAS[plan["schema"]].m12_policy and not is_confirmation(plan) and not plan["smoke"]
            and plan["baseline"] != plan["candidate"],
            "a confirmation needs the original complete M12 comparison of two revisions")
    folders = {f"{backend}-{mode}" for backend in plan["backends"] for mode in PROFILES[plan_profile(plan)].modes}
    unexpected = sorted(path.name for path in original.glob("confirmations/*") if path.name not in folders or not path.is_dir())
    require(not unexpected, f"unexpected entries in confirmations: {', '.join(unexpected)}")
    return plan


def unresolved(report, backend, mode):
    require(report["verdict"] == "inconclusive",
            f"the original comparison is {report['verdict']}. Only an inconclusive one can be confirmed")
    rows = [row for row in report["blocking"]
            if (row["backend"], row["mode"], row["result"]) == (backend, mode, "inconclusive")]
    require(rows, f"{backend} {mode} has no blocking uncertainty to confirm")
    return rows


def host_settings(root):
    return validate_host_settings(load(root / "host.json")["initial"], "initial host")


def launch_nonces(root):
    return {json.loads(line)["nonce"] for line in (root / "launches.jsonl").read_text(encoding="utf-8").splitlines()}


def replay_confirmation(root, plan):
    (backend,), mode, original = plan["backends"], plan["confirms"]["mode"], root.parent.parent
    require(root == confirmation_root(original, backend, mode),
            f"a confirmation belongs in its original run at confirmations/{backend}-{mode}, once per API and mode")
    source_plan = load_original_plan(original)
    require(plan == confirmation_plan(original, source_plan, backend, mode, plan["run_id"], plan["full_reason"]),
            "the confirmation does not match the evidence, revisions, inputs or rules of its original run")
    require(launch_nonces(root).isdisjoint(launch_nonces(original)), "the confirmation reuses launches of its original run")
    before, builds, original_runs = read_run(original, source_plan)
    findings = unresolved(before, backend, mode)
    runs, calibration = read_timings(root, plan, builds, {})
    require(host_settings(root) == host_settings(original), "the confirmation ran on a different host or display setup")
    require(not needs_redraw(plan) or read_record(root, plan)["ready"] == read_record(original, source_plan)["ready"],
            "the confirmation redrew the desktop on another display or in another corner")
    started, finished = load(root / "host.json")["started"], load(original / "finish-host.json")["utc"]
    require(datetime.fromisoformat(started) >= datetime.fromisoformat(finished),
            "the confirmation started before its original run finished")
    report = report_runs(plan, builds, runs, calibration, verify_matches(original_runs, runs))
    return confirmation_report(report, source_plan["run_id"], findings)


def validate_plan(plan):
    require(isinstance(plan, dict) and type(plan.get("schema")) is int and plan["schema"] in SCHEMAS
            and plan.get("backends") in ([*BACKENDS], ["vulkan"], ["d3d12"])
            and (plan_profile(plan) == "common" or plan_profile(plan) in PROFILES and SCHEMAS[plan["schema"]].m12_policy),
            "unrecognized comparison plan")
    for name, pattern in (("run_id", r"[0-9a-f]{32}"), ("baseline", r"[0-9a-f]{40}"), ("candidate", r"[0-9a-f]{40}")):
        require(isinstance(plan.get(name), str) and re.fullmatch(pattern, plan[name]), f"missing or invalid plan {name}")
    require(isinstance(plan.get("smoke"), bool), "invalid smoke profile flag")
    for name, minimum, maximum in (("pairs", 5, 20), ("warmup", 1, 1000), ("samples", 1, 2000)):
        require(positive_int(plan.get(name)) and minimum <= plan[name] <= maximum, f"missing or out-of-range plan {name}")
    if SCHEMAS[plan["schema"]].queue:
        require(plan_profile(plan) == "common" and isinstance(plan.get("workloads"), list), "missing queue workloads")
    if plan_profile(plan) != "common":
        return PROFILES[plan["profile"]].validate_plan(plan)
    if SCHEMAS[plan["schema"]].m12_policy:
        validate_m12_plan(plan)
    else:
        require(not plan.keys() & {"metrics_sha256", "confirms"}, "M12 plan fields need schema 4 or 6")
    require(plan["smoke"] or ((plan["backends"] == [*BACKENDS] or is_confirmation(plan))
            and plan["warmup"] >= FULL_SETTINGS["warmup"] and plan["samples"] >= FULL_SETTINGS["samples"]),
            "release comparison needs both backends, at least 15 warmups and at least 100 samples")
    if "full_reason" in plan:
        require(not plan["smoke"] and has_text(plan["full_reason"]), "invalid full comparison reason")


def validate_m12_plan(plan):
    require(not plan["smoke"] and "full_reason" in plan
            and all(plan[name] == value for name, value in M12_SETTINGS.items()),
            "the M12 profile needs exactly 10 pairs, 15 warmups, 100 samples and a full comparison reason")
    require(plan.get("metrics_sha256") == M12_METRICS_HASH, "the plan does not pin the M12 metric keys")
    if "confirms" in plan:
        require(isinstance(plan["confirms"], dict) and plan["confirms"].get("mode") in MODES and len(plan["backends"]) == 1,
                "a confirmation covers one backend and one mode of its original run")


def start(root, plan):
    validate_plan(plan)
    require(sys.platform == "win32", "missing Windows desktop and GPU")
    root.mkdir(parents=True)
    dump(root / "plan.json", plan)
    env = environment()
    jacket = subprocess.check_output(["jaic", "--version"]).decode().strip()
    require(has_text(jacket), "missing Jacket compiler version")
    dump(root / "host.json", {"run_id": plan["run_id"], "started": clock(), "initial": host(), "python": sys.version,
                             "jacket": jacket,
                             "timing_environment": {"VK_LOADER_LAYERS_DISABLE": env["VK_LOADER_LAYERS_DISABLE"]}})
    return env


def execute(root, plan, repo):
    env = start(root, plan)
    (root / "rgb-hashes.json").write_bytes((SUPPORT / "verification/compare/rgb-hashes.json").read_bytes())
    oracle = load(root / "rgb-hashes.json")
    prepared = {side: prepare_build(root, repo, side, plan) for side in ("baseline", "candidate")}
    plan["driver_adapters"] = {side: sources.adapter for side, (_, sources) in prepared.items()}
    dump(root / "plan.json", plan)
    for side, adapter in plan["driver_adapters"].items():
        print(f"{side} workload driver: {adapter}", flush=True)
    builds = {side: compile_build(root, side, plan, record, sources) for side, (record, sources) in prepared.items()}
    validate_matching_runtime(builds, plan["backends"])
    return run_launches(root, root, plan, builds, oracle, env)


def execute_confirmation(root, plan):
    env = start(root, plan)
    original = root.parent.parent
    builds = {side: load(original / side / "build.json") for side in ("baseline", "candidate")}
    return run_launches(root, original, plan, builds, {}, env)


def run_launches(root, source, plan, builds, oracle, env):
    with redrawing(root, plan) if needs_redraw(plan) else nullcontext() as desktop:
        measure_launches(root, source, plan, builds, oracle, env, desktop)
    return replay(root)


def measure_launches(root, source, plan, builds, oracle, env, desktop):
    profile = PROFILES[plan_profile(plan)]
    runs = {}
    phase = None
    for launch in profile.launches(plan):
        if launch.block != phase:
            if runs:
                verify_matches(runs)
            if phase == "calibration":
                bands = profile.bands(plan, runs)
                dump(root / "calibration.json", {"run_id": plan["run_id"], **bands, "published_ns": time.perf_counter_ns()})
            phase = launch.block
            print(f"Running {phase}", flush=True)
            host_snapshot(root, phase, plan)
        record = builds[build_side(launch)]
        receipt = collect(root, source, plan, launch, root / "launches.jsonl", record, env, desktop)
        runs[launch] = checked_launch(root, plan, launch, receipt, record, oracle, source)
        if desktop and launch.mode == "normal":
            desktop.check(launch, receipt, runs[launch])
        profile.check_runs(plan, runs)
    host_snapshot(root, "finish", plan)


def print_report(report, root):
    verdict = report["verdict"]
    print(f"{verdict.upper()}: {root}")
    if "reason" in report:
        print(report["reason"])
        return
    if report["plan"]["smoke"]:
        print("Smoke sample plan. Release evidence requires the full sample plan.")
    for line in left_out_rows(report):
        print(line)
    if "control" in report["plan"]:
        print(f"The candidate contains the {report['plan']['control']} fault.")
    print(f"{report['launches']} launches across {', '.join(report['plan']['backends'])}")
    if "profile" in report:
        print(f"{len(report['blocking'])} findings block acceptance. "
              f"{report['reported_only']} uncertain metrics are reported only.")
    if "confirmation" in report:
        confirmation = report["confirmation"]
        print(f"Confirmation of {confirmation['original_run']} for {confirmation['backend']} {confirmation['mode']} "
              f"shows {confirmation['shows']}. {confirmation['next_step']}")
    for row in report.get("long_frames", []):
        if row["blocks"]:
            print(f"{row['result']} {row['backend']} normal {row['case']} long frames {row['frames']}")
    findings = [row for row in report["decisions"]
                if row.get("blocks", row["result"] in ("regression", "inconclusive"))]
    for row in findings[:15]:
        print(f"{row['result']} {row['backend']} {row['mode']} {row['case']} {row['metric']} "
              f"(limit {row['limit_ms']:.4f} ms, paired deviations {row['paired_deltas_ms']})")
    if len(findings) > 15:
        print(f"See report.json for all {len(findings)} findings.")


def compared_revisions(repo, args):
    return {
        "baseline": git(repo, "rev-parse", "--verify", "--end-of-options", args.baseline + "^{commit}"),
        "candidate": git(repo, "rev-parse", "--verify", "--end-of-options", args.candidate + "^{commit}"),
        "backends": [args.backend] if args.backend else [*BACKENDS],
    }


def profile_settings(repo, args, fields):
    settings = {**compared_revisions(repo, args), **fields}
    settings["workloads"] = selected_rows(repo, settings, settings["workloads"])
    return settings


def startup_plan(repo, args):
    require(not args.renderer_change, "the startup profile has no automatic selection. Give --full-reason or a --control with --smoke")
    settings = profile_settings(repo, args, plan_fields(args))
    plan = {"schema": 4, "run_id": uuid4().hex, **settings}
    validate_plan(plan)
    reason = plan.get("full_reason") or f"Check that the {plan['control']} control is found."
    return {"decision": "control" if "control" in plan else "full", "reason": reason, **settings}, plan


def profile_plan(fields):
    def make(repo, args):
        require(not args.renderer_change, f"the {args.profile} profile has no automatic selection. Give --full-reason or --smoke")
        settings = profile_settings(repo, args, fields(args))
        plan = {"schema": 4, "run_id": uuid4().hex, **settings}
        validate_plan(plan)
        decision, reason = ("smoke", "Smoke comparison requested.") if args.smoke else ("full", args.full_reason)
        return {"decision": decision, "reason": reason, **settings}, plan
    return make


def common_plan(repo, args):
    smoke = args.full_reason is None
    defaults = SMOKE_SETTINGS if smoke else FULL_SETTINGS
    settings = compared_revisions(repo, args)
    for name, default in defaults.items():
        value = getattr(args, name)
        settings[name] = default if value is None else value
    m12 = not smoke and settings["pairs"] == M12_SETTINGS["pairs"]
    plan = {"schema": 6 if m12 else 5, "run_id": uuid4().hex, **settings, "smoke": smoke}
    plan["workloads"] = selected_rows(repo, plan, queue_workloads(plan))
    if not smoke:
        plan["full_reason"] = args.full_reason
    if m12:
        plan["metrics_sha256"] = M12_METRICS_HASH
    validate_plan(plan)

    if not smoke:
        decision, reason = "full", args.full_reason
    else:
        if args.smoke:
            full_frames = FULL_SETTINGS["pairs"] * (FULL_SETTINGS["warmup"] + FULL_SETTINGS["samples"])
            full_samples = FULL_SETTINGS["pairs"] * FULL_SETTINGS["samples"]
            require(settings["pairs"] * (settings["warmup"] + settings["samples"]) < full_frames
                    and settings["pairs"] * settings["samples"] < full_samples,
                    "full sample settings require --full-reason")
        else:
            require(all(settings[name] <= limit for name, limit in SMOKE_SETTINGS.items()),
                    "automatic smoke is limited to 5 pairs, 2 warmups and 3 samples. Use --smoke or --full-reason.")
        decision, reason = "smoke", "Smoke comparison requested."
        if args.renderer_change:
            changed = git(repo, "-c", "core.quotepath=true", "diff", "--no-renames", "--name-only",
                          plan["baseline"], plan["candidate"], "--", *TIMING_PATHS)
            if not changed:
                decision, reason = "skip", "No renderer or benchmark input changed."
            elif not args.smoke:
                reason = "Renderer or benchmark input changed."
    preview = {"decision": decision, "reason": reason, **settings, "workloads": plan["workloads"], "left_out": left_out(plan)}
    if SCHEMAS[plan["schema"]].m12_policy:
        preview["profile"] = "M12 " + ("qualification" if plan["baseline"] == plan["candidate"] else "comparison")
    return preview, plan


@dataclass(frozen=True)
class Profile:
    plan: Callable
    read_launch: Callable
    bands: Callable
    report: Callable
    validate_plan: Callable | None = None
    workloads: Callable = lambda plan: ()
    launches: Callable = launches
    check_runs: Callable = lambda plan, runs: None
    watch: Callable = lambda root, plan, launch: nullcontext({})
    section: Callable = lambda report: ""
    modes: tuple[str, ...] = MODES


PROFILES = {
    "common": Profile(common_plan, read_launch, common_bands, common_report, workloads=queue_workloads),
    "startup": Profile(startup_plan, read_startup_launch, startup_bands, startup_report, validate_startup_plan,
                       startup_workloads, startup_launches, require_quiet, modes=(STARTUP_MODE,)),
    "focused": Profile(profile_plan(focused_fields), read_focused_launch, focused_bands, focused_report, validate_focused_plan,
                       focused_workloads, section=focused_section),
    "placement": Profile(profile_plan(placement_fields), read_placement_launch, focused_bands, placement_report,
                         validate_placement_plan, launches=placement_launches, watch=watch_placement, section=placement_section),
}


def written_report(report):
    return readable_report(report) + ("" if "reason" in report else PROFILES[plan_profile(report["plan"])].section(report))


def prepare_confirmation(original, backend, mode, reason):
    source_plan = load_original_plan(original)
    report, *_ = read_run(original, source_plan)
    findings = unresolved(report, backend, mode)
    require(validate_host_settings(host(), "initial host") == host_settings(original),
            "this host or display setup differs from the original run")
    plan = confirmation_plan(original, source_plan, backend, mode, uuid4().hex, reason)
    validate_plan(plan)
    return {"decision": "confirmation", "reason": reason, "original_run": source_plan["run_id"],
            "backend": backend, "mode": mode, **{name: plan[name] for name in M12_SETTINGS}, "findings": findings}, plan


def main(argv):
    parser = argparse.ArgumentParser(description="Compare matched Windows renderer benchmarks across two revisions.")
    parser.add_argument("baseline", nargs="?")
    parser.add_argument("candidate", nargs="?")
    parser.add_argument("output", nargs="?", type=Path)
    parser.add_argument("--replay", type=Path, help="recompute a verdict from saved evidence without using the GPU")
    parser.add_argument("--confirm", type=Path, metavar="RUN",
                        help="repeat calibration and both blocks once for one --backend and --mode of an inconclusive M12 run")
    parser.add_argument("--mode", choices=(*MODES, STARTUP_MODE), help="mode to repeat with --confirm")
    parser.add_argument("--dry-run", action="store_true", help="print the comparison decision as JSON without running it")
    parser.add_argument("--profile", choices=PROFILES, help="workloads and acceptance rules, common by default")
    parser.add_argument("--run", choices=RUNS, help="run of the focused profile, with its own backend and baseline")
    parser.add_argument("--proposed-limit", action="append", metavar="SIZE=MS",
                        help="startup limit for small or large without approval. Its results cannot be accepted")
    parser.add_argument("--control", choices=CONTROLS, help="build this known fault into the candidate of a startup --smoke run")
    parser.add_argument("--pairs", type=int)
    parser.add_argument("--warmup", type=int)
    parser.add_argument("--samples", type=int)
    profile = parser.add_mutually_exclusive_group()
    profile.add_argument("--smoke", action="store_true", help="run a smoke comparison with optional short sample settings")
    profile.add_argument("--full-reason", metavar="TEXT", help="run a full comparison and record why it is needed")
    parser.add_argument("--backend", choices=BACKENDS)
    parser.add_argument("--renderer-change", action="store_true",
                        help="run a short smoke comparison only when renderer or benchmark inputs differ")
    args = parser.parse_args(argv)
    if args.profile != "startup" and any((args.proposed_limit, args.control)):
        parser.error("--proposed-limit and --control need --profile startup")
    if (args.run is None) == (args.profile == "focused"):
        parser.error(f"--profile focused and --run {'|'.join(RUNS)} belong together")
    if args.replay:
        operands_or_flags = (args.baseline, args.candidate, args.output, args.dry_run, args.renderer_change, args.smoke)
        launch_settings = (args.full_reason, args.profile, args.backend, args.pairs, args.warmup, args.samples,
                           args.confirm, args.mode)
        if any(operands_or_flags) or any(value is not None for value in launch_settings):
            parser.error("--replay takes only the run directory")
    elif args.confirm:
        extra = (args.baseline, args.profile, args.pairs, args.warmup, args.samples)
        if (any(value is not None for value in extra) or args.renderer_change or args.smoke
                or None in (args.backend, args.mode, args.full_reason)):
            parser.error("--confirm RUN takes --backend, --mode and --full-reason, with an optional --dry-run")
    elif args.mode:
        parser.error("--mode needs --confirm")
    elif not all((args.baseline, args.candidate, args.output)):
        parser.error("provide BASELINE CANDIDATE OUTPUT or --replay OUTPUT")
    elif args.full_reason is None and not (args.smoke or args.renderer_change):
        parser.error("full comparisons now require --full-reason TEXT. Use --renderer-change or --smoke for a short check")
    if args.full_reason is not None:
        if args.renderer_change:
            parser.error("cannot combine --full-reason with --renderer-change")
        args.full_reason = args.full_reason.strip()
        if (len(args.full_reason.splitlines()) != 1 or args.full_reason.casefold() == "<reason>"
                or not any(character.isalnum() for character in args.full_reason)):
            parser.error("--full-reason needs a meaningful reason on one line")

    if args.confirm:
        original = args.confirm.resolve()
        root = confirmation_root(original, args.backend, args.mode)
    else:
        root = (args.replay or args.output).resolve()
    fresh = not root.exists() and not args.replay
    try:
        if args.replay:
            report = replay(root)
        elif args.confirm:
            require(fresh, f"{args.backend} {args.mode} already has its one confirmation")
            preview, plan = prepare_confirmation(original, args.backend, args.mode, args.full_reason)
            if args.dry_run:
                print(json.dumps(preview, allow_nan=False))
                return 0
            report = execute_confirmation(root, plan)
        else:
            require(fresh, "output directory already exists. Specify a fresh output directory.")
            repo = Path(git(Path.cwd(), "rev-parse", "--show-toplevel"))
            preview, plan = PROFILES[args.profile or "common"].plan(repo, args)
            if args.dry_run:
                print(json.dumps(preview, allow_nan=False))
                return 0
            if preview["decision"] == "skip":
                root.mkdir(parents=True)
                report = {"verdict": "skipped", "reason": preview["reason"], "plan": plan}
            else:
                report = execute(root, plan, repo)
    except (KeyError, IndexError, TypeError, OSError, ValueError, subprocess.SubprocessError) as error:
        report = {"verdict": "invalid", "reason": str(error)}
    if fresh and not args.dry_run and root.is_dir():
        dump(root / "report.json", report)
        (root / "report.md").write_text(written_report(report), encoding="utf-8")
    print_report(report, root)
    if args.replay:
        print(json.dumps(report, allow_nan=False))
    return {"pass": 0, "skipped": 0, "regression": 1, "invalid": 2, "inconclusive": 3, "rejected": 3,
            "unapproved": 3, "undetected": 3}[report["verdict"]]
