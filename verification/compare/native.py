from dataclasses import dataclass
from itertools import pairwise
from posixpath import dirname, normpath
import re

from .evidence import require
from .instrument import MODULE, WINDOW_SOURCE, patch_source


NATIVE_PROBE = "verification/compare/native_probe.jai"
WRAPPERS = {backend: f"verification/compare/native_{backend}.jai" for backend in ("vulkan", "d3d12")}
MODULES = "modules/"
LOADED_SOURCE = re.compile(r'#(load|import)\b([^";]*)"([^"\n]+)"')
PROBE_LOAD = '#load "../../../verification/compare/probe.jai";'
NATIVE_EXPORT = b"""
#scope_export

Native_Work :: backend.Native_Work;
bench_native :: () -> #type *backend.Native_State {
    return *backend.native;
}
bench_device_local :: backend.native_device_local;
"""
NATIVE_NAME = re.compile(
    r"\b(?:PFN_)?vk[A-Z]\w*"
    r"|\b(?:ID3D12|IDXGI|IUnknown)\w*?_(?!UUID\b|VTable\b)\w+"
    r"|\bD3D12[A-Z][a-z]\w*|\bCreateDXGI\w*"
    r"|\.vtable\b(?:\.\w+)?"
    r"|\w+(?=\s*:\s*#type\b[^;]*#cpp_method)"
    r"|\w+(?=\s*::[^;{]*#foreign\b)")
