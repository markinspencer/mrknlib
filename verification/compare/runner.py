import argparse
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

from .driver import reconstruct
from .evidence import BACKENDS, BLOCKS, launches, read_launch, receipt_times, require
from .instrument import MODULE, digest
from .metadata import (build_artifacts, build_commands, build_side, executable, has_offset_timestamp, has_text,
                       launch_command, positive_int, validate_build_metadata, validate_host_settings,
                       validate_launch_command, validate_matching_runtime)
from .report import calibrate, contrast_limits, distinct_report, grade, readable_report, verify_matches


SUPPORT = Path(__file__).resolve().parents[2]
RENDERER_PATHS = (
    f":(glob){MODULE}**/*.jai", "shaders", "tools/build-shaders.ps1",
    "verification/benchmark.py", "verification/large_mesh.py", "verification/compare", "verification/fixtures/benchmark*.jai",
    "verification/fixtures/large_mesh*.jai", "verification/fixtures/compare_*.jai",
    "verification/fixtures/capture", "verification/fixtures/renderer_check.jai",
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


def load(path):
    return json.loads(path.read_text(encoding="utf-8"))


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
    for phase in ("checks", *BLOCKS, "finish"):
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


def prepare_build(root, repo, side, revision, smoke, schema=1):
    destination = root / side
    destination.mkdir()
    archive = destination / "source.zip"
    git(repo, "-c", "core.autocrlf=false", "archive", "--format=zip", f"--output={archive}", revision)
    stage = destination / "source"
    identity = f"{revision}-{uuid4().hex}"
    try:
        with ZipFile(archive) as source:
            prepared = reconstruct(source, SUPPORT, revision, identity, smoke, schema)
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
    return record, prepared


def build(root, repo, side, revision, backends, *, smoke=False, schema=1):
    record, prepared = prepare_build(root, repo, side, revision, smoke, schema)
    return compile_build(root, side, record, prepared, backends, smoke, schema)


def verify_shader_sources(archive, stage):
    expected = {name for name in archive.namelist() if name.startswith("shaders/") and not name.endswith("/")}
    actual = {path.relative_to(stage).as_posix() for path in (stage / "shaders").rglob("*") if path.is_file()}
    require(expected and expected == actual, "staged shader source inventory differs from the archive")
    require("tools/build-shaders.ps1" in archive.namelist(), "missing archived shader build script")
    for name in sorted(expected | {"tools/build-shaders.ps1"}):
        require((stage / name).is_file() and (stage / name).read_bytes() == archive.read(name),
                f"staged shader build input differs from the archive: {name}")


LEGACY_SHADER_BUILDERS = {"822a0a52be7b52438c78a96330fc1c85807038858f0125a75dbea0ab496857ec"}


def archive_requires_vulkan_defaults(archive):
    script = archive.read("tools/build-shaders.ps1").replace(b"\r\n", b"\n")
    return sha256(script).hexdigest() not in LEGACY_SHADER_BUILDERS


def compile_build(root, side, record, prepared, backends, smoke, schema=1):
    destination = root / side
    stage = destination / "source"
    prepared.verify(stage)
    with ZipFile(destination / "source.zip") as archive:
        verify_shader_sources(archive, stage)
        vulkan_defaults = archive_requires_vulkan_defaults(archive)
    (stage / "build").mkdir(exist_ok=True)
    sdl = next((Path(entry) / "SDL3.dll" for entry in os.get_exec_path()
                if (Path(entry) / "SDL3.dll").is_file()), None)
    require(sdl is not None, "Missing SDL3.dll on PATH")
    runtime = stage / "build/SDL3.dll"
    shutil.copyfile(sdl, runtime)
    for name, args in build_commands(backends, schema).items():
        command(args, stage, destination / name)
        record["commands"][name] = args
    for backend in backends:
        names = build_artifacts(backend, schema, vulkan_defaults=vulkan_defaults)
        record["artifacts"][backend] = {name: digest(stage / name) for name in names}
    record["build_logs"] = {name: digest(destination / name) for name in record["commands"]}
    dump(destination / "build.json", record)
    verify_build(root, side, record["revision"], record, backends, smoke=smoke, schema=schema)
    return record


def verify_build(root, side, revision, record, backends, *, smoke=False, schema=1):
    require(isinstance(record, dict) and record.get("revision") == revision
            and isinstance(record.get("identity"), str) and record["identity"].startswith(revision + "-"),
            f"{side}: missing or stale build revision")
    destination = root / side
    stage = destination / "source"
    archive = destination / "source.zip"
    require(digest(archive) == record["archive_sha256"], f"{side}: stale source archive")
    try:
        with ZipFile(archive) as source:
            prepared = reconstruct(source, SUPPORT, revision, record["identity"], smoke, schema)
            verify_shader_sources(source, stage)
            vulkan_defaults = archive_requires_vulkan_defaults(source)
        prepared.verify(stage)
    except (BadZipFile, KeyError, ValueError) as error:
        raise ValueError(f"{side}: {error}") from error
    validate_build_metadata(side, record, backends, schema, vulkan_defaults=vulkan_defaults)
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


def collect(root, plan, launch, records, build_record, env):
    path = root / launch.log
    path.parent.mkdir(parents=True, exist_ok=True)
    output = root / launch.images
    if launch.mode == "check":
        output.mkdir(parents=True, exist_ok=True)
    stage = root / build_side(launch) / "source"
    binary = executable(launch.driver, launch.backend)
    binary_hash = build_record["artifacts"][launch.backend][binary]
    require(digest(stage / binary) == binary_hash, f"{launch.log}: stale executable")
    nonce = uuid4().hex
    args = launch_command(root, plan, launch, nonce)
    started = time.perf_counter_ns()
    with path.open("wb") as log, subprocess.Popen(args, cwd=stage, env=env, stdout=log,
                                                  stderr=subprocess.STDOUT) as proc:
        try:
            code = proc.wait(timeout=300)
        except subprocess.TimeoutExpired:
            proc.kill()
            proc.wait()
            raise ValueError(f"{launch.log}: timed out waiting for renderer or requested presentation mode") from None
    finished = time.perf_counter_ns()
    receipt = {"log": launch.log, "pid": proc.pid, "nonce": nonce, "exit": code,
               "binary_sha256": binary_hash, "started_ns": started, "finished_ns": finished,
               "log_sha256": digest(path),
               "command": args}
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
        binary = executable(launch.driver, launch.backend)
        require(receipt.get("binary_sha256") == record["artifacts"][launch.backend][binary],
                "stale executable receipt")
        return read_launch(root, plan, launch, receipt, record, oracle)
    except (OSError, ValueError) as error:
        raise ValueError(f"{launch.log}: {error}") from error


def replay(root):
    plan = load(root / "plan.json")
    validate_plan(plan)
    oracle = load(root / "rgb-hashes.json")
    require(digest(root / "rgb-hashes.json") == digest(SUPPORT / "verification/compare/rgb-hashes.json"), "wrong image oracle")
    builds, adapters = {}, {}
    for side in ("baseline", "candidate"):
        builds[side] = load(root / side / "build.json")
        adapters[side] = verify_build(root, side, plan[side], builds[side], plan["backends"], smoke=plan["smoke"],
                                      schema=plan["schema"])
    validate_matching_runtime(builds, plan["backends"])
    adapter_labels = plan.get("driver_adapters", adapters if plan["schema"] == 1 else None)
    require(adapter_labels == adapters, "reviewed driver labels differ from the plan")
    snapshots = validate_host(root, plan)
    block_end = dict(zip(("checks", *BLOCKS), list(snapshots.values())[1:]))
    calibration = load(root / "calibration.json")
    require(isinstance(calibration, dict) and calibration.get("run_id") == plan["run_id"]
            and positive_int(calibration.get("published_ns")) and
            snapshots["calibration"] < calibration["published_ns"] <= snapshots["comparison"],
            "calibration was not published before the candidate timings")
    slots = list(launches(plan))
    receipts = (root / "launches.jsonl").read_text(encoding="utf-8").splitlines()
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
    inputs = verify_matches(runs)
    require(calibration.get("limits") == calibrate(runs), "calibration bands differ from the saved controls")
    same_revision = plan["baseline"] == plan["candidate"]
    result = grade(runs, calibration["limits"], allow_gain=not plan["smoke"] and not same_revision,
                   same_revision=same_revision)
    if plan["schema"] == 2:
        noise = contrast_limits(runs)
        require(noise and calibration.get("distinct_limits") == noise, "distinct calibration bands differ from the saved controls")
        result["distinct_meshes"] = distinct_report(runs, noise)
    result.update(plan=plan, inputs=inputs, launches=len(runs), build_revisions={side: builds[side]["revision"] for side in builds})
    return result


def validate_plan(plan):
    require(isinstance(plan, dict) and type(plan.get("schema")) is int and plan["schema"] in (1, 2)
            and plan.get("backends") in ([*BACKENDS], ["vulkan"], ["d3d12"]),
            "unrecognized comparison plan")
    for name, pattern in (("run_id", r"[0-9a-f]{32}"), ("baseline", r"[0-9a-f]{40}"), ("candidate", r"[0-9a-f]{40}")):
        require(isinstance(plan.get(name), str) and re.fullmatch(pattern, plan[name]), f"missing or invalid plan {name}")
    require(isinstance(plan.get("smoke"), bool), "invalid smoke profile flag")
    for name, minimum, maximum in (("pairs", 5, 20), ("warmup", 1, 1000), ("samples", 1, 2000)):
        require(positive_int(plan.get(name)) and minimum <= plan[name] <= maximum, f"missing or out-of-range plan {name}")
    require(plan["smoke"] or (plan["backends"] == [*BACKENDS] and plan["warmup"] >= 15 and plan["samples"] >= 100),
            "release comparison needs both backends, at least 15 warmups and at least 100 samples")


def execute(root, plan, repo):
    validate_plan(plan)
    require(sys.platform == "win32", "missing Windows desktop and GPU")
    root.mkdir(parents=True)
    dump(root / "plan.json", plan)
    (root / "rgb-hashes.json").write_bytes((SUPPORT / "verification/compare/rgb-hashes.json").read_bytes())
    oracle = load(root / "rgb-hashes.json")
    env = environment()
    jacket = subprocess.check_output(["jaic", "--version"]).decode().strip()
    require(has_text(jacket), "missing Jacket compiler version")
    dump(root / "host.json", {"run_id": plan["run_id"], "started": clock(), "initial": host(), "python": sys.version,
                             "jacket": jacket,
                             "timing_environment": {"VK_LOADER_LAYERS_DISABLE": env["VK_LOADER_LAYERS_DISABLE"]}})
    prepared = {side: prepare_build(root, repo, side, plan[side], plan["smoke"], plan["schema"])
                for side in ("baseline", "candidate")}
    plan["driver_adapters"] = {side: sources.adapter for side, (_, sources) in prepared.items()}
    dump(root / "plan.json", plan)
    for side, adapter in plan["driver_adapters"].items():
        print(f"{side} workload driver: {adapter}", flush=True)
    builds = {side: compile_build(root, side, record, sources, plan["backends"], plan["smoke"], plan["schema"])
              for side, (record, sources) in prepared.items()}
    validate_matching_runtime(builds, plan["backends"])
    runs = {}
    phase = None
    for launch in launches(plan):
        if launch.block != phase:
            if runs:
                verify_matches(runs)
            if phase == "calibration":
                calibration = {"run_id": plan["run_id"], "limits": calibrate(runs)}
                if plan["schema"] == 2:
                    calibration["distinct_limits"] = contrast_limits(runs)
                dump(root / "calibration.json", {**calibration, "published_ns": time.perf_counter_ns()})
            phase = launch.block
            print(f"Running {phase}", flush=True)
            host_snapshot(root, phase, plan)
        record = builds[build_side(launch)]
        receipt = collect(root, plan, launch, root / "launches.jsonl", record, env)
        runs[launch] = checked_launch(root, plan, launch, receipt, record, oracle, root)
    host_snapshot(root, "finish", plan)
    return replay(root)


def print_report(report, root):
    verdict = report["verdict"]
    print(f"{verdict.upper()}: {root}")
    if "reason" in report:
        print(report["reason"])
        return
    if report["plan"]["smoke"]:
        print("Smoke sample plan. Release evidence requires the default plan or larger samples.")
    print(f"{report['launches']} launches across {', '.join(report['plan']['backends'])}")
    findings = [row for row in report["decisions"] if row["result"] in ("regression", "inconclusive")]
    for row in findings[:15]:
        print(f"{row['result']} {row['backend']} {row['mode']} {row['case']} {row['metric']} "
              f"(limit {row['limit_ms']:.4f} ms, paired deviations {row['paired_deltas_ms']})")
    if len(findings) > 15:
        print(f"See report.json for all {len(findings)} findings.")


def main(argv):
    parser = argparse.ArgumentParser(description="Compare matched Windows renderer benchmarks across two revisions.")
    parser.add_argument("baseline", nargs="?")
    parser.add_argument("candidate", nargs="?")
    parser.add_argument("output", nargs="?", type=Path)
    parser.add_argument("--replay", type=Path, help="recompute a verdict from saved evidence without using the GPU")
    parser.add_argument("--pairs", type=int, default=5)
    parser.add_argument("--warmup", type=int)
    parser.add_argument("--samples", type=int)
    parser.add_argument("--smoke", action="store_true")
    parser.add_argument("--backend", choices=BACKENDS)
    parser.add_argument("--renderer-change", action="store_true",
                        help="run automatically when renderer or benchmark inputs differ")
    args = parser.parse_args(argv)
    if args.replay and any((args.baseline, args.candidate, args.output, args.renderer_change)):
        parser.error("--replay takes only the run directory")
    if not args.replay and not all((args.baseline, args.candidate, args.output)):
        parser.error("provide BASELINE CANDIDATE OUTPUT or --replay OUTPUT")
    root = (args.replay or args.output).resolve()
    fresh = not root.exists() and not args.replay
    try:
        if args.replay:
            report = replay(root)
        else:
            require(fresh, "output directory already exists. Specify a fresh output directory.")
            repo = Path(git(Path.cwd(), "rev-parse", "--show-toplevel"))
            plan = {
                "schema": 2,
                "run_id": uuid4().hex,
                "baseline": git(repo, "rev-parse", "--verify", "--end-of-options", args.baseline + "^{commit}"),
                "candidate": git(repo, "rev-parse", "--verify", "--end-of-options", args.candidate + "^{commit}"),
                "backends": [args.backend] if args.backend else [*BACKENDS],
                "pairs": args.pairs,
                "warmup": args.warmup if args.warmup is not None else (2 if args.smoke else 15),
                "samples": args.samples if args.samples is not None else (3 if args.smoke else 100),
                "smoke": args.smoke,
            }
            changed = git(repo, "diff", "--name-only", plan["baseline"], plan["candidate"], "--", *RENDERER_PATHS)
            if args.renderer_change and not changed:
                root.mkdir(parents=True)
                report = {"verdict": "skipped", "reason": "No renderer or benchmark input changed.", "plan": plan}
            else:
                report = execute(root, plan, repo)
    except (KeyError, IndexError, TypeError, OSError, ValueError, subprocess.SubprocessError) as error:
        report = {"verdict": "invalid", "reason": str(error)}
    if fresh and root.is_dir():
        dump(root / "report.json", report)
        (root / "report.md").write_text(readable_report(report), encoding="utf-8")
    print_report(report, root)
    if args.replay:
        print(json.dumps(report, allow_nan=False))
    return {"pass": 0, "skipped": 0, "regression": 1, "invalid": 2, "inconclusive": 3}[report["verdict"]]
