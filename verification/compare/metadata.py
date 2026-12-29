from dataclasses import replace
from datetime import datetime
import json
from pathlib import PureWindowsPath
import re

from .evidence import BACKENDS, SCHEMAS, plan_profile, require


SHADER_SETS = {
    "defaults": (
        "rectangle.vert", "rectangle.frag", "sprite.vert", "sprite.frag",
        "triangle.vert", "triangle.frag", "mesh.vert", "instances.vert", "mesh.frag",
    ),
    "effects": ("rectangle.effect.frag", "sprite.effect.frag"),
    "filtering": ("mesh.filtered.frag",),
    "vertex-colors": ("colored_mesh.vert", "colored_instances.vert", "colored_mesh.frag", "colored_mesh.filtered.frag"),
}
SHADER_MANIFESTS = {backend: tuple(SHADER_SETS) for backend in BACKENDS}
LIT_MESH_SETS = {"lighting": ("lit_mesh.vert", "lit_mesh.frag"), "filtering": ("mesh.filtered.frag", "lit_mesh.filtered.frag")}


def executable(driver, backend):
    return f"build/{driver}-{backend}.exe"


def profile_driver(profile):
    return "focused" if profile == "placement" else profile


def build_drivers(schema, profile="common", queue=False):
    if profile != "common":
        return (profile_driver(profile),)
    drivers = ("quad", "grid", "distinct") if SCHEMAS[schema].distinct_meshes else ("quad", "grid")
    return (*drivers, "queue") if queue else drivers


def build_commands(backends, schema=1, profile="common", queue=()):
    commands = {}
    for backend in backends:
        commands[f"shaders-{backend}.log"] = [
            "powershell.exe", "-NoProfile", "-File", "tools/build-shaders.ps1", "-Backend", backend,
        ]
        for driver in build_drivers(schema, profile, queue):
            commands[f"{driver}-{backend}.log"] = [
                "jaic", f"verification/fixtures/compare_{driver}.jai", "-import_dir", "modules",
                "-o", "-exe", executable(driver, backend), "-", f"mrkn_backend={backend}",
            ]
            if driver == "distinct":
                commands[f"{driver}-{backend}.log"].append("compare_distinct")
            if driver == "queue" and f"{backend}/sun-1000" in queue:
                commands[f"{driver}-{backend}.log"].append("compare_sun")
    return commands


def shader_artifacts(backend, manifests):
    directory, extension = ("build/shaders", "spv") if backend == "vulkan" else ("build/dxil", "dxil")
    sets = SHADER_SETS | LIT_MESH_SETS if "lighting" in manifests else SHADER_SETS
    return [
        *(f"{directory}/{module}.{extension}" for name in dict.fromkeys(("defaults", *manifests)) for module in sets[name]),
        *(f"{directory}/{name}.sha256" for name in manifests),
    ]


def runtime_libraries(backend, queue):
    yield "SDL3.dll"
    if f"{backend}/sun-1000" in queue:
        yield "shaderc_shared.dll"
        if backend == "d3d12":
            yield "spirv-cross-c-shared.dll"


def build_artifacts(backend, schema=1, shader_manifests=SHADER_MANIFESTS, profile="common", queue=()):
    return [*(f"build/{name}" for name in runtime_libraries(backend, queue)),
            *(executable(driver, backend) for driver in build_drivers(schema, profile, queue)),
            *shader_artifacts(backend, shader_manifests[backend])]


def validate_build_metadata(side, record, backends, schema=1, shader_manifests=SHADER_MANIFESTS, profile="common", queue=()):
    commands = build_commands(backends, schema, profile, queue)
    actual = record.get("commands")
    require(isinstance(actual, dict) and actual.keys() == commands.keys(),
            f"{side}: missing or extra build commands")
    for name, argv in commands.items():
        require(actual[name] == argv, f"{side}: wrong build command or flags for {name}")
    logs = record.get("build_logs")
    require(isinstance(logs, dict) and logs.keys() == commands.keys(), f"{side}: missing or extra build logs")
    artifacts = record.get("artifacts")
    require(isinstance(artifacts, dict) and artifacts.keys() == set(backends), f"{side}: incomplete backend builds")
    for backend in backends:
        inventory = artifacts[backend]
        require(isinstance(inventory, dict), f"{side} {backend}: missing build artifact inventory")
        expected = set(build_artifacts(backend, schema, shader_manifests, profile, queue))
        missing, extra = expected - inventory.keys(), inventory.keys() - expected
        require(not missing, f"{side} {backend}: missing build artifacts: {', '.join(sorted(missing))}")
        require(not extra, f"{side} {backend}: unexpected build artifacts: {', '.join(sorted(extra))}")