REVIEWED_CALLS = {
    "vulkan": frozenset("""
        vkAcquireNextImageKHR vkAllocateCommandBuffers vkAllocateDescriptorSets vkBeginCommandBuffer vkBindImageMemory
        vkCmdBeginRenderPass vkCmdBindDescriptorSets vkCmdBindPipeline vkCmdClearAttachments
        vkCmdClearDepthStencilImage vkCmdEndRenderPass vkCmdPipelineBarrier
        vkCmdPushConstants vkCmdSetScissor vkCmdSetViewport vkCreateBuffer vkCreateCommandPool vkCreateDescriptorPool
        vkCreateDescriptorSetLayout vkCreateDevice vkCreateFence vkCreateFramebuffer vkCreateImage vkCreateImageView
        vkCreateInstance vkCreatePipelineLayout vkCreateRenderPass vkCreateSampler vkCreateSemaphore vkCreateShaderModule
        vkCreateSwapchainKHR vkDestroyBuffer vkDestroyCommandPool vkDestroyDescriptorPool vkDestroyDescriptorSetLayout
        vkDestroyDevice vkDestroyFence vkDestroyFramebuffer vkDestroyImage vkDestroyImageView vkDestroyInstance
        vkDestroyPipeline vkDestroyPipelineLayout vkDestroyRenderPass vkDestroySampler vkDestroySemaphore
        vkDestroyShaderModule vkDestroySwapchainKHR vkEndCommandBuffer vkEnumerateDeviceExtensionProperties
        vkEnumerateInstanceExtensionProperties vkEnumeratePhysicalDevices vkGetBufferMemoryRequirements vkGetDeviceQueue
        vkGetImageMemoryRequirements vkGetPhysicalDeviceFeatures vkGetPhysicalDeviceFeatures2
        vkGetPhysicalDeviceFormatProperties
        vkGetPhysicalDeviceImageFormatProperties vkGetPhysicalDeviceProperties
        vkGetPhysicalDeviceQueueFamilyProperties vkGetPhysicalDeviceSurfaceCapabilitiesKHR
        vkGetPhysicalDeviceSurfaceFormatsKHR vkGetPhysicalDeviceSurfacePresentModesKHR vkGetPhysicalDeviceSurfaceSupportKHR
        vkGetSwapchainImagesKHR vkQueuePresentKHR vkQueueSubmit vkResetCommandBuffer vkResetDescriptorPool
        vkResetFences vkUpdateDescriptorSets
        vkWaitForFences
    """.split()),
    "d3d12": frozenset("""
        CreateDXGIFactory2 D3D12CreateDevice D3D12GetDebugInterface D3D12SerializeRootSignature DCompositionCreateDevice
        ID3D12CommandAllocator_Reset ID3D12CommandQueue_ExecuteCommandLists ID3D12CommandQueue_Signal
        ID3D12DescriptorHeap_GetCPUDescriptorHandleForHeapStart ID3D12DescriptorHeap_GetGPUDescriptorHandleForHeapStart
        ID3D12Device_CheckFeatureSupport ID3D12Device_CreateCommandAllocator ID3D12Device_CreateCommandList
        ID3D12Device_CreateCommandQueue ID3D12Device_CreateDepthStencilView ID3D12Device_CreateDescriptorHeap
        ID3D12Device_CreateFence
        ID3D12Device_CreateRenderTargetView ID3D12Device_CreateRootSignature ID3D12Device_CreateSampler
        ID3D12Device_CreateShaderResourceView ID3D12Device_GetAdapterLuid ID3D12Device_GetCopyableFootprints
        ID3D12Device_GetDescriptorHandleIncrementSize ID3D12Device_GetDeviceRemovedReason
        ID3D12Fence_GetCompletedValue ID3D12Fence_SetEventOnCompletion
        ID3D12GraphicsCommandList_ClearDepthStencilView ID3D12GraphicsCommandList_ClearRenderTargetView
        ID3D12GraphicsCommandList_Close ID3D12GraphicsCommandList_IASetPrimitiveTopology
        ID3D12GraphicsCommandList_OMSetRenderTargets ID3D12GraphicsCommandList_RSSetScissorRects
        ID3D12GraphicsCommandList_RSSetViewports ID3D12GraphicsCommandList_Reset ID3D12GraphicsCommandList_ResourceBarrier
        ID3D12GraphicsCommandList_SetDescriptorHeaps ID3D12GraphicsCommandList_SetGraphicsRoot32BitConstant
        ID3D12GraphicsCommandList_SetGraphicsRoot32BitConstants
        ID3D12GraphicsCommandList_SetGraphicsRootConstantBufferView ID3D12GraphicsCommandList_SetGraphicsRootDescriptorTable
        ID3D12GraphicsCommandList_SetGraphicsRootSignature ID3D12GraphicsCommandList_SetPipelineState
        ID3D12Resource_GetDesc ID3D12Resource_GetGPUVirtualAddress IDXGIAdapter1_GetDesc1
        IDXGIFactory2_CreateSwapChainForComposition IDXGIFactory2_CreateSwapChainForHwnd
        IDXGIFactory4_EnumAdapterByLuid IDXGIFactory5_CheckFeatureSupport
        IDXGIFactory_MakeWindowAssociation IDXGISwapChain3_GetCurrentBackBufferIndex IDXGISwapChain_GetBuffer
        IDXGISwapChain_Present IDXGISwapChain_ResizeBuffers IUnknown_QueryInterface
        ClearStoredMessages EnableDebugLayer GetMessage GetNumStoredMessagesAllowedByRetrievalFilter
        Commit CreateTargetForHwnd CreateVisual SetContent SetRoot
    """.split()),
    "shader_translator": frozenset({"IUnknown_Release"}),
    "font_files": frozenset({"FT_Property_Set"}),
}


STOPPED_COMMANDS = {
    "    vkCmdCopyImage(commands, window_image, from.newLayout, copy.image, to.newLayout, 1, *region);\n":
        '    assert(false, "The native counters do not cover the copy of a shown frame.");\n',
    "    vkCmdResolveImage(commands, from.image, from.newLayout, window_image, to.newLayout, 1, *region);\n":
        '    assert(false, "The native counters do not cover smooth edges.");\n',
    "    ID3D12GraphicsCommandList_CopyResource(commands, shown_frame.image, buffer.image);\n":
        '    assert(false, "The native counters do not cover the copy of a shown frame.");\n',
    "    ID3D12GraphicsCommandList_ResolveSubresource(commands, buffer.image, 0, sampled_picture.image, 0, FORMAT);\n":
        '    assert(false, "The native counters do not cover smooth edges.");\n',
    "    return ID3D12Device2_CreatePipelineState(device, *stream, *iid, xx output);\n":
        '    assert(false, "The native counters do not cover smooth edges.");\n    return -1;\n',
}


