from hashlib import file_digest, sha256


MODULE = "modules/mrknlib/"
WINDOW_SOURCE = MODULE + "window.jai"
FRAME_SOURCE = MODULE + "frame.jai"
VIEW_SOURCE = MODULE + "draw_3d.jai"
FRAME_BEGIN = "begin_frame :: (background: Color, rectangle_batch_limit: s32 = 0) -> bool, string {"
FRAME_END = "end_frame :: () -> bool, string {"
FRAME_OWNER_SIGNATURES = {
    FRAME_BEGIN: "begin_frame :: (background: Color, rectangle_batch_limit: s32 = 0) -> Frame_Owner, string {",
    FRAME_END: "end_frame :: (owner: Frame_Owner) -> bool, string {",
}


def digest(path):
    with path.open("rb") as file:
        return file_digest(file, "sha256").hexdigest()


WINDOW = """
Bench_Frame :: backend.Bench_Frame;
bench_state :: () -> #type *backend.Bench_State {
    return *backend.bench;
}
bench_drain :: backend.bench_drain;
bench_display :: () -> u32, int, int {
    display := SDL_GetDisplayForWindow(window.handle);
    mode := SDL_GetCurrentDisplayMode(display);
    if !mode return 0, 0, 0;
    return xx display, xx mode.refresh_rate_numerator, xx mode.refresh_rate_denominator;
}
"""


API_CLOCKS = (
    (FRAME_SOURCE, FRAME_BEGIN,
     """    backend.bench.frame.api.open_enter = backend.bench_ticks();
    defer backend.bench.frame.api.open_exit = backend.bench_ticks();"""),
    (VIEW_SOURCE, "begin_3d :: (camera: Camera3) -> bool, string {",
     "    backend.bench.frame.api.view_enter = backend.bench_ticks();"),
    (VIEW_SOURCE, "end_3d :: () -> bool, string {",
     "    defer backend.bench.frame.api.view_exit = backend.bench_ticks();"),
    (FRAME_SOURCE, FRAME_END, """    backend.bench.frame.api.present_enter = backend.bench_ticks();
    defer backend.bench.frame.api.present_exit = backend.bench_ticks();"""),
)

PERSPECTIVE = "    view, error := perspective(camera, cast(float64) width / height);"
CAMERA_SNAPSHOT = """    backend.bench.frame.camera = .[
        camera.position.x, camera.position.y, camera.position.z,
        camera.target.x, camera.target.y, camera.target.z,
        camera.up.x, camera.up.y, camera.up.z, camera.fov_y, camera.near, camera.far
    ];
"""