def validate_matching_runtime(builds, backends):
    for backend in backends:
        baseline = builds["baseline"]["artifacts"][backend]
        candidate = builds["candidate"]["artifacts"][backend]
        for name in baseline:
            if name.endswith(".dll"):
                library = "SDL" if name == "build/SDL3.dll" else name
                require(baseline[name] == candidate[name], f"{backend}: {library} runtime changed between builds")


def has_text(value):
    return isinstance(value, str) and bool(value.strip())


def positive_int(value):
    return type(value) is int and value > 0


def same_json(saved, expected):
    return json.dumps(saved, sort_keys=True) == json.dumps(expected, sort_keys=True)


def has_offset_timestamp(value):
    if not has_text(value):
        return False
    try:
        return datetime.fromisoformat(value).utcoffset() is not None
    except ValueError:
        return False


def validate_host_settings(snapshot, phase):
    require(isinstance(snapshot, dict), f"{phase}: missing host settings")
    os = snapshot.get("os")
    require(isinstance(os, dict) and all(has_text(os.get(key)) for key in ("Version", "OSArchitecture")),
            f"{phase}: missing Windows version or architecture")
    processors = snapshot.get("cpu")
    require(isinstance(processors, list) and processors, f"{phase}: missing CPU records")
    for index, cpu in enumerate(processors, 1):
        require(isinstance(cpu, dict) and has_text(cpu.get("Name"))
                and positive_int(cpu.get("NumberOfCores")) and positive_int(cpu.get("NumberOfLogicalProcessors")),
                f"{phase}: CPU {index} is missing its identity or core counts")
        load = cpu.get("LoadPercentage")
        require(type(load) is int and 0 <= load <= 100, f"{phase}: CPU {index} has missing or invalid load percentage")
    controllers = snapshot.get("gpu")
    require(isinstance(controllers, list) and controllers, f"{phase}: missing GPU records")
    active_display = False
    for index, gpu in enumerate(controllers, 1):
        require(isinstance(gpu, dict) and has_text(gpu.get("Name")) and has_text(gpu.get("DriverVersion")),
                f"{phase}: GPU {index} is missing its name or driver version")
        display = [gpu.get(key) for key in ("CurrentHorizontalResolution", "CurrentVerticalResolution", "CurrentRefreshRate")]
        active = all(positive_int(value) for value in display)
        require(active or all(value is None or (type(value) is int and value == 0) for value in display),
                f"{phase}: GPU {index} has incomplete or invalid display settings")
        active_display |= active
    require(active_display, f"{phase}: missing an active display resolution and refresh rate")
    power = snapshot.get("power")
    require(has_text(power) and re.search(r"\b[0-9a-f]{8}(?:-[0-9a-f]{4}){3}-[0-9a-f]{12}\b", power, re.IGNORECASE),
            f"{phase}: missing active power scheme GUID")
    return {
        **snapshot,
        "cpu": [{key: value for key, value in cpu.items() if key != "LoadPercentage"} for cpu in processors],
    }


def build_side(launch):
    return "baseline" if launch.side == "calibration" else launch.side


def launch_binary(plan, launch):
    profile = plan_profile(plan)
    return executable(launch.driver if profile == "common" else profile_driver(profile), launch.backend)


def driven(plan, launch):
    if launch.mode != "bus":
        return plan, launch
    return {**plan, "samples": plan["bus"]["samples"]}, replace(launch, mode="throughput")


def launch_command(root, plan, launch, nonce):
    plan, launch = driven(plan, launch)
    binary = root / build_side(launch) / "source" / launch_binary(plan, launch)
    return [str(binary), launch.mode, str(plan["warmup"]), str(plan["samples"]), nonce,
            str(root / launch.images), launch.selection, "reverse" if launch.reverse else "forward"]


def validate_launch_command(plan, launch, receipt, original_root=None):
    nonce = receipt.get("nonce")
    require(isinstance(nonce, str) and re.fullmatch(r"[0-9a-f]{32}", nonce), "missing or invalid launch nonce")
    argv = receipt.get("command")
    require(isinstance(argv, list) and len(argv) == 8 and all(has_text(arg) and "\x00" not in arg for arg in argv),
            "missing or malformed launch command")
    binary, output = PureWindowsPath(argv[0]), PureWindowsPath(argv[5])
    require(binary.is_absolute() and len(binary.parts) >= 5 and output.is_absolute()
            and ".." not in binary.parts and ".." not in output.parts, "invalid launch command paths")
    recorded_root = binary.parents[3]
    require(original_root is None or recorded_root == PureWindowsPath(original_root),
            "launch command uses a different original run directory")
    expected = launch_command(recorded_root, plan, launch, nonce)
    require(binary == PureWindowsPath(expected[0]), "wrong launch executable path for its side, backend or fixture")
    require(output == PureWindowsPath(expected[5]), "wrong launch output path")
    require(argv[1:5] == expected[1:5] and argv[6:] == expected[6:],
            "wrong launch command mode, counts, nonce, workload or direction")
    return recorded_root