def require_covered_sources(modules):
    for path, data in modules.items():
        for kind, options, name in LOADED_SOURCE.findall(data.decode()):
            named = kind == "import" and "," not in options
            source = normpath(f"{MODULES if named else dirname(path)}/{name}")
            require(source in modules or f"{source}/module.jai" in modules or (named and source.startswith(MODULES)),
                    f"{path}: loads {name}, which the native counters do not cover")


def count_native_calls(modules, support):
    changed = {}
    for path, data in modules.items():
        backend = path.removeprefix(MODULE).partition("/")[0]
        counted = set()
        if backend in WRAPPERS:
            counted.update(re.findall(r"^counted_(\w+) ::", support[WRAPPERS[backend]].decode(), re.MULTILINE))
        source = data.decode()
        for command, stop in STOPPED_COMMANDS.items():
            source = source.replace(command, stop)
        unknown = set(NATIVE_NAME.findall(source)) - counted - REVIEWED_CALLS.get(backend, frozenset())
        require(not unknown, f"{path}: unreviewed native calls: {', '.join(sorted(unknown))}. "
                             "Count or review them before measuring.")
        if counted:
            source = re.sub(rf"(?:\bWin\.)?\b({'|'.join(sorted(counted))})\b", r"counted_\1", source)
        if source.encode() != data:
            changed[path] = source.encode()
    for backend, wrapper in WRAPPERS.items():
        path = f"{MODULE}{backend}/module.jai"
        loads = "".join(f'\n#load "../../../{name}";' for name in (NATIVE_PROBE, wrapper))
        changed[path] = patch_source(path, changed.get(path, modules[path]), [(PROBE_LOAD, PROBE_LOAD + loads)])
    changed[WINDOW_SOURCE] = changed.get(WINDOW_SOURCE, modules[WINDOW_SOURCE]) + NATIVE_EXPORT
    return changed


WORK_FIELDS = (
    "allocations", "allocated_bytes", "frees", "live_bytes", "peak_bytes", "maps", "unmaps", "copies",
    "copied_buffer_bytes", "copied_image_bytes", "pipelines", "vertex_bindings", "index_bindings", "indexed_draws", "plain_draws",
)
STARTUP_FRAMES = 16
STAGES = ("primed", "created", *map(str, range(1, STARTUP_FRAMES + 1)))


@dataclass(frozen=True)
class MeshDraw:
    allocation: int
    kind: int
    device_local: bool
    indices: int
    instances: int


def native_work(rows, stages):
    require(tuple(row[0] for row in rows) == stages, "missing, extra or reordered native work stages")
    return [dict(zip(WORK_FIELDS, map(int, row[1:]), strict=True)) for row in rows]


def added_work(before, after):
    return {field: after[field] - before[field] for field in WORK_FIELDS}


def require_work(where, added, expected):
    for field, value in expected.items():
        require(added[field] == value, f"{where}: {added[field]} native {field}, expected {value}")


def require_consistent(where, added, after):
    require(all(value >= 0 for field, value in added.items() if field != "live_bytes"), f"{where}: a native counter went back")
    require(bool(added["copies"]) == bool(added["copied_buffer_bytes"] + added["copied_image_bytes"])
            and bool(added["allocations"]) == bool(added["allocated_bytes"])
            and bool(added["frees"]) == (added["live_bytes"] < added["allocated_bytes"])
            and added["live_bytes"] <= added["allocated_bytes"],
            f"{where}: native counts and bytes contradict each other")
    require(after["peak_bytes"] >= after["live_bytes"], f"{where}: live bytes exceed the peak")
    require(not added["indexed_draws"] or (added["vertex_bindings"] and added["index_bindings"]),
            f"{where}: indexed draws without bound vertices and indices")