VULKAN = [
    ("    vkGetPhysicalDeviceProperties(candidate, *properties);", """    vkGetPhysicalDeviceProperties(candidate, *properties);
    if properties.deviceType == .CPU return .{}, "Missing a usable Vulkan hardware GPU.";"""),
    ("    reason := recycle_commands();\n    if reason return reason;\n    if target.swapchain", """    bench_start := bench_ticks();
    reason := recycle_commands();
    bench.frame.slot = bench_ticks() - bench_start;
    if reason return reason;
    if target.swapchain"""),
    ("    return vkWaitForFences(device, pending_count, pending.data, VK_TRUE, 0xffffffffffffffff);", """    bench_start := bench_ticks();
    result := vkWaitForFences(device, pending_count, pending.data, VK_TRUE, 0xffffffffffffffff);
    bench.frame.blocked = bench_ticks() - bench_start;
    if result == .SUCCESS bench.completed = bench.submitted;
    return result;"""),
    ("    result = vkQueueSubmit(queue, 1, submit, finished);", """    bench_start := bench_ticks();
    result = vkQueueSubmit(queue, 1, submit, finished);
    bench.frame.submit = bench_ticks() - bench_start;"""),
    ("    result := vkAcquireNextImageKHR(device, swapchain, 0xffffffffffffffff, acquired, acquisition, *index);", """    bench_acquire := bench_ticks();
    result := vkAcquireNextImageKHR(device, swapchain, 0xffffffffffffffff, acquired, acquisition, *index);
    bench.frame.acquire = bench_ticks() - bench_acquire;"""),
    ("                    vkCmdDrawIndexed(commands, mesh.index_count, count, 0, 0, 0);", """                    vkCmdDrawIndexed(commands, mesh.index_count, count, 0, 0, 0);
                    bench_indexed(mesh.index_count, count);"""),
    ("            vkCmdDrawIndexed(commands, mesh.index_count, 1, 0, 0, 0);", """            vkCmdDrawIndexed(commands, mesh.index_count, 1, 0, 0, 0);
            bench_indexed(mesh.index_count, 1);"""),
    ("    result = vkQueuePresentKHR(queue, *presentation);", """    bench.submitted += 1;
    bench_start := bench_ticks();
    result = vkQueuePresentKHR(queue, *presentation);
    bench.frame.present = bench_ticks() - bench_start;"""),
    ("    result := vkCreateSwapchainKHR(device, *swap_info, null, *swapchain);", """    if bench.unpaced {
        count: u32;
        modes_result := vkGetPhysicalDeviceSurfacePresentModesKHR(physical, surface, *count, null);
        if modes_result != .SUCCESS return failure("benchmark present mode count", modes_result);
        modes := NewArray(count, VkPresentModeKHR, allocator = temp);
        modes_result = vkGetPhysicalDeviceSurfacePresentModesKHR(physical, surface, *count, modes.data);
        if modes_result != .SUCCESS return failure("benchmark present modes", modes_result);
        for mode: modes if mode == .IMMEDIATE_KHR swap_info.presentMode = mode;
        if swap_info.presentMode != .IMMEDIATE_KHR return "Missing Vulkan IMMEDIATE presentation.";
    }
    if !bench.unpaced && swap_info.presentMode != .FIFO_KHR {
        return tprint("Missing Vulkan FIFO presentation. Selected %.", swap_info.presentMode);
    }
    result := vkCreateSwapchainKHR(device, *swap_info, null, *swapchain);
    bench.presentation = ifx swap_info.presentMode == .FIFO_KHR then "fifo" else "immediate";"""),
    ("    array_resize(*images, count);", "    bench.buffers = count;\n    array_resize(*images, count);"),
    ("    mesh.index_offset = xx vertex_bytes;", """    bench.uploads += 1;
    bench.upload_bytes += vertex_bytes + index_bytes;
    mesh.index_offset = xx vertex_bytes;"""),
]

