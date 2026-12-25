from statistics import median

from .evidence import require
from .instrument import MODULE, patch_source


PLACEMENTS = {"baseline": "host", "candidate": "device"}
PLACE_SOURCES = {backend: f"verification/compare/place_{backend}.jai" for backend in ("vulkan", "d3d12")}
PATCHES = {
    "vulkan": (
        ("    error = create_host_buffer(*mesh.storage, vertex_bytes + index_bytes, .VERTEX_BUFFER_BIT | .INDEX_BUFFER_BIT);",
         "    error = create_host_buffer(*mesh.storage, vertex_bytes + index_bytes, "
         ".VERTEX_BUFFER_BIT | .INDEX_BUFFER_BIT | .TRANSFER_SRC_BIT);"),
        ("    mesh.storage.mapped = null;\n", """    mesh.storage.mapped = null;
    error = place_mesh(*mesh.storage);
    if error {
        if renderer.retiring return 0, shutdown_after_error(error);
        destroy_resource(mesh);
        return 0, error;
    }
"""),
    ),
    "d3d12": (
        ("            ID3D12Resource_Unmap(storage, 0, null);\n", """            ID3D12Resource_Unmap(storage, 0, null);
            storage, error = place_mesh(storage, xx (vertex_bytes + index_bytes));
"""),
    ),
}
BUSY_GIGABYTES_PER_SECOND = 1


def place_meshes(modules, support):
    placed = {}
    for backend, patches in PATCHES.items():
        path = f"{MODULE}{backend}/module.jai"
        placed[path] = patch_source(path, modules[path], patches) + b"\n" + support[PLACE_SOURCES[backend]]
    return placed


def check_plan(sides):
    require(sides == PLACEMENTS, f"placement needs a host baseline and a device candidate, got {sides}")


def check_placement(draws, placement):
    require(draws, "no traced draws to prove where the mesh is")
    for frame, meshes in draws.items():
        for mesh in meshes:
            require(mesh.device_local == (placement == "device"),
                    f"frame {frame}: the {placement} side draws from {'device' if mesh.device_local else 'host'} memory")


def bus_level(gigabytes_per_second):
    if not gigabytes_per_second:
        return None
    return "high" if median(gigabytes_per_second) >= BUSY_GIGABYTES_PER_SECOND else "idle"


def conclusion(result, host_bus, device_bus):
    if result == "slower":
        return "No conclusion. Look for the wrong memory, eviction or a power state."
    if result == "no difference":
        return {"high": "Mesh data moves but does not limit the frame. This API cannot show the gain.",
                "idle": "Mesh data is not read again each frame. This API cannot show the gain.",
                None: "The bus was not measured. This API cannot show the gain."}[host_bus]
    require(result == "faster", f"unknown placement result {result!r}")
    if host_bus is None or device_bus is None:
        return "Placement matters. Transfer is the likely cause but was not measured."
    if (host_bus, device_bus) == ("high", "idle"):
        return "Mesh transfer limits the frame on this API."
    return "Contradiction. Check the memory kind and the bus counter before any claim."