def check_startup_work(rows, scene, backend):
    works = native_work(rows, STAGES)
    primed, created, *_ = works
    static_bytes = scene.meshes * scene.mesh_bytes
    frame_maps = int(scene.lit and backend == "d3d12")
    for stage, (before, after) in zip(STAGES[1:], pairwise(works)):
        where = "creation" if stage == "created" else f"frame {stage}"
        added = added_work(before, after)
        copied = after["copied_buffer_bytes"] - primed["copied_buffer_bytes"]
        moved = added["copies"] or added["copied_buffer_bytes"] or added["copied_image_bytes"]
        require(not moved or (stage in ("created", "1") and copied == static_bytes and not added["copied_image_bytes"]),
                f"{where}: {added['copies']} native copies with {added['copied_buffer_bytes']} buffer bytes")
        if stage == "created":
            expected = {"allocations": scene.meshes, "frees": 0, "pipelines": 0, "indexed_draws": 0, "plain_draws": 0}
            require(added["allocated_bytes"] == added["live_bytes"] >= static_bytes,
                    f"{where}: {added['live_bytes']} live bytes for {static_bytes} mesh bytes")
        else:
            expected = {"allocations": 0, "frees": 0, "live_bytes": 0, "maps": frame_maps, "unmaps": frame_maps,
                        "pipelines": 0, "indexed_draws": scene.meshes, "plain_draws": 0}
        require_work(where, added, expected)
        require_consistent(where, added, after)
    writes = {created[field] - primed[field] for field in ("maps", "unmaps")}
    require(works[2]["copies"] > primed["copies"] or writes == {scene.meshes},
            f"creation: {created['maps'] - primed['maps']} maps and {created['unmaps'] - primed['unmaps']} unmaps "
            f"for {scene.meshes} meshes without a copy")


def mesh_draws(rows, mesh_bytes, vertex_bytes, allocations):
    frames, memory = {}, {}
    for row in rows:
        frame, vertices, indices, offset, count, instances = map(int, row[:6])
        mapped, kind, device_local, size = row[6], int(row[7]), row[8], int(row[9])
        where = f"frame {frame}"
        require(0 <= vertices == indices < allocations,
                f"{where}: vertices from allocation {vertices} and indices from allocation {indices}, "
                f"expected one of the {allocations} allocations of the launch")
        require(size >= mesh_bytes and offset + 4 * count <= size, f"{where}: mesh data exceeds its allocation")
        require(offset >= vertex_bytes, f"{where}: index data starts inside the vertex data")
        require(mapped == "false", f"{where}: allocation {vertices} is mapped while drawn")
        require(device_local in ("true", "false"), f"{where}: unknown memory of allocation {vertices}")
        require(memory.setdefault(vertices, (kind, device_local, size)) == (kind, device_local, size),
                f"{where}: allocation {vertices} changed its memory kind or size")
        frames.setdefault(frame, []).append(MeshDraw(vertices, kind, device_local == "true", count, instances))
    return frames


def check_startup_draws(rows, scene, allocations):
    frames = mesh_draws(rows, scene.mesh_bytes, scene.mesh_bytes - 4 * scene.indices, allocations)
    require([*frames] == [*range(1, STARTUP_FRAMES + 1)], "missing or reordered native draw frames")
    for frame, meshes in frames.items():
        for mesh in meshes:
            require((mesh.indices, mesh.instances) == (scene.indices, 1),
                    f"frame {frame}: drew {mesh.indices} indices and {mesh.instances} instances")
        require(len(meshes) == scene.meshes, f"frame {frame}: {len(meshes)} draws, expected {scene.meshes}")
        different = len({mesh.allocation for mesh in meshes})
        require(different == scene.meshes,
                f"frame {frame}: {different} different mesh allocations, expected {scene.meshes}")
        require(set(meshes) == set(frames[1]), f"frame {frame}: mesh allocations changed after frame 1")