D3D12 = [
    ('    if window && SDL.SDL_GetWindowFlags(window) & (.MINIMIZED | .OCCLUDED | .HIDDEN) return false, "", 0;',
     """    if window && SDL.SDL_GetWindowFlags(window) & (.MINIMIZED | .OCCLUDED | .HIDDEN) {
        return false, "Direct3D 12 comparison window is minimized, hidden or occluded.", 0;
    }"""),
    ('    if hr < 0 return failure("GetDesc1", hr);', """    if hr < 0 return failure("GetDesc1", hr);
    if info.Flags & cast(u32) DXGI_ADAPTER_FLAG.SOFTWARE return "Missing a usable Direct3D 12 hardware GPU.";"""),
    ("    error := wait_for_frame();\n    if error return error;\n    if !renderer.swapchain", """    bench_start := bench_ticks();
    error := wait_for_frame();
    bench.frame.slot = bench_ticks() - bench_start;
    if error return error;
    if !renderer.swapchain"""),
    ("        hr := ID3D12Fence_SetEventOnCompletion(fence, submitted, null);", """        bench_start := bench_ticks();
        hr := ID3D12Fence_SetEventOnCompletion(fence, submitted, null);
        bench.frame.blocked = bench_ticks() - bench_start;"""),
    ("    mesh := mesh_slot();", """    bench.uploads += 1;
    bench.upload_bytes += vertex_bytes + index_bytes;
    mesh := mesh_slot();"""),
    ("    work = .IDLE;\n    collect_images();", "    bench.completed = bench.submitted;\n    work = .IDLE;\n    collect_images();"),
    ("    ID3D12CommandQueue_ExecuteCommandLists(queue, 1, *list);", """    bench_start := bench_ticks();
    ID3D12CommandQueue_ExecuteCommandLists(queue, 1, *list);
    bench.frame.submit = bench_ticks() - bench_start;"""),
    ("        ID3D12GraphicsCommandList_DrawIndexedInstanced(commands, index_count, 1, 0, 0, 0);", """        ID3D12GraphicsCommandList_DrawIndexedInstanced(commands, index_count, 1, 0, 0, 0);
        bench_indexed(index_count, 1);"""),
    ("        ID3D12GraphicsCommandList_DrawIndexedInstanced(commands, index_count, count, 0, 0, 0);", """        ID3D12GraphicsCommandList_DrawIndexedInstanced(commands, index_count, count, 0, 0, 0);
        bench_indexed(index_count, count);"""),
    ("    hr := IDXGISwapChain_Present(swapchain, 1, 0);", """    bench.frame.acquire = -1;
    bench_start := bench_ticks();
    hr := IDXGISwapChain_Present(swapchain, ifx bench.unpaced then 0 else 1,
                                ifx bench.unpaced then DXGI_PRESENT_ALLOW_TEARING else 0);
    bench.frame.present = bench_ticks() - bench_start;"""),
    ('    if error return false, error;\n    return hr != DXGI_STATUS_OCCLUDED, "";', """    if error return false, error;
    if hr == DXGI_STATUS_OCCLUDED return false, "Direct3D 12 comparison presentation is occluded.";
    bench.submitted += 1;
    return true, "";"""),
    ("    chain: *IDXGISwapChain1;", """    if bench.unpaced {
        factory5: *IDXGIFactory5;
        feature_iid := #run guid_from_text(IDXGIFactory5_UUID);
        feature_hr := Win.IUnknown_QueryInterface(xx factory, *feature_iid, xx *factory5);
        if feature_hr < 0 return "Missing DXGI unpaced presentation (IDXGIFactory5).";
        defer release(factory5);
        allow: Win.BOOL;
        feature_hr = IDXGIFactory5_CheckFeatureSupport(factory5, .PRESENT_ALLOW_TEARING, *allow, size_of(Win.BOOL));
        if feature_hr < 0 || !allow return "Missing DXGI unpaced presentation (ALLOW_TEARING).";
        desc.Flags = xx DXGI_SWAP_CHAIN_FLAG.ALLOW_TEARING;
    }
    bench.presentation = ifx bench.unpaced then "sync-0-tearing" else "sync-1";
    bench.buffers = BUFFER_COUNT;
    chain: *IDXGISwapChain1;"""),
    ("IDXGISwapChain_ResizeBuffers(renderer.swapchain, BUFFER_COUNT, width, height, FORMAT, 0)", """IDXGISwapChain_ResizeBuffers(renderer.swapchain, BUFFER_COUNT, width, height, FORMAT,
            ifx bench.unpaced then xx DXGI_SWAP_CHAIN_FLAG.ALLOW_TEARING else 0)"""),
]

DRAIN = """
bench_drain :: () -> string {
    if bench.completed == bench.submitted return "No submitted benchmark frame to complete.";
    error := %s();
    if error return error;
    if bench.completed != bench.submitted return "Benchmark completion did not cover the last submission.";
    bench.drains += 1;
    return "";
}
"""

