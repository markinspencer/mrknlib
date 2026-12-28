from contextlib import contextmanager
from dataclasses import dataclass, replace

from .bus import Bus, bus_log, read_bus, record_bus
from .evidence import BACKENDS, check_launches, launches, require
from .focused import FocusedLaunch, check_sampling, paired_report, read_focused_launch, sampling_fields
from .instrument import MODULE, patch_sources, renderer_sources
from .metadata import build_side
from .native import added_work


PLACEMENTS = {"baseline": "host", "candidate": "device"}
GRIDS = ("grid-unlit", "grid-tiled")
MODES = ("serialized", "throughput")
BUS = {"samples": 1500}
OUTCOMES = {"improvement": "faster", "no-slowdown": "not slower", "within-band": "no difference", "regression": "slower"}
HEAPS = {"host": 2, "device": 1}
PLACE_SOURCES = {backend: f"verification/compare/place_{backend}.jai" for backend in ("vulkan", "d3d12")}
PLACE_VULKAN_MESH = """    error = place_mesh(*mesh.storage);
    if error {
        if renderer.retiring return 0, shutdown_after_error(error);
        destroy_resource(mesh);
        return 0, error;
    }
"""
OWNER_PATCHES = {
    "vulkan": (
        ("    error = create_host_buffer(*mesh.storage, vertex_bytes + index_bytes, .VERTEX_BUFFER_BIT | .INDEX_BUFFER_BIT);",
         "    error = create_host_buffer(*mesh.storage, vertex_bytes + index_bytes, "
         ".VERTEX_BUFFER_BIT | .INDEX_BUFFER_BIT | .TRANSFER_SRC_BIT);"),
        ("    mesh.storage.mapped = null;\n", "    mesh.storage.mapped = null;\n" + PLACE_VULKAN_MESH),
    ),
    "d3d12": (
        ("            ID3D12Resource_Unmap(storage, 0, null);\n", """            ID3D12Resource_Unmap(storage, 0, null);
            storage, error = place_mesh(storage, xx (vertex_bytes + index_bytes));
"""),
    ),
}
WRITTEN_INDICES = "    memcpy(cast(*u8) mesh.mapped + mesh.offsets[INDICES], arrays[INDICES].data, arrays[INDICES].count);\n"
WRITTEN_LIT_INDICES = "    memcpy(cast(*u8) mesh.mapped + offset, indices.data, indices.count * size_of(u32));\n"
NUMBERED_MESH = '    return number_mesh(mesh), "";\n'
FINISHED_MESH = "finish_mesh(mesh, mapped, arrays[renderer_types.MeshBuffer.INDICES])"
FINISHED_LIT_MESH = "finish_mesh(mesh, mapped, .{indices.count * size_of(u32), xx indices.data})"


def place_written(indices):
    return indices + NUMBERED_MESH, indices + PLACE_VULKAN_MESH + NUMBERED_MESH


def return_placed(finished):
    return f'    return {finished}, "";', f"    id:, error = {finished};\n    return id, error;"


