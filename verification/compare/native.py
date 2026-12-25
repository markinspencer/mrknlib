import re

from .evidence import require
from .instrument import MODULE, WINDOW_SOURCE, patch_source


NATIVE_PROBE = "verification/compare/native_probe.jai"
WRAPPERS = {backend: f"verification/compare/native_{backend}.jai" for backend in ("vulkan", "d3d12")}
PROBE_LOAD = '#load "../../../verification/compare/probe.jai";'
NATIVE_EXPORT = b"""
#scope_export

Native_Work :: backend.Native_Work;
bench_native :: () -> #type *backend.Native_State {
    return *backend.native;
}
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
        vkCmdBeginRenderPass vkCmdBindDescriptorSets vkCmdBindPipeline vkCmdEndRenderPass vkCmdPipelineBarrier
        vkCmdPushConstants vkCmdSetScissor vkCmdSetViewport vkCreateBuffer vkCreateCommandPool vkCreateDescriptorPool
        vkCreateDescriptorSetLayout vkCreateDevice vkCreateFence vkCreateFramebuffer vkCreateImage vkCreateImageView
        vkCreateInstance vkCreatePipelineLayout vkCreateRenderPass vkCreateSampler vkCreateSemaphore vkCreateShaderModule
        vkCreateSwapchainKHR vkDestroyBuffer vkDestroyCommandPool vkDestroyDescriptorPool vkDestroyDescriptorSetLayout
        vkDestroyDevice vkDestroyFence vkDestroyFramebuffer vkDestroyImage vkDestroyImageView vkDestroyInstance
        vkDestroyPipeline vkDestroyPipelineLayout vkDestroyRenderPass vkDestroySampler vkDestroySemaphore
        vkDestroyShaderModule vkDestroySwapchainKHR vkEndCommandBuffer vkEnumerateDeviceExtensionProperties
        vkEnumerateInstanceExtensionProperties vkEnumeratePhysicalDevices vkGetBufferMemoryRequirements vkGetDeviceQueue
        vkGetImageMemoryRequirements vkGetPhysicalDeviceFeatures2 vkGetPhysicalDeviceFormatProperties
        vkGetPhysicalDeviceImageFormatProperties vkGetPhysicalDeviceMemoryProperties vkGetPhysicalDeviceProperties
        vkGetPhysicalDeviceQueueFamilyProperties vkGetPhysicalDeviceSurfaceCapabilitiesKHR
        vkGetPhysicalDeviceSurfaceFormatsKHR vkGetPhysicalDeviceSurfacePresentModesKHR vkGetPhysicalDeviceSurfaceSupportKHR
        vkGetSwapchainImagesKHR vkQueuePresentKHR vkQueueSubmit vkResetCommandBuffer vkResetFences vkUpdateDescriptorSets
        vkWaitForFences
    """.split()),
    "d3d12": frozenset("""
        CreateDXGIFactory2 D3D12CreateDevice D3D12GetDebugInterface D3D12SerializeRootSignature
        ID3D12CommandAllocator_Reset ID3D12CommandQueue_ExecuteCommandLists ID3D12CommandQueue_Signal
        ID3D12DescriptorHeap_GetCPUDescriptorHandleForHeapStart ID3D12DescriptorHeap_GetGPUDescriptorHandleForHeapStart
        ID3D12Device_CreateCommandAllocator ID3D12Device_CreateCommandList ID3D12Device_CreateCommandQueue
        ID3D12Device_CreateDepthStencilView ID3D12Device_CreateDescriptorHeap ID3D12Device_CreateFence
        ID3D12Device_CreateRenderTargetView ID3D12Device_CreateRootSignature ID3D12Device_CreateShaderResourceView
        ID3D12Device_GetAdapterLuid ID3D12Device_GetCopyableFootprints ID3D12Device_GetDescriptorHandleIncrementSize
        ID3D12Device_GetDeviceRemovedReason ID3D12Fence_GetCompletedValue ID3D12Fence_SetEventOnCompletion
        ID3D12GraphicsCommandList_ClearDepthStencilView ID3D12GraphicsCommandList_ClearRenderTargetView
        ID3D12GraphicsCommandList_Close ID3D12GraphicsCommandList_IASetPrimitiveTopology
        ID3D12GraphicsCommandList_OMSetRenderTargets ID3D12GraphicsCommandList_RSSetScissorRects
        ID3D12GraphicsCommandList_RSSetViewports ID3D12GraphicsCommandList_Reset ID3D12GraphicsCommandList_ResourceBarrier
        ID3D12GraphicsCommandList_SetDescriptorHeaps ID3D12GraphicsCommandList_SetGraphicsRoot32BitConstant
        ID3D12GraphicsCommandList_SetGraphicsRoot32BitConstants ID3D12GraphicsCommandList_SetGraphicsRootDescriptorTable
        ID3D12GraphicsCommandList_SetGraphicsRootSignature ID3D12GraphicsCommandList_SetPipelineState
        ID3D12Resource_GetDesc ID3D12Resource_GetGPUVirtualAddress IDXGIAdapter1_GetDesc1
        IDXGIFactory2_CreateSwapChainForHwnd IDXGIFactory4_EnumAdapterByLuid IDXGIFactory5_CheckFeatureSupport
        IDXGIFactory_MakeWindowAssociation IDXGISwapChain3_GetCurrentBackBufferIndex IDXGISwapChain_GetBuffer
        IDXGISwapChain_Present IDXGISwapChain_ResizeBuffers IUnknown_QueryInterface
        ClearStoredMessages EnableDebugLayer GetMessage GetNumStoredMessagesAllowedByRetrievalFilter
    """.split()),
}


def count_native_calls(modules, support):
    changed = {}
    for path, data in modules.items():
        backend = path.removeprefix(MODULE).partition("/")[0]
        counted = set()
        if backend in WRAPPERS:
            counted.update(re.findall(r"^counted_(\w+) ::", support[WRAPPERS[backend]].decode(), re.MULTILINE))
        source = data.decode()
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