DETAIL_PROBE = "verification/compare/distinct_probe.jai"
DETAIL_EXPORT = """
#scope_export

bench_mesh_detail :: () -> #type *backend.Bench_Detail {
    return *backend.bench_detail;
}
"""
VALIDATE_START = "    for mesh: meshes {\n        if !"
VALIDATE_END = "    for batch: batches {\n        if !batch.count && !find_texture(batch.output_id, queued = true) {"
DETAIL_CLOCKS = {
    "validate_start": "    #if BENCH_DISTINCT bench_detail.validate_start = bench_ticks();\n",
    "validate_end": "    #if BENCH_DISTINCT bench_detail.validate_end = bench_ticks();\n",
    "record_start": "    #if BENCH_DISTINCT bench_detail.record_start = bench_ticks();\n",
    "record_end": "    #if BENCH_DISTINCT if bench_detail.record_start bench_detail.record_end = bench_start;\n",
}
DETAIL_ANCHORS = (
    ("    error = begin_commands();\n    if error return false, error, false;", "    result = vkQueueSubmit(queue, 1, submit, finished);",
     "            bench_indexed(mesh.index_count, 1);"),
    ("    error := reset_commands();\n    if error return false, error;\n    buffer :=", "    ID3D12CommandQueue_ExecuteCommandLists(queue, 1, *list);",
     "        bench_indexed(index_count, 1);"),
)


def patch_source(name, data, changes):
    source = data.decode("utf-8").replace("\r\n", "\n").replace("\r", "\n")
    for anchor, replacement in changes:
        if source.count(anchor) != 1:
            raise ValueError(f"{name}: expected one measurement anchor {anchor.strip()!r}")
        source = source.replace(anchor, replacement, 1)
    return source.encode("utf-8")


def instrumented_sources(read, probe, detail_probe=None, *, split=False, frame_owner=False):
    vulkan, d3d12 = (MODULE + name for name in ("vulkan/module.jai", "d3d12/module.jai"))
    frame = FRAME_SOURCE if split else WINDOW_SOURCE
    view = VIEW_SOURCE if split else WINDOW_SOURCE
    public = {WINDOW_SOURCE: []}
    for path, signature, body in API_CLOCKS:
        if frame_owner:
            signature = FRAME_OWNER_SIGNATURES.get(signature, signature)
        public.setdefault(path if split else WINDOW_SOURCE, []).append((signature, f"{signature}\n{body}"))
    public[view].append((PERSPECTIVE, CAMERA_SNAPSHOT + PERSPECTIVE))
    public[frame].append(
        ('    if width <= 0 || height <= 0 return false, "";\n\n    window.stop_renderer',
         '    if width <= 0 || height <= 0 return false, "Missing comparison drawable at presentation.";\n\n    window.stop_renderer'))
    export_anchor = "#scope_file" if split else FRAME_END
    public[WINDOW_SOURCE].append((export_anchor, WINDOW + "\n" + export_anchor))
    originals = {path: read(path) for path in (*public, vulkan, d3d12)}
    patched = {path: patch_source(path, originals[path], changes) for path, changes in public.items()}
    for path, anchors, drain in ((vulkan, VULKAN, "recycle_commands"),
                                 (d3d12, D3D12, "wait_for_frame")):
        patched[path] = patch_source(path, originals[path], [('#load "../draw_data.jai";',
            '#load "../draw_data.jai";\n#load "../../../verification/compare/probe.jai";\n' + DRAIN % drain), *anchors])
    patched["verification/compare/probe.jai"] = probe
    if detail_probe is not None:
        patched[WINDOW_SOURCE] += DETAIL_EXPORT.encode()
        patched[DETAIL_PROBE] = detail_probe
        for path, (record_start, record_end, draw) in zip((vulkan, d3d12), DETAIL_ANCHORS):
            draw_line = "\n" + draw + "\n"
            patched[path] = patch_source(path, patched[path], [
                ('#load "../../../verification/compare/probe.jai";',
                 '#load "../../../verification/compare/probe.jai";\n#load "../../../verification/compare/distinct_probe.jai";'),
                *((anchor, DETAIL_CLOCKS[clock] + anchor) for clock, anchor in (
                    ("validate_start", VALIDATE_START), ("validate_end", VALIDATE_END),
                    ("record_start", record_start), ("record_end", record_end))),
                (draw_line, draw_line + " " * (len(draw) - len(draw.lstrip())) + "#if BENCH_DISTINCT bench_mesh(mesh.queued_id);\n"),
            ])
    return {path: sha256(data).hexdigest() for path, data in originals.items()}, patched