UNMAPPED_MESH = "    ID3D12Resource_Unmap(mesh.storage, 0, null);\n"
FINISH_PATCHES = (
    ("finish_mesh :: (mesh: *Mesh_Buffer, mapped: *void, indices: [] u8) -> id: u64 {",
     "finish_mesh :: (mesh: *Mesh_Buffer, mapped: *void, indices: [] u8) -> id: u64, error: string {"),
    return_placed(FINISHED_MESH),
)
SHADED_PATCHES = {
    "vulkan": (
        ("    return create_host_buffer(*mesh.storage, bytes, .VERTEX_BUFFER_BIT | .INDEX_BUFFER_BIT);",
         "    return create_host_buffer(*mesh.storage, bytes, .VERTEX_BUFFER_BIT | .INDEX_BUFFER_BIT | .TRANSFER_SRC_BIT);"),
        place_written(WRITTEN_INDICES),
    ),
    "d3d12": (
        *FINISH_PATCHES,
        (UNMAPPED_MESH + "    return number_mesh(mesh);\n", UNMAPPED_MESH + """    host_address := ID3D12Resource_GetGPUVirtualAddress(mesh.storage);
    placed, error := place_mesh(mesh.storage, mesh.indices.BufferLocation - host_address + mesh.indices.SizeInBytes);
    mesh.storage = placed;
    if error {
        destroy_mesh(mesh);
        return 0, ifx renderer.retiring then shutdown_after_error(error) else error;
    }
    address := ID3D12Resource_GetGPUVirtualAddress(placed);
    for *view: mesh.arrays if view.SizeInBytes view.BufferLocation = address + (view.BufferLocation - host_address);
    mesh.indices.BufferLocation = address + (mesh.indices.BufferLocation - host_address);
    return number_mesh(mesh), "";
"""),
    ),
}
RAYLIB_PATCHES = {
    "vulkan": (*SHADED_PATCHES["vulkan"], place_written(WRITTEN_LIT_INDICES)),
    "d3d12": (
        *FINISH_PATCHES,
        ("    ID3D12Resource_Unmap(mesh.storage, 0, null);\n", """    ID3D12Resource_Unmap(mesh.storage, 0, null);
    placed, error := place_mesh(mesh.storage, xx (mesh.vertices.SizeInBytes + mesh.indices.SizeInBytes));
    mesh.storage = placed;
    if error {
        destroy_mesh(mesh);
        return 0, ifx renderer.retiring then shutdown_after_error(error) else error;
    }
    address := ID3D12Resource_GetGPUVirtualAddress(placed);
    mesh.vertices.BufferLocation = address;
    mesh.indices.BufferLocation = address + mesh.vertices.SizeInBytes;
"""),
        ("    return mesh.id;\n", '    return mesh.id, "";\n'),
        return_placed(FINISHED_LIT_MESH),
    ),
}


def place_meshes(modules, support, patched):
    placed = {}
    for backend, patches in patched.items():
        path = f"{MODULE}{backend}/module.jai"
        placed |= patch_sources(renderer_sources(modules.__getitem__, path), patches)
        placed[path] += b"\n" + support[PLACE_SOURCES[backend]]
    return placed


def check_plan(sides):
    require(sides == PLACEMENTS, f"placement needs a host baseline and a device candidate, got {sides}")


def check_placement(draws, placement, backend, copied_bytes):
    require(draws, "no traced draws to prove where the mesh is")
    for frame, meshes in draws.items():
        for mesh in meshes:
            require(mesh.device_local == (placement == "device"),
                    f"frame {frame}: the {placement} side draws from {'device' if mesh.device_local else 'host'} memory")
            require(backend != "d3d12" or mesh.kind == HEAPS[placement],
                    f"frame {frame}: heap type {mesh.kind} contradicts {placement} memory")
    require(bool(copied_bytes) == (placement == "device"), f"the {placement} side copied {copied_bytes} mesh bytes")


def placement_fields(args):
    return {**sampling_fields(args, GRIDS), "placement": PLACEMENTS, "bus": BUS}


def validate_placement_plan(plan):
    require(plan["baseline"] == plan["candidate"], "the placement experiment compares one revision with itself")
    require(plan["smoke"] or plan["backends"] == [*BACKENDS], "a full placement run needs both backends")
    check_plan(plan.get("placement"))
    require(plan.get("workloads") == [*GRIDS] and plan.get("bus") == BUS,
            f"the placement experiment draws {' and '.join(GRIDS)} and samples the bus over {BUS['samples']} frames")
    require(plan.keys().isdisjoint(("run", "confirms", "control")), "the placement experiment has no confirmation and no control")
    check_sampling(plan)


def placement_launches(plan):
    checks = [*check_launches(plan["backends"], plan["workloads"])]
    yield from checks
    yield from (replace(launch, mode="bus") for launch in checks)
    yield from (launch for launch in launches(plan) if launch.mode in MODES)


@contextmanager
def watch_placement(root, plan, launch):
    receipt = {"placement": plan["placement"][build_side(launch)]}
    if launch.mode != "bus":
        yield receipt
        return
    with record_bus(root / bus_log(launch), receipt):
        yield receipt


