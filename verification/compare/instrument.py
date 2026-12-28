from dataclasses import dataclass, replace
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
LOADED_MESHES = b'#load "meshes.jai";'


class NewestFirst(tuple):
    pass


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


OPEN_CLOCKS = """    backend.bench.frame.api.open_enter = backend.bench_ticks();
    defer backend.bench.frame.api.open_exit = backend.bench_ticks();"""
VIEW_START_CLOCK = "    backend.bench.frame.api.view_enter = backend.bench_ticks();"
VIEW_END_CLOCK = "    defer backend.bench.frame.api.view_exit = backend.bench_ticks();"
PRESENT_CLOCKS = """    backend.bench.frame.api.present_enter = backend.bench_ticks();
    defer backend.bench.frame.api.present_exit = backend.bench_ticks();"""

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
]

LOST_MESHES = "    lost := lost_meshes(meshes);"
LOST_TEXTURES = "    if !lost lost = lost_textures(batches);"

PACED_PRESENT = """    bench.frame.acquire = -1;
    bench_start := bench_ticks();
    hr := IDXGISwapChain_Present(swapchain, ifx bench.unpaced then 0 else 1,
                                ifx bench.unpaced then DXGI_PRESENT_ALLOW_TEARING else 0);
    bench.frame.present = bench_ticks() - bench_start;"""
RESIZED_CHAIN = "IDXGISwapChain_ResizeBuffers(renderer.swapchain, BUFFER_COUNT, width, height, FORMAT, chain_flags())"

SIZE_CHECK = '    if width <= 0 || height <= 0 return false, "", 0;\n'
FIRST_PREPARATION = "    error := prepare_frame(window, xx width, xx height);"
SHOWN_WINDOW = """    if window && SDL.SDL_GetWindowFlags(window) & (.MINIMIZED | .OCCLUDED | .HIDDEN) {
        return false, "Direct3D 12 comparison window is minimized, hidden or occluded.", 0;
    }"""

