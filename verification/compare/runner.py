import argparse
from datetime import datetime, timezone
from hashlib import sha256
import json
import os
import shutil
from pathlib import Path
import subprocess
import sys
import time
from uuid import uuid4
from zipfile import ZipFile

from .evidence import BACKENDS, BLOCKS, launches, read_launch, require
from .instrument import digest, install, patch
from .report import calibrate, grade, readable_report, verify_matches


SUPPORT = Path(__file__).resolve().parents[2]
DRIVERS = ("compare_quad.jai", "compare_grid.jai", "compare_driver.jai")
OLD_FIXTURES = ("benchmark.jai", "benchmark_scene.jai", "large_mesh.jai", "large_mesh_scene.jai",
                "renderer_check.jai", "capture/module.jai")
LEGACY = "97b622f2bf0337407fbbfe40e251b94f0cf0ba7c"
RENDERER_PATHS = (
    "modules/mrknlib/vulkan", "modules/mrknlib/d3d12", "modules/mrknlib/window.jai",
    "modules/mrknlib/draw_data.jai", "modules/mrknlib/camera.jai", "modules/mrknlib/transforms.jai",
    "modules/mrknlib/module.jai", "shaders", "tools/build-shaders.ps1",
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


def host():
    result = subprocess.check_output(["powershell.exe", "-NoProfile", "-Command", HOST_QUERY])
    data = json.loads(result.decode("utf-8"))
    require(data["gpu"] and data["cpu"] and data["power"], "missing GPU, CPU or active power settings")
    return data


def host_settings(snapshot):
    return {
        **snapshot,
        "cpu": [{key: value for key, value in cpu.items() if key != "LoadPercentage"} for cpu in snapshot["cpu"]],
    }


def host_snapshot(root, phase, plan):
    snapshot = {"run_id": plan["run_id"], "utc": clock(), "host": host(), "monotonic_ns": time.monotonic_ns()}
    dump(root / f"{phase}-host.json", snapshot)
    return snapshot


def validate_host(root, plan):
    metadata = load(root / "host.json")
    require(metadata["run_id"] == plan["run_id"] and bool(metadata["python"]) and bool(metadata["jacket"]),
            "missing tool versions or mismatched host record")
    require(metadata["timing_environment"] == {"VK_LOADER_LAYERS_DISABLE": "~all~"},
            "wrong timing diagnostics environment")
    initial = host_settings(metadata["initial"])
    snapshots = {}
    for phase in ("checks", *BLOCKS, "finish"):
        snapshot = load(root / f"{phase}-host.json")
        require(snapshot["run_id"] == plan["run_id"] and host_settings(snapshot["host"]) == initial,
                f"{phase}: host GPU driver, display, OS, CPU or power settings changed")
        require(snapshot["utc"] and snapshot["monotonic_ns"] > 0, f"{phase}: missing host timestamp")
        snapshots[phase] = snapshot["monotonic_ns"]
    require(list(snapshots.values()) == sorted(set(snapshots.values())), "host snapshots are out of order")
    return snapshots


def command(args, cwd, log, env=None):
    with log.open("wb") as output:
        result = subprocess.run(args, cwd=cwd, env=env, stdout=output, stderr=subprocess.STDOUT, timeout=180)
    require(result.returncode == 0, f"command exited {result.returncode}. See {log}")


def build(root, repo, side, revision, backends):
    destination = root / side
    destination.mkdir()
    archive = destination / "source.zip"
    git(repo, "-c", "core.autocrlf=false", "archive", "--format=zip", f"--output={archive}", revision)
    stage = destination / "source"
    with ZipFile(archive) as source:
        source.extractall(stage)
    archive_hash = digest(archive)
    identity = f"{revision}-{uuid4().hex}"
    record = {"identity": identity, "revision": revision, "archive_sha256": archive_hash,
              "sources": install(stage, SUPPORT), "drivers": {}, "commands": {}, "artifacts": {}}
    fixtures = stage / "verification/fixtures"
    provided = [name for name in DRIVERS if (fixtures / name).is_file()]
    require(len(provided) in (0, len(DRIVERS)), f"{revision}: incomplete revision-local comparison drivers")
    if not provided:
        for name in OLD_FIXTURES:
            reference = subprocess.check_output(["git", "-C", repo, "show", f"{LEGACY}:verification/fixtures/{name}"])
            require(digest(fixtures / name) == sha256(reference).hexdigest(),
                    f"{revision}: no compatible comparison driver for {name}")
        for name in DRIVERS:
            (fixtures / name).write_bytes((SUPPORT / "verification/fixtures" / name).read_bytes())
    record["driver_origin"] = "revision" if provided else f"legacy adapter for {LEGACY}"

    for driver, old in (("quad", "benchmark.jai"), ("grid", "large_mesh.jai")):
        caller = fixtures / f"compare_{driver}.jai"
        if f'#load "{old}";' in caller.read_text(encoding="utf-8"):
            path = fixtures / old
            key = path.relative_to(stage).as_posix()
            record["sources"]["before"][key] = digest(path)
            clock_site = ("    sample.frame_ticks = finish - start;" if driver == "quad"
                          else "    return .{finish - start, submitted - submit, draws, foreground};")
            patch(path, [
                ("main :: () {", "legacy_main :: () {"),
                (clock_site, "    compare_clock = .{start, submit, submitted, finish};\n" + clock_site),
            ])
            record["sources"]["after"][key] = digest(path)
    identity_path = fixtures / "compare_identity.jai"
    identity_path.write_text(f'BENCH_IDENTITY :: "{identity}";\n', encoding="utf-8", newline="\n")
    for name in (*DRIVERS, *OLD_FIXTURES, identity_path.name):
        path = fixtures / name
        if path.is_file():
            record["drivers"][path.relative_to(stage).as_posix()] = digest(path)
    (stage / "build").mkdir(exist_ok=True)
    sdl = next((Path(entry) / "SDL3.dll" for entry in os.get_exec_path()
                if (Path(entry) / "SDL3.dll").is_file()), None)
    require(sdl is not None, "Missing SDL3.dll on PATH")
    runtime = stage / "build/SDL3.dll"
    shutil.copyfile(sdl, runtime)
    for backend in backends:
        shader_log = destination / f"shaders-{backend}.log"
        args = ["powershell.exe", "-NoProfile", "-File", "tools/build-shaders.ps1", "-Backend", backend]
        command(args, stage, shader_log)
        record["commands"][shader_log.name] = args
        output = stage / "build" / ("shaders" if backend == "vulkan" else "dxil")
        require(output.is_dir(), f"{backend}: shader output missing")
        artifacts = [runtime, *(file for file in output.iterdir() if file.is_file())]
        for driver in ("quad", "grid"):
            target = f"build/{driver}-{backend}.exe"
            args = ["jaic", f"verification/fixtures/compare_{driver}.jai", "-import_dir", "modules",
                    "-o", "-exe", target, "-", f"mrkn_backend={backend}"]
            log = destination / f"{driver}-{backend}.log"
            command(args, stage, log)
            record["commands"][log.name] = args
            artifacts.append(stage / target)
        record["artifacts"][backend] = {path.relative_to(stage).as_posix(): digest(path) for path in artifacts}
    record["build_logs"] = {name: digest(destination / name) for name in record["commands"]}
    dump(destination / "build.json", record)
    verify_build(root, side, revision, record, backends)
    return record


def verify_build(root, side, revision, record, backends):
    require(record["revision"] == revision and record["identity"].startswith(revision + "-"),
            f"{side}: stale build revision")
    destination = root / side
    stage = destination / "source"
    archive = destination / "source.zip"
    patched = {"modules/mrknlib/window.jai", "modules/mrknlib/vulkan/module.jai", "modules/mrknlib/d3d12/module.jai"}
    require(patched <= set(record["sources"]["before"]) and
            patched | {"verification/compare/probe.jai"} <= set(record["sources"]["after"]),
            f"{side}: missing instrumented source hashes")
    require(all(f"verification/fixtures/{name}" in record["drivers"] for name in (*DRIVERS, "compare_identity.jai")),
            f"{side}: missing driver hashes")
    require(record["driver_origin"] in ("revision", f"legacy adapter for {LEGACY}"), f"{side}: missing driver provenance")
    expected_logs = {f"{step}-{backend}.log" for backend in backends for step in ("shaders", "quad", "grid")}
    require(set(record["commands"]) == set(record["build_logs"]) == expected_logs,
            f"{side}: missing build commands or logs")
    for name, hash_value in record["build_logs"].items():
        require(digest(destination / name) == hash_value, f"{side}: stale build log {name}")
    require(digest(archive) == record["archive_sha256"], f"{side}: stale source archive")
    with ZipFile(archive) as source:
        require(source.comment == revision.encode("ascii"), f"{side}: source archive revision mismatch")
        for file, hash_value in record["sources"]["before"].items():
            require(sha256(source.read(file)).hexdigest() == hash_value, f"{side}: stale pre-instrumentation source {file}")
    for entries in (record["sources"]["after"], record["drivers"]):
        for file, hash_value in entries.items():
            require(digest(stage / file) == hash_value, f"{side}: stale build source {file}")
    require(set(record["artifacts"]) == set(backends), f"{side}: incomplete backend builds")
    for backend in backends:
        artifacts = record["artifacts"][backend]
        require(all(f"build/{driver}-{backend}.exe" in artifacts for driver in ("quad", "grid"))
                and "build/SDL3.dll" in artifacts and len(artifacts) > 3, f"{side}: missing backend build artifacts")
        for file, hash_value in artifacts.items():
            require(digest(stage / file) == hash_value, f"{side}: stale artifact {file}")


def environment():
    env = os.environ.copy()
    for key in list(env):
        if key.startswith(("VK_LOADER_", "VK_LAYER_", "VK_APIDUMP_", "VK_KHRONOS_")) or key in (
                "VK_INSTANCE_LAYERS", "MRKN_D3D12_DEBUG", "SDL_WINDOW_ACTIVATE_WHEN_RAISED"):
            env.pop(key)
    env["VK_LOADER_LAYERS_DISABLE"] = "~all~"
    return env


def build_side(launch):
    return "baseline" if launch.side == "calibration" else launch.side


def collect(root, plan, launch, records, build_record, env):
    path = root / launch.log
    path.parent.mkdir(parents=True, exist_ok=True)
    output = root / launch.images
    if launch.mode == "check":
        output.mkdir(parents=True, exist_ok=True)
    stage = root / build_side(launch) / "source"
    executable = f"build/{launch.driver}-{launch.backend}.exe"
    binary_hash = build_record["artifacts"][launch.backend][executable]
    require(digest(stage / executable) == binary_hash, f"{launch.log}: stale executable")
    nonce = uuid4().hex
    args = [stage / executable, launch.mode, str(plan["warmup"]), str(plan["samples"]), nonce,
            output, launch.selection, "reverse" if launch.reverse else "forward"]
    started = time.monotonic_ns()
    with path.open("wb") as log, subprocess.Popen(args, cwd=stage, env=env, stdout=log,
                                                  stderr=subprocess.STDOUT) as proc:
        try:
            code = proc.wait(timeout=300)
        except subprocess.TimeoutExpired:
            proc.kill()
            proc.wait()
            raise ValueError(f"{launch.log}: timed out waiting for renderer or requested presentation mode") from None
    receipt = {"log": launch.log, "pid": proc.pid, "nonce": nonce, "exit": code,
               "binary_sha256": binary_hash, "started_ns": started, "finished_ns": time.monotonic_ns(),
               "command": list(map(str, args))}
    with records.open("a", encoding="utf-8") as file:
        file.write(json.dumps(receipt) + "\n")
    if code:
        last = path.read_text(encoding="utf-8", errors="replace").splitlines()[-5:]
        raise ValueError(f"{launch.log}: process exited {code}. {' '.join(last)}")
    require(digest(stage / executable) == binary_hash, f"{launch.log}: stale executable after launch")
    return receipt


def checked_launch(root, plan, launch, receipt, record, oracle):
    try:
        require(receipt["exit"] == 0, f"process exited {receipt['exit']}")
        executable = f"build/{launch.driver}-{launch.backend}.exe"
        require(receipt["binary_sha256"] == record["artifacts"][launch.backend][executable],
                "stale executable receipt")
        return read_launch(root, plan, launch, receipt, record, oracle)
    except (OSError, ValueError) as error:
        raise ValueError(f"{launch.log}: {error}") from error


def replay(root):
    plan = load(root / "plan.json")
    validate_plan(plan)
    oracle = load(root / "rgb-hashes.json")
    require(digest(root / "rgb-hashes.json") == digest(SUPPORT / "verification/compare/rgb-hashes.json"), "wrong image oracle")
    builds = {}
    for side in ("baseline", "candidate"):
        builds[side] = load(root / side / "build.json")
        verify_build(root, side, plan[side], builds[side], plan["backends"])
    snapshots = validate_host(root, plan)
    block_end = dict(zip(("checks", *BLOCKS), list(snapshots.values())[1:]))
    calibration = load(root / "calibration.json")
    require(calibration["run_id"] == plan["run_id"] and
            snapshots["calibration"] < calibration["published_ns"] <= snapshots["comparison"],
            "calibration was not published before the candidate timings")
    slots = list(launches(plan))
    receipts = (root / "launches.jsonl").read_text(encoding="utf-8").splitlines()
    require(len(receipts) == len(slots), f"missing or extra launches: expected {len(slots)}, got {len(receipts)}")
    runs, seen = {}, set()
    end = 0
    for launch, payload in zip(slots, receipts):
        receipt = json.loads(payload)
        require(receipt["log"] == launch.log, f"{launch.log}: launches out of order")
        require(receipt["nonce"] not in seen and end <= receipt["started_ns"] < receipt["finished_ns"],
                f"{launch.log}: duplicate or overlapping launch")
        require(snapshots[launch.block] <= receipt["started_ns"] < receipt["finished_ns"] <= block_end[launch.block],
                f"{launch.log}: launch outside its host snapshot window")
        if launch.block == "calibration":
            require(receipt["finished_ns"] <= calibration["published_ns"], "calibration includes later measurements")
        seen.add(receipt["nonce"])
        end = receipt["finished_ns"]
        runs[launch] = checked_launch(root, plan, launch, receipt, builds[build_side(launch)], oracle)
    inputs = verify_matches(runs)
    require(calibration["limits"] == calibrate(runs), "calibration bands differ from the saved controls")
    same_revision = plan["baseline"] == plan["candidate"]
    result = grade(runs, calibration["limits"], allow_gain=not plan["smoke"] and not same_revision,
                   same_revision=same_revision)
    result.update(plan=plan, inputs=inputs, launches=len(runs), build_revisions={side: builds[side]["revision"] for side in builds})
    return result


def validate_plan(plan):
    require(plan["schema"] == 1 and len(plan["run_id"]) == 32 and plan["backends"] in ([*BACKENDS], ["vulkan"], ["d3d12"]),
            "unrecognized comparison plan")
    require(5 <= plan["pairs"] <= 20 and 1 <= plan["warmup"] <= 1000 and 1 <= plan["samples"] <= 2000,
            "out-of-range launch plan")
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
    dump(root / "host.json", {"run_id": plan["run_id"], "started": clock(), "initial": host(), "python": sys.version,
                             "jacket": subprocess.check_output(["jaic", "--version"]).decode().strip(),
                             "timing_environment": {"VK_LOADER_LAYERS_DISABLE": env["VK_LOADER_LAYERS_DISABLE"]}})
    builds = {side: build(root, repo, side, plan[side], plan["backends"]) for side in ("baseline", "candidate")}
    runs = {}
    phase = None
    for launch in launches(plan):
        if launch.block != phase:
            if runs:
                verify_matches(runs)
            if phase == "calibration":
                limits = calibrate(runs)
                dump(root / "calibration.json", {"run_id": plan["run_id"], "published_ns": time.monotonic_ns(),
                                                 "limits": limits})
            phase = launch.block
            print(f"Running {phase}", flush=True)
            host_snapshot(root, phase, plan)
        record = builds[build_side(launch)]
        receipt = collect(root, plan, launch, root / "launches.jsonl", record, env)
        runs[launch] = checked_launch(root, plan, launch, receipt, record, oracle)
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
                "schema": 1,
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