@dataclass
class PlacementLaunch(FocusedLaunch):
    bus: Bus | None


def read_placement_launch(root, plan, launch, receipt, build, oracle):
    placement = plan["placement"][build_side(launch)]
    require(receipt.get("placement") == placement, f"the receipt names {receipt.get('placement')} memory, expected {placement}")
    run = read_focused_launch(root, plan, launch, receipt, build, oracle)
    _, textured, _, warm, _ = run.works
    check_placement(run.draws, placement, launch.backend, added_work(textured, warm)["copied_buffer_bytes"])
    return PlacementLaunch(**vars(run), bus=read_bus(root, launch, receipt, run) if launch.mode == "bus" else None)


def conclusion(outcome, host_bus, device_bus, verdict, blocking):
    if outcome == "smoke":
        return "No conclusion. A smoke run only shows that the experiment works."
    if verdict != "pass":
        cause = "Look for the wrong memory, eviction or a power state." if outcome == "slower" else "Find the cause."
        return f"No conclusion. The verdict is {verdict}, findings that block: {blocking}. {cause} Then repeat the whole experiment."
    if outcome == "no difference":
        return {"high": "Mesh data moves but does not limit the frame. This API cannot show the gain.",
                "near idle": "Mesh data is not read again each frame. This API cannot show the gain.",
                None: "The bus was not measured. This API cannot show the gain."}[host_bus]
    if outcome == "not slower":
        return "No conclusion. The device side is faster in every pair, but the gain is too uneven to count."
    require(outcome == "faster", f"unknown placement outcome {outcome!r}")
    if host_bus is None or device_bus is None:
        return "Placement matters. Transfer is the likely cause but was not measured."
    if (host_bus, device_bus) == ("high", "near idle"):
        return "Mesh transfer limits the frame on this API."
    return "Contradiction. Check the memory kind and the bus counter before any claim."


def placement_report(plan, runs, calibration):
    report = paired_report(plan, runs, calibration, same_revision=False)
    buses = {(launch.backend, launch.selection, plan["placement"][launch.side]): run.bus
             for launch, run in runs.items() if launch.mode == "bus"}
    results = {(row["backend"], row["case"]): row["result"] for row in report["decisions"]
               if (row["mode"], row["metric"]) == ("serialized", "completed_frame.median")}
    report["bus"] = [{"backend": backend, "case": case, "placement": placement, "level": bus.level or "unavailable",
                      "reason": bus.reason, "samples": bus.samples, "measured_samples": bus.measured}
                     for (backend, case, placement), bus in buses.items()]
    report["placement"] = []
    for (backend, case), result in results.items():
        outcome = "smoke" if plan["smoke"] else OUTCOMES.get(result, "undecided")
        row = {"backend": backend, "case": case, "device_against_host": outcome, "result": result}
        if case == GRIDS[0]:
            levels = [buses[backend, case, placement].level for placement in ("host", "device")]
            row["conclusion"] = conclusion(outcome, *levels, report["verdict"], len(report["blocking"]))
        report["placement"].append(row)
    return report


def placement_section(report):
    levels = {(row["backend"], row["case"], row["placement"]):
              f"unavailable, {row['reason']}" if row["reason"] else f"{row['level']}, {row['measured_samples']} samples"
              for row in report["bus"]}
    lines = ["", "## Placement of the mesh", "",
             "The baseline draws from host memory and the candidate from device memory. The outcome is the serialized "
             "`completed_frame.median`. The bus counter only separates high from near idle. It gives no rate.", "",
             "| Backend | Workload | Device against host | Bus with host memory | Bus with device memory |",
             "| --- | --- | --- | --- | --- |"]
    for row in report["placement"]:
        cells = [row["backend"], row["case"], row["device_against_host"],
                 *(levels[row["backend"], row["case"], placement] for placement in ("host", "device"))]
        lines.append("| " + " | ".join(cells) + " |")
    lines += ["", *[f"- {row['backend']}. {row['conclusion']}" for row in report["placement"] if "conclusion" in row]]
    return "\n".join([*lines, ""])