D3D12 = [
    NewestFirst((
        (SIZE_CHECK + FIRST_PREPARATION, f"{SIZE_CHECK}{SHOWN_WINDOW}\n{FIRST_PREPARATION}"),
        ('    if window && SDL.SDL_GetWindowFlags(window) & (.MINIMIZED | .OCCLUDED | .HIDDEN) return false, "", 0;', SHOWN_WINDOW),
    )),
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
    ("    work = .IDLE;\n    collect_images();", "    bench.completed = bench.submitted;\n    work = .IDLE;\n    collect_images();"),
    ("    ID3D12CommandQueue_ExecuteCommandLists(queue, 1, *list);", """    bench_start := bench_ticks();
    ID3D12CommandQueue_ExecuteCommandLists(queue, 1, *list);
    bench.frame.submit = bench_ticks() - bench_start;"""),
    NewestFirst(((present, PACED_PRESENT) for present in (
        "    waits: u32 = ifx wanted_options.unsynchronized then 0 else 1;\n"
        "    hr := IDXGISwapChain_Present(swapchain, waits, ifx tearing && !waits then DXGI_PRESENT_ALLOW_TEARING else 0);",
        "    hr := IDXGISwapChain_Present(swapchain, 1, 0);"))),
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
    NewestFirst((
        (RESIZED_CHAIN, RESIZED_CHAIN),
        ("IDXGISwapChain_ResizeBuffers(renderer.swapchain, BUFFER_COUNT, width, height, FORMAT, 0)",
         """IDXGISwapChain_ResizeBuffers(renderer.swapchain, BUFFER_COUNT, width, height, FORMAT,
            ifx bench.unpaced then xx DXGI_SWAP_CHAIN_FLAG.ALLOW_TEARING else 0)"""),
    )),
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
DETAIL_CLOCKS = {
    "validate_start": "    #if BENCH_DISTINCT bench_detail.validate_start = bench_ticks();\n",
    "validate_end": "    #if BENCH_DISTINCT bench_detail.validate_end = bench_ticks();\n",
    "record_start": "    #if BENCH_DISTINCT bench_detail.record_start = bench_ticks();\n",
    "record_end": "    #if BENCH_DISTINCT if bench_detail.record_start bench_detail.record_end = bench_start;\n",
}
DETAIL_ANCHORS = {
    "vulkan": ("    error = begin_commands();\n    if error return false, error, false;",
               "    result = vkQueueSubmit(queue, 1, submit, finished);"),
    "d3d12": ("    error := reset_commands();\n    if error return false, error;\n    buffer :=",
              "    ID3D12CommandQueue_ExecuteCommandLists(queue, 1, *list);"),
}


@dataclass(frozen=True)
class BackendCalls:
    upload: str
    upload_bytes: str
    draw: str
    instanced_draw: str
    index_count: str
    validation: tuple[str | NewestFirst, str | NewestFirst]

    def counted_draws(self):
        for draw, instances in ((self.draw, "1"), (self.instanced_draw, "count")):
            yield draw, f"{draw}\n{self.counter(draw, instances)}"

    def counter(self, draw, instances):
        return f"{indentation(draw)}bench_indexed({self.index_count}, {instances});"


@dataclass(frozen=True)
class LibraryCalls:
    open: str
    present: str
    view_start: str
    view_end: str
    view: str
    camera: str
    no_drawable: tuple[str, str]
    vulkan: BackendCalls
    d3d12: BackendCalls


OLD_VALIDATION = (
    "    for mesh: meshes {\n        if !",
    "    for batch: batches {\n        if !batch.count && !find_texture(batch.output_id, queued = true) {",
)
MESH_BYTES = "vertex_bytes + index_bytes"
OLD_CALLS = LibraryCalls(
    open=FRAME_BEGIN, present=FRAME_END,
    view_start="begin_3d :: (camera: Camera3) -> bool, string {",
    view_end="end_3d :: () -> bool, string {",
    view="    view, error := perspective(camera, cast(float64) width / height);",
    camera="""    backend.bench.frame.camera = .[
        camera.position.x, camera.position.y, camera.position.z,
        camera.target.x, camera.target.y, camera.target.z,
        camera.up.x, camera.up.y, camera.up.z, camera.fov_y, camera.near, camera.far
    ];
""",
    no_drawable=('    if width <= 0 || height <= 0 return false, "";\n\n    window.stop_renderer',
                 '    if width <= 0 || height <= 0 return false, "Missing comparison drawable at presentation.";\n\n'
                 '    window.stop_renderer'),
    vulkan=BackendCalls(
        upload="    mesh.index_offset = xx vertex_bytes;", upload_bytes=MESH_BYTES,
        draw="            vkCmdDrawIndexed(commands, mesh.index_count, 1, 0, 0, 0);",
        instanced_draw="                    vkCmdDrawIndexed(commands, mesh.index_count, count, 0, 0, 0);",
        index_count="mesh.index_count", validation=OLD_VALIDATION),
    d3d12=BackendCalls(
        upload="    mesh := mesh_slot();", upload_bytes=MESH_BYTES,
        draw="        ID3D12GraphicsCommandList_DrawIndexedInstanced(commands, index_count, 1, 0, 0, 0);",
        instanced_draw="        ID3D12GraphicsCommandList_DrawIndexedInstanced(commands, index_count, count, 0, 0, 0);",
        index_count="index_count", validation=OLD_VALIDATION),
)
OWNER_CALLS = replace(OLD_CALLS, open=FRAME_OWNER_SIGNATURES[FRAME_BEGIN], present=FRAME_OWNER_SIGNATURES[FRAME_END])
RAYLIB_CALLS = LibraryCalls(
    open="begin_frame :: (background: Color, rectangle_batch_limit: int = 0) -> FrameOwner, string {",
    present="end_frame :: (owner: FrameOwner) -> bool, error: string, presented: bool {",
    view_start="begin_mode_3d :: (camera: Camera3D) -> bool, string {",
    view_end="end_mode_3d :: () -> bool, string {",
    view="    view, error := view_through(camera, width, height);",
    camera="""    if camera.projection != .PERSPECTIVE return false, "The comparison needs a perspective camera.";
    backend.bench.frame.camera = .[
        camera.position.x, camera.position.y, camera.position.z,
        camera.target.x, camera.target.y, camera.target.z,
        camera.up.x, camera.up.y, camera.up.z, cast(float32) (cast(float64) camera.fovy * Math.PI64 / 180),
        cast(float32) frame.clip_planes.near, cast(float32) frame.clip_planes.far
    ];
""",
    no_drawable=("""    if width <= 0 || height <= 0 {
        error := draw_only_into_targets();
        draws = frame.early_draws;
        return error, false;
    }
""", """    if width <= 0 || height <= 0 return "Missing comparison drawable at presentation.", false;
"""),
    vulkan=BackendCalls(
        upload="    return create_host_buffer(*mesh.storage, bytes, .VERTEX_BUFFER_BIT | .INDEX_BUFFER_BIT);", upload_bytes="bytes",
        draw="            vkCmdDrawIndexed(commands, call.index_count, 1, 0, 0, 0);",
        instanced_draw="                    vkCmdDrawIndexed(commands, call.index_count, count, 0, 0, 0);",
        index_count="call.index_count",
        validation=(LOST_MESHES, LOST_TEXTURES)),
    d3d12=BackendCalls(
        upload="    mesh := mesh_slot();", upload_bytes=MESH_BYTES,
        draw="        ID3D12GraphicsCommandList_DrawIndexedInstanced(commands, call.index_count, 1, 0, 0, 0);",
        instanced_draw="        ID3D12GraphicsCommandList_DrawIndexedInstanced(commands, call.index_count, count, 0, 0, 0);",
        index_count="call.index_count",
        validation=(
            NewestFirst((LOST_MESHES, "    for meshes {\n        kept := it.slot <")),
            NewestFirst((LOST_TEXTURES, "    for batch: batches {\n"
                         "        if batch.output_id && !find_texture(batch.output_id, queued = true) {")))),
)


def indentation(line):
    return " " * (len(line) - len(line.lstrip()))


def patch_sources(files, changes):
    texts = {name: data.decode("utf-8").replace("\r\n", "\n").replace("\r", "\n") for name, data in files.items()}
    for change in changes:
        spellings = change if isinstance(change, NewestFirst) else (change,)
        anchor, replacement = next((spelling for spelling in spellings if any(spelling[0] in text for text in texts.values())),
                                   spellings[0])
        if sum(text.count(anchor) for text in texts.values()) != 1:
            raise ValueError(f"{' or '.join(texts)}: expected one measurement anchor {anchor.strip()!r}")
        texts = {name: text.replace(anchor, replacement) for name, text in texts.items()}
    return {name: text.encode("utf-8") for name, text in texts.items()}


def patch_source(name, data, changes):
    return patch_sources({name: data}, changes)[name]


def renderer_sources(read, module):
    files = {module: read(module)}
    if LOADED_MESHES in files[module]:
        meshes = module.replace("module.jai", "meshes.jai")
        files[meshes] = read(meshes)
    return files


def inserted_before(anchor, line):
    if isinstance(anchor, NewestFirst):
        return NewestFirst((spelling, line + spelling) for spelling in anchor)
    return anchor, line + anchor


def instrumented_sources(read, probe, detail_probe=None, *, split=False, calls=OLD_CALLS):
    vulkan, d3d12 = (MODULE + name for name in ("vulkan/module.jai", "d3d12/module.jai"))
    frame = FRAME_SOURCE if split else WINDOW_SOURCE
    view = VIEW_SOURCE if split else WINDOW_SOURCE
    public = {WINDOW_SOURCE: []}
    for path, signature, clocks in ((frame, calls.open, OPEN_CLOCKS), (view, calls.view_start, VIEW_START_CLOCK),
                                    (view, calls.view_end, VIEW_END_CLOCK), (frame, calls.present, PRESENT_CLOCKS)):
        public.setdefault(path, []).append((signature, f"{signature}\n{clocks}"))
    public[view].append((calls.view, calls.camera + calls.view))
    public[frame].append(calls.no_drawable)
    export_anchor = "#scope_file" if split else calls.present
    public[WINDOW_SOURCE].append((export_anchor, WINDOW + "\n" + export_anchor))
    renderers = {path: renderer_sources(read, path) for path in (vulkan, d3d12)}
    originals = {path: read(path) for path in public} | renderers[vulkan] | renderers[d3d12]
    patched = {path: patch_source(path, originals[path], changes) for path, changes in public.items()}
    for path, native, anchors, drain in ((vulkan, calls.vulkan, VULKAN, "recycle_commands"),
                                         (d3d12, calls.d3d12, D3D12, "wait_for_frame")):
        upload = f"    bench.uploads += 1;\n    bench.upload_bytes += {native.upload_bytes};\n{native.upload}"
        patched |= patch_sources(renderers[path], [('#load "../draw_data.jai";',
            '#load "../draw_data.jai";\n#load "../../../verification/compare/probe.jai";\n' + DRAIN % drain),
            *anchors, (native.upload, upload), *native.counted_draws()])
    patched["verification/compare/probe.jai"] = probe
    if detail_probe is not None:
        patched[WINDOW_SOURCE] += DETAIL_EXPORT.encode()
        patched[DETAIL_PROBE] = detail_probe
        for path, backend, native in ((vulkan, "vulkan", calls.vulkan), (d3d12, "d3d12", calls.d3d12)):
            anchors = dict(zip(DETAIL_CLOCKS, (*native.validation, *DETAIL_ANCHORS[backend]), strict=True))
            draw_line = f"\n{native.counter(native.draw, '1')}\n"
            patched |= patch_sources({name: patched[name] for name in renderers[path]}, [
                ('#load "../../../verification/compare/probe.jai";',
                 '#load "../../../verification/compare/probe.jai";\n#load "../../../verification/compare/distinct_probe.jai";'),
                *(inserted_before(anchor, DETAIL_CLOCKS[clock]) for clock, anchor in anchors.items()),
                (draw_line, f"{draw_line}{indentation(native.draw)}#if BENCH_DISTINCT bench_mesh(mesh.queued_id);\n"),
            ])
    return {path: sha256(data).hexdigest() for path, data in originals.items()}, patched
