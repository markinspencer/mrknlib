#load "../draw_data.jai";
#load "mipmaps.jai";
#load "mesh_samplers.jai";
#load "../mesh_staging.jai";
#load "mesh_staging.jai";
#load "shaders.jai";

#no_reset keeps_shown_frames := false;

present :: (window: *SDL.SDL_Window, width: s32, height: s32, rgba: [4] u8,
            rectangles: [] Rectangle = .{}, batches: [] Batch = .{}, triangles: [] Triangle = .{},
            meshes: [] Mesh_Draw = .{}, instances: [] Mesh_Data = .{},
            shaders: Shader_Draws = .{}, squares: [] Square = .{}) -> bool, string, s64 {
    if renderer.retiring {
        reason := shutdown();
        if reason return false, reason, 0;
    }
    lost := lost_meshes(meshes);
    if !lost lost = lost_textures(batches);
    if !lost lost = lost_shaders(batches, shaders);
    if lost return false, lost, 0;
    drawable: VkExtent2D = .{cast(u32) width, cast(u32) height};
    error: string;
    presented: bool;
    native_draws: s64;
    for 0..1 {
        error = prepare_frame(window, drawable);
        if error || renderer.target.swapchain == null break;
        if draws_3d_in_window(batches) && !renderer.target.depth.image {
            error = create_depth_buffer();
            if error break;
        }
        if renderer.target.readable {
            error = prepare_frame_copy();
            if error break;
        }
        harmless: bool;
        error, harmless = prepare_pipelines(batches, shaders);
        if harmless return false, error, native_draws;
        if error break;
        wrote_target: bool;
        presented, error, wrote_target = draw(rgba, .{rectangles, triangles, meshes, instances, squares, shaders, batches}, *native_draws);
        if presented || error || wrote_target break;
    }
    if error error = shutdown_after_error(error);
    return presented, error, native_draws;
}

draw_targets :: (rectangles: [] Rectangle, batches: [] Batch, triangles: [] Triangle, meshes: [] Mesh_Draw,
                 instances: [] Mesh_Data, shaders: Shader_Draws, squares: [] Square) -> error: string, native_draws: s64 {
    lost := lost_textures(batches);
    if !lost lost = lost_shaders(batches, shaders);
    if lost return lost, 0;
    error := recycle_commands();
    harmless: bool;
    if !error error, harmless = prepare_pipelines(batches, shaders);
    if harmless return error, 0;
    native_draws: s64;
    lists := Drawing_Lists.{rectangles, triangles, meshes, instances, squares, shaders, batches};
    places: Upload_Places;
    if !error places, error = prepare_vertices(lists);
    if !error error = begin_commands();
    if !error && meshes.count record_mesh_copies();
    if !error renderer.vertex_stage_reads_pictures = any_vertex_stage_reads_pictures(lists);
    if !error _, error = record_batches(null, .[0, 0, 0, 0], lists, places, *native_draws);
    if !error {
        end_pass();
        submit := VkSubmitInfo.{sType = .SUBMIT_INFO, commandBufferCount = 1, pCommandBuffers = *renderer.commands};
        error = submit_commands(*submit);
    }
    if error error = shutdown_after_error(error);
    return error, native_draws;
}

use_options :: (window: *SDL.SDL_Window, width: s32, height: s32, wanted: Window_Options) -> possible: Window_Options {
    wanted_options = wanted;
    if !renderer.device && same_options(wanted, .{}) return wanted;
    error := prepare_device(window, width, height);
    if error return wanted;
    support: Surface_Support;
    support, error = query_surface(renderer.physical, renderer.surface);
    return ifx error then wanted else possible_options(support.caps, wanted);
}

create_mesh :: (window: *SDL.SDL_Window, drawable_width: s32, drawable_height: s32,
                arrays: Mesh_Arrays, facts: Mesh_Facts) -> u64, string {
    mesh, error := prepare_mesh(window, drawable_width, drawable_height, facts);
    if error return 0, error;
    if !mesh.mapped return stage_mesh(mesh, arrays);
    interleave_vertices(mesh.mapped, arrays, facts.vertex_count);
    for SEPARATE_ARRAYS write_array(mesh, it, 0, arrays[it]);
    INDICES :: cast(s64) renderer_types.MeshBuffer.INDICES;
    memcpy(cast(*u8) mesh.mapped + mesh.offsets[INDICES], arrays[INDICES].data, arrays[INDICES].count);
    return number_mesh(mesh), "";
}

mesh_facts :: inline (id: u64) -> *Mesh_Facts, slot: s64 {
    mesh, slot := find_mesh(id);
    return ifx mesh then *mesh.facts else null, slot;
}

queue_mesh :: inline (id: u64, slot: s64) {
    renderer.meshes[slot].queued_id = id;
}

update_mesh :: (id: u64, buffer: renderer_types.MeshBuffer, offset: s64, data: [] u8, facts: Mesh_Facts) -> error: string {
    error := recycle_commands();
    if error return shutdown_after_error(error);
    mesh := find_mesh(id);
    if mesh.queued_id || !mesh.mapped {
        mesh, error = writable_copy(id);
        if error return ifx renderer.retiring then shutdown_after_error(error) else error;
    }
    using renderer_types.MeshBuffer;
    first_value := offset / size_of(float32);
    if buffer == {
        case .POSITION; write_values(mesh.mapped, MESH_VERTEX_BYTES, 3, first_value, data);
        case .TEXCOORD; write_values(cast(*u8) mesh.mapped + size_of([3] float32), MESH_VERTEX_BYTES, 2, first_value, data);
        case;           write_array(mesh, buffer, offset, data);
    }
    mesh.facts = facts;
    return "";
}

add_mesh_array :: (id: u64, buffer: renderer_types.MeshBuffer, data: [] u8) -> error: string {
    error := recycle_commands();
    if error return shutdown_after_error(error);
    if !find_mesh(id).mapped {
        _, error = writable_copy(id);
        if error return ifx renderer.retiring then shutdown_after_error(error) else error;
    }
    error = check_allocation_limit();
    if error return error;
    grown := resource_slot(*renderer.meshes);
    mesh := find_mesh(id);
    grown.facts = mesh.facts;
    grown.facts.array_bytes[buffer] = data.count;
    error = create_mesh_storage(grown);
    if error {
        if renderer.retiring return shutdown_after_error(error);
        destroy_resource(grown);
        return error;
    }
    using mesh.facts;
    memcpy(grown.mapped, mesh.mapped, vertex_count * MESH_VERTEX_BYTES);
    for SEPARATE_ARRAYS copy_stored(mesh, grown, it, stored_bytes(it, array_bytes[it]));
    copy_stored(mesh, grown, .INDICES, index_count * size_of(u32));
    write_array(grown, buffer, 0, data);
    release_resource(mesh);
    grown.id = id;
    place_mesh(grown);
    return "";

    copy_stored :: (from: *Mesh_Buffer, to: *Mesh_Buffer, buffer: renderer_types.MeshBuffer, bytes: s64) {
        memcpy(cast(*u8) to.mapped + to.offsets[buffer], cast(*u8) from.mapped + from.offsets[buffer], bytes);
    }
}

release_mesh :: (id: u64) -> bool {
    mesh := find_mesh(id);
    if !mesh return false;
    table_remove(*renderer.mesh_slots, id);
    return release_resource(mesh);
}

create_texture :: (window: *SDL.SDL_Window, drawable_width: s32, drawable_height: s32,
                   width: s32, height: s32, pixels: [] u8, supplied_levels: s32 = 1,
                   format := PixelFormat.UNCOMPRESSED_R8G8B8A8) -> u64, string {
    if width <= 0 || height <= 0 return 0, "Texture dimensions must be positive.";
    block := renderer_types.block_of(format);
    row := renderer_types.blocks_across(block, width) * block.bytes;
    if !pixels.data || pixels.count < row * renderer_types.blocks_across(block, height) {
        return 0, "Texture data must contain every row of pixels.";
    }
    return allocate_texture(window, drawable_width, drawable_height, width, height, pixels, row, supplied_levels, format);
}

can_show_blocks :: (window: *SDL.SDL_Window, drawable_width: s32, drawable_height: s32,
                    format: PixelFormat, width: s32, height: s32) -> bool, error: string {
    NEEDED :: VkFormatFeatureFlags.SAMPLED_IMAGE_BIT | .SAMPLED_IMAGE_FILTER_LINEAR_BIT | .TRANSFER_SRC_BIT | .TRANSFER_DST_BIT;
    error := prepare_device(window, drawable_width, drawable_height);
    native := native_format(format);
    if error || native == .UNDEFINED return false, error;
    properties: VkFormatProperties;
    vkGetPhysicalDeviceFormatProperties(renderer.physical, native, *properties);
    return (properties.optimalTilingFeatures & NEEDED) == NEEDED, "";
}

fill_reserved_texture :: (id: u64, window: *SDL.SDL_Window, drawable_width: s32, drawable_height: s32,
                          width: s32, height: s32, pixels: [] u8, only_alpha: bool) -> error: string {
    format := ifx only_alpha then PixelFormat.UNCOMPRESSED_GRAYSCALE else .UNCOMPRESSED_R8G8B8A8;
    row := cast(s64) width * (ifx only_alpha then 1 else 4);
    _, error := allocate_texture(window, drawable_width, drawable_height, width, height, pixels, row, format = format, reserved_id = id);
    return error;
}

create_cubemap :: (window: *SDL.SDL_Window, drawable_width: s32, drawable_height: s32, size: s32, sides: [] u8, supplied_levels: s32) -> u64, string {
    id, error := allocate_texture(window, drawable_width, drawable_height, size, size, sides, 0, supplied_levels, layers = CUBE_LAYERS);
    return id, error;
}

create_render_target :: (window: *SDL.SDL_Window, drawable_width: s32, drawable_height: s32,
                         width: s32, height: s32, float := false) -> u64, string {
    if width <= 0 || height <= 0 return 0, "Render target dimensions must be positive.";
    format := ifx float then PixelFormat.UNCOMPRESSED_R16G16B16A16 else .UNCOMPRESSED_R8G8B8A8;
    id, error := allocate_texture(window, drawable_width, drawable_height, width, height, .{}, 0, format = format);
    return id, error;
}

prepare_depth :: (render_target_id: u64) -> error: string {
    if find_texture(renderer_types.depth_id(render_target_id)) return "";
    error := recycle_commands();
    if error return shutdown_after_error(error);
    error = check_allocation_limit();
    if !error error = create_target_depth(render_target_id);
    if error && renderer.retiring return shutdown_after_error(error);
    return error;
}

texture_size :: inline (id: u64) -> s32, s32, bool, Sampling, opaque: bool {
    texture := find_texture(id);
    if !texture || texture.layers == CUBE_LAYERS return 0, 0, false, .{}, false;
    return xx texture.extent.width, xx texture.extent.height, texture.initialized || texture.queued_id != 0, texture.sampling, texture.opaque;
}

check_mesh_filter :: (id: u64) -> string {
    if find_texture(id).format == renderer.depth_format return "A mesh can show the depth of a render texture with .POINT only.";
    if !renderer.linear_filtering return "This Vulkan device cannot linearly filter RGBA8 textures.";
    return "";
}

can_draw_edges :: () -> bool {
    return renderer.draws_edges;
}

is_cubemap :: (id: u64) -> bool {
    texture := find_texture(id);
    return texture != null && texture.layers == CUBE_LAYERS;
}

is_render_target :: inline (id: u64) -> bool {
    texture := find_texture(id);
    return texture != null && texture.framebuffer != null;
}

texture_format :: (id: u64) -> PixelFormat {
    texture := find_texture(id);
    return ifx texture then texture.pixel_format else .UNCOMPRESSED_R8G8B8A8;
}

has_only_alpha :: (id: u64) -> bool {
    texture := find_texture(id);
    return texture != null && texture.format == ALPHA_FORMAT;
}

texture_sampling :: (id: u64, queued := false) -> Sampling {
    texture := find_texture(id, queued);
    return ifx texture then texture.sampling else .{};
}

set_texture_filter :: (id: u64, filter: TextureFilter) -> has_smaller_levels: bool {
    texture := find_texture(id);
    texture.sampling.filter = filter;
    texture.sampling.smaller_levels = texture.levels > 1;
    return texture.sampling.smaller_levels;
}

set_texture_wrap :: (id: u64, wrap: TextureWrap) {
    find_texture(id).sampling.wrap = wrap;
}

set_texture_sampling :: (id: u64, sampling: Sampling) {
    find_texture(id).sampling = sampling;
}

queue_texture :: inline (id: u64) -> picture_id: u64 {
    texture := find_texture(id);
    if !texture return 0;
    texture.queued_id = texture.picture_id;
    if texture.depth_framebuffer queue_depth(renderer_types.depth_id(id));
    return texture.picture_id;
}

queue_depth :: no_inline (id: u64) {
    queue_texture(id);
}

release_finished_textures :: (waiting: [] Batch, shaders: Shader_Draws, output_id: u64) {
    for *texture: renderer.textures {
        if !texture.queued_id continue;
        needed := belongs_to(texture, output_id);
        for waiting if !needed needed = it.texture_id == texture.queued_id || belongs_to(texture, it.output_id) || is_read(texture, shaders, it);
        if !needed unqueue_resource(texture);
    }

    belongs_to :: (texture: *Texture_Image, output_id: u64) -> bool {
        return output_id && (texture.queued_id == output_id || texture.queued_id == renderer_types.depth_id(output_id));
    }

    is_read :: (texture: *Texture_Image, shaders: Shader_Draws, batch: Batch) -> bool {
        for textures_of_setup(shaders, batch.shader_setup) if it.picture_id == texture.queued_id return true;
        return false;
    }
}

discard_draws :: () {
    discard_queue(renderer.textures);
    discard_queue(renderer.meshes);
    discard_queue(renderer.shaders);
}

release_texture :: (id: u64) -> bool {
    if is_render_target(id) release_resource(find_texture(renderer_types.depth_id(id)));
    return release_resource(find_texture(id));
}

read_texture :: (id: u64, pixels: [] u8) -> bool, string {
    texture := find_texture(id);
    if !texture return false, "Invalid or released texture.";
    if !texture.initialized return false, "The render target has no submitted contents.";
    if !pixels.data || pixels.count < texture_bytes(texture) return false, "Texture readback buffer is too short.";
    return read_picture(texture, pixels);
}

shown_frame_size :: () -> width: s32, height: s32, error: string {
    shown := *renderer.frame_copies[renderer.shown_copy];
    if renderer.target.swapchain && !renderer.target.readable return 0, 0, "This graphics device cannot read the window.";
    return xx shown.extent.width, xx shown.extent.height, "";
}

read_shown_frame :: (pixels: [] u8) -> bool, string {
    shown := *renderer.frame_copies[renderer.shown_copy];
    blue_first := shown.format == .B8G8R8A8_UNORM;
    ok, error := read_picture(shown, pixels);
    if !ok return false, error;
    colors := [] [4] u8.{pixels.count / 4, xx pixels.data};
    for * color: colors {
        if blue_first color.*[0], color.*[2] = color.*[2], color.*[0];
        color.*[3] = 255;
    }
    return true, "";
}

Pixel_Area :: struct {
    x, y, width, height: s32;
}

update_texture :: (id: u64, area: Pixel_Area, pixels: [] u8) -> bool, string {
    texture := find_texture(id);
    if !texture return false, "Invalid or released texture.";
    error := recycle_commands();
    if error return false, shutdown_after_error(error);
    keeps_queued_picture := texture.queued_id && !texture.framebuffer;
    error = ifx keeps_queued_picture then change_a_copy(texture, area, pixels) else change_in_place(texture, area, pixels);
    if error && renderer.retiring error = shutdown_after_error(error);
    return !error, error;
}

generate_mipmaps :: (id: u64) -> levels: s32, error: string {
    texture := find_texture(id);
    if !texture return 0, "Invalid or released texture.";
    error := recycle_commands();
    if error return 0, shutdown_after_error(error);
    pixels: [] u8;
    pixels, error = read_levels(texture, 1);
    if !error {
        error = replace_picture(texture, pixels, 1, mipmaps = true);
        free(pixels.data);
    }
    if error {
        if renderer.retiring error = shutdown_after_error(error);
        return 0, error;
    }
    return xx find_texture(id).levels, "";
}

renderer_info :: () -> renderer_types.RendererInfo {
    using renderer.target;
    if !swapchain || status == .OUT_OF_DATE || renderer.retiring return .{backend = .VULKAN};
    return .{backend = .VULKAN, active = true, device_name = to_string(renderer.device_name),
             format = ifx format == .B8G8R8A8_UNORM then .BGRA8_UNORM else .RGBA8_UNORM,
             width = extent.width, height = extent.height};
}

shutdown :: () -> string {
    using renderer;
    if device != null {
        result := wait_for_frame();
        if result == .ERROR_DEVICE_LOST {
            logging.report_error("%", failure("shutdown fence wait", result));
        } else if result != .SUCCESS {
            retiring = true;
            return tprint("Vulkan shutdown deferred (%). Retry drawing or close_window().", result);
        }
        vkDestroyCommandPool(device, pool, null);
        vkDestroyFence(device, acquisition, null);
        vkDestroyFence(device, finished, null);
        vkDestroyFence(device, presented, null);
        vkDestroySemaphore(device, acquired, null);
        vkDestroySemaphore(device, ready, null);
        destroy_host_buffer(*upload);
        destroy_host_buffer(*mesh_staging.source);
        destroy_host_buffer(*staging);
        destroy_resource(*solid_texture);
        destroy_resource(*black_cube);
        for *copy: frame_copies destroy_resource(copy);
        for *texture: textures destroy_resource(texture);
        array_free(textures);
        for *mesh: meshes destroy_resource(mesh);
        array_free(meshes);
        deinit(*mesh_slots);
        for *shader: shaders destroy_resource(shader);
        array_free(shaders);
        destroy_shader_resources();
        destroy_swapchain();
        destroy_mesh_samplers(device, *mesh_samplers);
        destroy_passes(byte_passes);
        destroy_passes(float_passes);
        vkDestroyDescriptorSetLayout(device, texture_layout, null);
        vkDestroyDevice(device, null);
    }
    if surface != null SDL.SDL_Vulkan_DestroySurface(xx instance, xx surface, null);
    if instance != null vkDestroyInstance(instance, null);
    renderer = .{};
    return "";
}

#scope_file

#import "Basic";
#import "Hash_Table";
#import "Vulkan";
renderer_types :: #import "mrknlib/renderer_types";
PixelFormat :: renderer_types.PixelFormat;
shader_files :: #import "mrknlib/shader_files";
logging :: #import "mrknlib/logging";
SDL :: #import "Extensions/SDL3";
Win :: #import "Windows";

#scope_module

FLOAT_FORMAT :: VkFormat.R16G16B16A16_SFLOAT;
ALPHA_FORMAT :: VkFormat.R8_UNORM;
CUBE_LAYERS :: 6;
EFFECT_BYTES :: size_of([4] float32);
INSTANCES_PER_DRAW :: 1024;
MESH_BYTES :: size_of(Mesh_Data);
#assert MESH_BYTES == 80;
#assert offset_of(Mesh_Data, "tint") == 64;

Device_Image :: struct {
    image: VkImage;
    memory: VkDeviceMemory;
    view: VkImageView;
}

Texture_Image :: struct {
    id, picture_id, queued_id: u64;
    sampling: Sampling;
    format: VkFormat = .R8G8B8A8_UNORM;
    pixel_format: PixelFormat = .UNCOMPRESSED_R8G8B8A8;
    extent: VkExtent3D;
    using storage: Device_Image;
    drawn_level: VkImageView;
    descriptors: VkDescriptorPool;
    binding: VkDescriptorSet;
    framebuffer, depth_framebuffer: VkFramebuffer;
    levels: u32;
    layers: u32 = 1;
    initialized, opaque: bool;
}

Host_Buffer :: struct {
    buffer: VkBuffer;
    memory: VkDeviceMemory;
    mapped: *void;
    capacity: s64;
}

Mesh_Buffer :: struct {
    id, queued_id: u64;
    using storage: Host_Buffer;
    offsets: [renderer_types.MESH_BUFFERS] s64;
    facts: Mesh_Facts;
}

Image :: struct {
    handle: VkImage;
    view: VkImageView;
    framebuffer, depth_framebuffer: VkFramebuffer;
}

Output :: enum u8 { WINDOW; BYTE_TEXTURE; FLOAT_TEXTURE; }

Source :: enum u8 { NONE; STRAIGHT; PREMULTIPLIED; PREMULTIPLIED_FLOAT; MASK; }

Pipeline_Key :: struct {
    blend: Blend;
    output: Output;
    source: Source;
    effect, depth, instanced, smooth, opaque, colored, edges: bool;
    sampling: Sampling;
    padding: [3] u8;
}
#assert size_of(Pipeline_Key) == size_of(Blend) + 16;

Pipeline :: struct {
    key: Pipeline_Key;
    pipeline: VkPipeline;
}

Passes :: struct {
    clear, resume: VkRenderPass;
    clear_depth, resume_depth: VkRenderPass;
}

Swapchain_Status :: enum u8 { CURRENT; SUBOPTIMAL; OUT_OF_DATE; }

Swapchain :: struct {
    swapchain: VkSwapchainKHR;
    options: Window_Options;
    samples: VkSampleCountFlags = ._1_BIT;
    transparent: bool;
    sampled_picture: Device_Image;
    format: VkFormat;
    extent: VkExtent2D;
    passes: Passes;
    depth: Device_Image;
    layout, filtered_layout: VkPipelineLayout;
    pipelines: [..] Pipeline;
    last_pipeline: s64;
    images: [..] Image;
    status: Swapchain_Status;
    readable: bool;
}

Renderer :: struct {
    instance: VkInstance;
    surface: VkSurfaceKHR;
    physical: VkPhysicalDevice;
    device_name: [VK_MAX_PHYSICAL_DEVICE_NAME_SIZE] u8;
    device: VkDevice;
    queue: VkQueue;
    target: Swapchain;
    upload, staging: Host_Buffer;
    mesh_staging: Mesh_Staging;
    texture_layout: VkDescriptorSetLayout;
    mesh_samplers: Mesh_Samplers;
    byte_passes, float_passes: Passes;
    depth_format: VkFormat;
    solid_texture, black_cube: Texture_Image;
    frame_copies: [2] Texture_Image;
    shown_copy: s64;
    textures: [..] Texture_Image;
    meshes: [..] Mesh_Buffer;
    mesh_slots: Table(u64, s64);
    last_mesh: s64;
    shaders: [..] Native_Shader;
    shader_resources: Shader_Resources;
    vertex_stage_reads_pictures: bool;
    pending_releases: bool;
    pool: VkCommandPool;
    commands: VkCommandBuffer;
    in_pass: bool;
    pass_extent: VkExtent2D;
    pass_eye: Eye;
    pass_clip: Clip;
    acquired, ready: VkSemaphore;
    acquisition, finished, presented: VkFence;
    pending: [3] VkFence;
    pending_count: u32;
    retiring, linear_filtering, draws_edges, shades_samples: bool;
    strongest_anisotropy: float32;
}

renderer: Renderer;
wanted_options: Window_Options;

shutdown_after_error :: (error: string) -> string {
    reason := shutdown();
    if reason return tprint("% %", error, reason);
    return error;
}

track_fence :: (fence: VkFence, result: VkResult) {
    using renderer;
    accepted := result == .SUCCESS || result == .SUBOPTIMAL_KHR || result == .ERROR_DEVICE_LOST;
    rejected_present := fence == presented && (result == .ERROR_OUT_OF_DATE_KHR || result == .ERROR_SURFACE_LOST_KHR);
    if !accepted && !rejected_present return;

    pending[pending_count] = fence;
    pending_count += 1;
}

wait_for_frame :: () -> VkResult {
    using renderer;
    if pending_count == 0 return .SUCCESS;
    return vkWaitForFences(device, pending_count, pending.data, VK_TRUE, 0xffffffffffffffff);
}

destroy_swapchain :: () {
    using renderer;
    for image: target.images {
        if image.depth_framebuffer vkDestroyFramebuffer(device, image.depth_framebuffer, null);
        vkDestroyFramebuffer(device, image.framebuffer, null);
        vkDestroyImageView(device, image.view, null);
    }
    array_free(target.images);
    destroy_device_image(*target.depth);
    destroy_device_image(*target.sampled_picture);
    for target.pipelines vkDestroyPipeline(device, it.pipeline, null);
    array_free(target.pipelines);
    vkDestroyPipelineLayout(device, target.layout, null);
    vkDestroyPipelineLayout(device, target.filtered_layout, null);
    destroy_passes(target.passes);
    vkDestroySwapchainKHR(device, target.swapchain, null);
    target = .{};
}

prepare_frame :: (window: *SDL.SDL_Window, drawable: VkExtent2D) -> string {
    using renderer;
    if device == null return initialize(window, drawable);
    reason := recycle_commands();
    if reason return reason;
    if target.swapchain != null && target.status == .CURRENT && same_options(target.options, wanted_options) &&
        target.extent.width == drawable.width && target.extent.height == drawable.height return "";

    support, error := query_surface(physical, surface);
    if error return error;
    destroy_swapchain();
    if wanted_options.transparent erase_behind_picture(window);
    return create_swapchain(support, drawable);
}

erase_behind_picture :: (window: *SDL.SDL_Window) {
    properties := SDL.SDL_GetWindowProperties(window);
    hwnd: Win.HWND = SDL.SDL_GetPointerProperty(properties, SDL.SDL_PROP_WINDOW_WIN32_HWND_POINTER, null);
    Win.SendMessageW(hwnd, Win.WM_ERASEBKGND, 0, 0);
}

recycle_commands :: (readback: [] u8 = .{}) -> string {
    using renderer;
    if !pending_count return "";
    result := wait_for_frame();
    if result != .SUCCESS return failure("frame fence wait", result);
    result = vkResetFences(device, pending_count, pending.data);
    pending_count = 0;
    if result != .SUCCESS return failure("frame fence reset", result);
    if staging.buffer != null {
        if readback.data memcpy(readback.data, staging.mapped, staging.capacity);
        destroy_host_buffer(*staging);
    }
    if pending_releases {
        for *texture: textures if !texture.id && !texture.queued_id destroy_resource(texture);
        for *mesh: meshes if !mesh.id && !mesh.queued_id destroy_resource(mesh);
        for *shader: shaders if !shader.id && !shader.queued_id destroy_resource(shader);
        pending_releases = false;
    }
    return "";
}

failure :: (operation: string, result: VkResult) -> string {
    if result == .ERROR_DEVICE_LOST renderer.retiring = true;
    return tprint("Vulkan % failed (%).", operation, result);
}

creation_failure :: (operation: string, result: VkResult, output: *$Handle) -> string {
    output.* = null;
    return failure(operation, result);
}

has_extension :: (extensions: [] VkExtensionProperties, name: string) -> bool {
    for extension: extensions if to_string(extension.extensionName) == name return true;
    return false;
}

Surface_Maintenance :: struct {
    khr, ext: bool;
}

create_instance :: () -> Surface_Maintenance, string {
    count: u32;
    result := vkEnumerateInstanceExtensionProperties(null, *count, null);
    if result != .SUCCESS return .{}, failure("instance extension query", result);
    extensions := NewArray(count, VkExtensionProperties, allocator = temp);
    result = vkEnumerateInstanceExtensionProperties(null, *count, extensions.data);
    if result != .SUCCESS return .{}, failure("instance extension query", result);
    extensions.count = count;
    maintenance: Surface_Maintenance;
    maintenance.khr = has_extension(extensions, VK_KHR_SURFACE_MAINTENANCE_1_EXTENSION_NAME);
    maintenance.ext = has_extension(extensions, VK_EXT_SURFACE_MAINTENANCE_1_EXTENSION_NAME);
    if !has_extension(extensions, VK_KHR_GET_SURFACE_CAPABILITIES_2_EXTENSION_NAME) ||
        (!maintenance.khr && !maintenance.ext) {
        return .{}, "Vulkan needs VK_KHR_get_surface_capabilities2 and either VK_KHR_surface_maintenance1 or VK_EXT_surface_maintenance1.";
    }

    sdl_names := SDL.SDL_Vulkan_GetInstanceExtensions(*count);
    if sdl_names == null {
        return .{}, tprint("SDL Vulkan extension query failed (%).", to_string(SDL.SDL_GetError()));
    }
    names: [..] *u8;
    names.allocator = temp;
    for i: 0..cast(s64) count - 1 array_add(*names, sdl_names[i]);
    array_add(*names, temp_c_string(VK_KHR_GET_SURFACE_CAPABILITIES_2_EXTENSION_NAME));
    if maintenance.khr array_add(*names, temp_c_string(VK_KHR_SURFACE_MAINTENANCE_1_EXTENSION_NAME));
    if maintenance.ext array_add(*names, temp_c_string(VK_EXT_SURFACE_MAINTENANCE_1_EXTENSION_NAME));

    app: VkApplicationInfo = .{sType = .APPLICATION_INFO, apiVersion = VK_API_VERSION_1_1};
    info: VkInstanceCreateInfo = .{
        sType = .INSTANCE_CREATE_INFO, pApplicationInfo = *app,
        enabledExtensionCount = xx names.count, ppEnabledExtensionNames = names.data
    };
    result = vkCreateInstance(*info, null, *renderer.instance);
    if result != .SUCCESS return .{}, creation_failure("instance creation", result, *renderer.instance);
    return maintenance, "";
}

initialize :: (window: *SDL.SDL_Window, drawable: VkExtent2D) -> string {
    using renderer;
    maintenance, reason := create_instance();
    if reason return reason;

    if !SDL.SDL_Vulkan_CreateSurface(window, xx instance, null, xx *surface) {
        surface = null;
        return tprint("SDL Vulkan surface creation failed (%).", to_string(SDL.SDL_GetError()));
    }

    count: u32;
    result := vkEnumeratePhysicalDevices(instance, *count, null);
    if result != .SUCCESS return failure("device enumeration", result);
    devices := NewArray(count, VkPhysicalDevice, allocator = temp);
    result = vkEnumeratePhysicalDevices(instance, *count, devices.data);
    if result != .SUCCESS return failure("device enumeration", result);

    devices.count = count;
    reason = "Vulkan device selection failed. No devices were found.";
    for candidate: devices {
        support, error := query_device(candidate, surface, maintenance);
        if error {
            reason = error;
            continue;
        }
        physical = candidate;
        device_name = support.device_name;
        error = create_device(support.family, support.maintenance);
        if error return error;
        return create_swapchain(support.surface, drawable);
    }
    return reason;
}

Device_Support :: struct {
    family: u32;
    maintenance: string;
    surface: Surface_Support;
    device_name: [VK_MAX_PHYSICAL_DEVICE_NAME_SIZE] u8;
}

Surface_Support :: struct {
    caps: VkSurfaceCapabilitiesKHR;
    format: VkFormat;
}

query_device :: (candidate: VkPhysicalDevice, surface: VkSurfaceKHR, available: Surface_Maintenance) -> Device_Support, string {
    properties: VkPhysicalDeviceProperties;
    vkGetPhysicalDeviceProperties(candidate, *properties);
    if properties.apiVersion < VK_API_VERSION_1_1 return .{}, "Vulkan presentation needs a Vulkan 1.1 device.";

    count: u32;
    result := vkEnumerateDeviceExtensionProperties(candidate, null, *count, null);
    if result != .SUCCESS return .{}, failure("device extension query", result);
    extensions := NewArray(count, VkExtensionProperties, allocator = temp);
    result = vkEnumerateDeviceExtensionProperties(candidate, null, *count, extensions.data);
    if result != .SUCCESS return .{}, failure("device extension query", result);
    extensions.count = count;
    if !has_extension(extensions, VK_KHR_SWAPCHAIN_EXTENSION_NAME) {
        return .{}, "Vulkan device does not support VK_KHR_swapchain.";
    }
    maintenance: string;
    if available.khr && has_extension(extensions, VK_KHR_SWAPCHAIN_MAINTENANCE_1_EXTENSION_NAME) {
        maintenance = VK_KHR_SWAPCHAIN_MAINTENANCE_1_EXTENSION_NAME;
    } else if available.ext && has_extension(extensions, VK_EXT_SWAPCHAIN_MAINTENANCE_1_EXTENSION_NAME) {
        maintenance = VK_EXT_SWAPCHAIN_MAINTENANCE_1_EXTENSION_NAME;
    } else {
        return .{}, "Vulkan presentation fences need VK_KHR_swapchain_maintenance1 or VK_EXT_swapchain_maintenance1.";
    }
    fences: VkPhysicalDeviceSwapchainMaintenance1FeaturesKHR = .{
        sType = .PHYSICAL_DEVICE_SWAPCHAIN_MAINTENANCE_1_FEATURES_KHR
    };
    features: VkPhysicalDeviceFeatures2 = .{sType = .PHYSICAL_DEVICE_FEATURES_2, pNext = *fences};
    vkGetPhysicalDeviceFeatures2(candidate, *features);
    if !fences.swapchainMaintenance1 {
        return .{}, "Vulkan presentation fences need the swapchainMaintenance1 feature.";
    }

    vkGetPhysicalDeviceQueueFamilyProperties(candidate, *count, null);
    families := NewArray(count, VkQueueFamilyProperties, allocator = temp);
    vkGetPhysicalDeviceQueueFamilyProperties(candidate, *count, families.data);
    family_index := VK_QUEUE_FAMILY_IGNORED;
    for family, index: families {
        if !(family.queueFlags & .GRAPHICS_BIT) || !family.queueCount continue;
        presents: VkBool32;
        result = vkGetPhysicalDeviceSurfaceSupportKHR(candidate, xx index, surface, *presents);
        if result != .SUCCESS return .{}, failure("queue presentation support query", result);
        if presents {
            family_index = xx index;
            break;
        }
    }
    if family_index == VK_QUEUE_FAMILY_IGNORED return .{}, "Vulkan needs a graphics queue that can present to this window.";

    support, error := query_surface(candidate, surface);
    return .{family_index, maintenance, support, properties.deviceName}, error;
}

query_surface :: (candidate: VkPhysicalDevice, surface: VkSurfaceKHR) -> Surface_Support, string {
    caps: VkSurfaceCapabilitiesKHR;
    result := vkGetPhysicalDeviceSurfaceCapabilitiesKHR(candidate, surface, *caps);
    if result != .SUCCESS return .{}, failure("surface capabilities query", result);
    if !(caps.supportedUsageFlags & .COLOR_ATTACHMENT_BIT) || !(caps.supportedCompositeAlpha & .OPAQUE_BIT_KHR) {
        return .{}, "Vulkan surface must support opaque color attachments.";
    }

    count: u32;
    result = vkGetPhysicalDeviceSurfaceFormatsKHR(candidate, surface, *count, null);
    if result != .SUCCESS return .{}, failure("surface format query", result);
    formats := NewArray(count, VkSurfaceFormatKHR, allocator = temp);
    result = vkGetPhysicalDeviceSurfaceFormatsKHR(candidate, surface, *count, formats.data);
    if result != .SUCCESS return .{}, failure("surface format query", result);
    formats.count = count;
    for choice: formats {
        if choice.colorSpace != .COLOR_SPACE_SRGB_NONLINEAR_KHR continue;
        if choice.format == .UNDEFINED return .{caps, .B8G8R8A8_UNORM}, "";
        if choice.format == .B8G8R8A8_UNORM || choice.format == .R8G8B8A8_UNORM {
            return .{caps, choice.format}, "";
        }
    }
    return .{}, "Vulkan surface needs an 8-bit BGRA or RGBA UNORM format in the sRGB color space.";
}

create_device :: (family: u32, maintenance: string) -> string {
    using renderer;
    priority: float32 = 1;
    queue_info: VkDeviceQueueCreateInfo = .{
        sType = .DEVICE_QUEUE_CREATE_INFO, queueFamilyIndex = family, queueCount = 1, pQueuePriorities = *priority
    };
    extensions: [2] *u8 = .[temp_c_string(VK_KHR_SWAPCHAIN_EXTENSION_NAME), temp_c_string(maintenance)];
    fences: VkPhysicalDeviceSwapchainMaintenance1FeaturesKHR = .{
        sType = .PHYSICAL_DEVICE_SWAPCHAIN_MAINTENANCE_1_FEATURES_KHR, swapchainMaintenance1 = VK_TRUE
    };
    available: VkPhysicalDeviceFeatures;
    vkGetPhysicalDeviceFeatures(physical, *available);
    wanted := VkPhysicalDeviceFeatures.{samplerAnisotropy = available.samplerAnisotropy, fillModeNonSolid = available.fillModeNonSolid,
                                                sampleRateShading = available.sampleRateShading,
                                                textureCompressionBC = available.textureCompressionBC,
                                                textureCompressionETC2 = available.textureCompressionETC2,
                                                textureCompressionASTC_LDR = available.textureCompressionASTC_LDR};
    device_info: VkDeviceCreateInfo = .{
        sType = .DEVICE_CREATE_INFO, queueCreateInfoCount = 1, pQueueCreateInfos = *queue_info, pEnabledFeatures = *wanted,
        enabledExtensionCount = 2, ppEnabledExtensionNames = extensions.data, pNext = *fences
    };
    result := vkCreateDevice(physical, *device_info, null, *device);
    if result != .SUCCESS return creation_failure("device creation", result, *device);
    vkGetDeviceQueue(device, family, 0, *queue);
    rgba: VkFormatProperties;
    vkGetPhysicalDeviceFormatProperties(physical, .R8G8B8A8_UNORM, *rgba);
    draws_edges = available.fillModeNonSolid == VK_TRUE;
    shades_samples = available.sampleRateShading == VK_TRUE;
    linear_filtering = (rgba.optimalTilingFeatures & .SAMPLED_IMAGE_FILTER_LINEAR_BIT) != 0;
    properties: VkPhysicalDeviceProperties;
    vkGetPhysicalDeviceProperties(physical, *properties);
    strongest_anisotropy = ifx available.samplerAnisotropy then properties.limits.maxSamplerAnisotropy else 1;
    depth_format = find_depth_format();

    pool_info: VkCommandPoolCreateInfo = .{
        sType = .COMMAND_POOL_CREATE_INFO, queueFamilyIndex = family, flags = .RESET_COMMAND_BUFFER_BIT
    };
    result = vkCreateCommandPool(device, *pool_info, null, *pool);
    if result != .SUCCESS return creation_failure("command pool creation", result, *pool);
    buffer_info: VkCommandBufferAllocateInfo = .{
        sType = .COMMAND_BUFFER_ALLOCATE_INFO, commandPool = pool, level = .PRIMARY, commandBufferCount = 1
    };
    result = vkAllocateCommandBuffers(device, *buffer_info, *commands);
    if result != .SUCCESS return failure("command buffer allocation", result);
    fence_info: VkFenceCreateInfo = .{sType = .FENCE_CREATE_INFO};
    result = vkCreateFence(device, *fence_info, null, *acquisition);
    if result != .SUCCESS return creation_failure("acquisition fence creation", result, *acquisition);
    result = vkCreateFence(device, *fence_info, null, *finished);
    if result != .SUCCESS return creation_failure("frame fence creation", result, *finished);
    result = vkCreateFence(device, *fence_info, null, *presented);
    if result != .SUCCESS return creation_failure("presentation fence creation", result, *presented);
    semaphore_info: VkSemaphoreCreateInfo = .{sType = .SEMAPHORE_CREATE_INFO};
    result = vkCreateSemaphore(device, *semaphore_info, null, *acquired);
    if result != .SUCCESS return creation_failure("acquire semaphore creation", result, *acquired);
    result = vkCreateSemaphore(device, *semaphore_info, null, *ready);
    if result != .SUCCESS return creation_failure("present semaphore creation", result, *ready);
    binding: VkDescriptorSetLayoutBinding = .{
        descriptorType = .SAMPLED_IMAGE, descriptorCount = 1, stageFlags = .FRAGMENT_BIT
    };
    layout_info: VkDescriptorSetLayoutCreateInfo = .{
        sType = .DESCRIPTOR_SET_LAYOUT_CREATE_INFO, bindingCount = 1, pBindings = *binding
    };
    result = vkCreateDescriptorSetLayout(device, *layout_info, null, *texture_layout);
    if result != .SUCCESS return creation_failure("texture descriptor layout creation", result, *texture_layout);
    return "";
}

find_depth_format :: () -> VkFormat {
    NEEDED :: VkFormatFeatureFlags.DEPTH_STENCIL_ATTACHMENT_BIT | .SAMPLED_IMAGE_BIT;
    for VkFormat.[.D32_SFLOAT, .X8_D24_UNORM_PACK32, .D16_UNORM] {
        properties: VkFormatProperties;
        vkGetPhysicalDeviceFormatProperties(renderer.physical, it, *properties);
        if (properties.optimalTilingFeatures & NEEDED) == NEEDED return it;
    }
    return .UNDEFINED;
}

Kept :: enum_flags { COLOR; DEPTH; }

create_passes :: (passes: *Passes, format: VkFormat, into_texture: bool) -> string {
    error := create_pass(*passes.clear, format, into_texture, kept = 0);
    if !error error = create_pass(*passes.resume, format, into_texture, kept = .COLOR);
    return error;
}

create_depth_passes :: (passes: *Passes, format: VkFormat, into_texture: bool) -> string {
    error := create_pass(*passes.clear_depth, format, into_texture, kept = ifx into_texture then 0 else .COLOR, depth = true);
    if !error error = create_pass(*passes.resume_depth, format, into_texture, kept = .COLOR | .DEPTH, depth = true);
    return error;
}

destroy_passes :: (passes: Passes) {
    for VkRenderPass.[passes.clear, passes.resume, passes.clear_depth, passes.resume_depth] vkDestroyRenderPass(renderer.device, it, null);
}

create_pass :: (output: *VkRenderPass, format: VkFormat, into_texture: bool, kept: Kept, depth := false) -> string {
    attachments: [2] VkAttachmentDescription;
    samples := ifx into_texture then ._1_BIT else renderer.target.samples;
    window_layout: VkImageLayout = ifx samples == ._1_BIT then .PRESENT_SRC_KHR else .COLOR_ATTACHMENT_OPTIMAL;
    layouts := VkImageLayout.[ifx into_texture then .SHADER_READ_ONLY_OPTIMAL else window_layout,
                              ifx into_texture then .SHADER_READ_ONLY_OPTIMAL else .DEPTH_STENCIL_ATTACHMENT_OPTIMAL];
    formats := VkFormat.[format, renderer.depth_format];
    for keeps, index: bool.[(kept & .COLOR) != 0, (kept & .DEPTH) != 0] {
        attachments[index] = .{
            format = formats[index], samples = samples, loadOp = ifx keeps then .LOAD else .CLEAR, storeOp = .STORE,
            stencilLoadOp = .DONT_CARE, stencilStoreOp = .DONT_CARE,
            initialLayout = ifx keeps then layouts[index] else .UNDEFINED, finalLayout = layouts[index]
        };
    }

    color_reference: VkAttachmentReference = .{attachment = 0, layout = .COLOR_ATTACHMENT_OPTIMAL};
    depth_reference: VkAttachmentReference = .{attachment = 1, layout = .DEPTH_STENCIL_ATTACHMENT_OPTIMAL};
    subpass: VkSubpassDescription = .{
        pipelineBindPoint = .GRAPHICS, colorAttachmentCount = 1, pColorAttachments = *color_reference,
        pDepthStencilAttachment = ifx depth then *depth_reference else null
    };
    drawing_stages: VkPipelineStageFlags = .COLOR_ATTACHMENT_OUTPUT_BIT;
    writes: VkAccessFlags = .COLOR_ATTACHMENT_WRITE_BIT;
    reads: VkAccessFlags = .COLOR_ATTACHMENT_READ_BIT;
    if depth {
        drawing_stages |= .EARLY_FRAGMENT_TESTS_BIT | .LATE_FRAGMENT_TESTS_BIT;
        writes |= .DEPTH_STENCIL_ATTACHMENT_WRITE_BIT;
        reads |= .DEPTH_STENCIL_ATTACHMENT_READ_BIT;
    }
    dependencies: [2] VkSubpassDependency = .[
        .{
            srcSubpass = VK_SUBPASS_EXTERNAL, dstSubpass = 0,
            srcStageMask = .FRAGMENT_SHADER_BIT | drawing_stages, srcAccessMask = .SHADER_READ_BIT | writes,
            dstStageMask = drawing_stages, dstAccessMask = reads | writes
        },
        .{
            srcSubpass = 0, dstSubpass = VK_SUBPASS_EXTERNAL,
            srcStageMask = drawing_stages, srcAccessMask = writes,
            dstStageMask = .FRAGMENT_SHADER_BIT | .TRANSFER_BIT | drawing_stages,
            dstAccessMask = .SHADER_READ_BIT | .TRANSFER_READ_BIT | reads | writes
        }
    ];
    info: VkRenderPassCreateInfo = .{
        sType = .RENDER_PASS_CREATE_INFO, attachmentCount = ifx depth then 2 else 1, pAttachments = attachments.data,
        subpassCount = 1, pSubpasses = *subpass, dependencyCount = dependencies.count, pDependencies = dependencies.data
    };
    result := vkCreateRenderPass(renderer.device, *info, null, output);
    if result != .SUCCESS return creation_failure("render pass creation", result, output);
    return "";
}

create_framebuffer :: (pass: VkRenderPass, view: VkImageView, extent: VkExtent2D, output: *VkFramebuffer,
                       depth_view: VkImageView = null) -> string {
    views: [2] VkImageView = .[view, depth_view];
    info: VkFramebufferCreateInfo = .{
        sType = .FRAMEBUFFER_CREATE_INFO, renderPass = pass, attachmentCount = 1, pAttachments = views.data,
        width = extent.width, height = extent.height, layers = 1
    };
    if depth_view info.attachmentCount = 2;
    result := vkCreateFramebuffer(renderer.device, *info, null, output);
    if result != .SUCCESS return creation_failure("framebuffer creation", result, output);
    return "";
}

same_options :: (a: Window_Options, b: Window_Options) -> bool {
    return memcmp(*a, *b, size_of(Window_Options)) == 0;
}

possible_options :: (caps: VkSurfaceCapabilitiesKHR, wanted: Window_Options) -> Window_Options {
    possible := wanted;
    if wanted.unsynchronized possible.unsynchronized = free_present_mode() != .FIFO_KHR;
    if wanted.four_samples possible.four_samples = offers_four_samples(caps);
    if wanted.transparent possible.transparent = cast(bool) (caps.supportedCompositeAlpha & .PRE_MULTIPLIED_BIT_KHR);
    return possible;
}

offers_four_samples :: (caps: VkSurfaceCapabilitiesKHR) -> bool {
    properties: VkPhysicalDeviceProperties;
    vkGetPhysicalDeviceProperties(renderer.physical, *properties);
    counts := properties.limits.framebufferColorSampleCounts & properties.limits.framebufferDepthSampleCounts;
    return cast(bool) (counts & ._4_BIT) && cast(bool) (caps.supportedUsageFlags & .TRANSFER_DST_BIT);
}

free_present_mode :: () -> VkPresentModeKHR {
    using renderer;
    count: u32;
    if vkGetPhysicalDeviceSurfacePresentModesKHR(physical, surface, *count, null) != .SUCCESS return .FIFO_KHR;
    modes := NewArray(count, VkPresentModeKHR, allocator = temp);
    if vkGetPhysicalDeviceSurfacePresentModesKHR(physical, surface, *count, modes.data) != .SUCCESS return .FIFO_KHR;
    for wanted: VkPresentModeKHR.[.IMMEDIATE_KHR, .MAILBOX_KHR] for modes if it == wanted return wanted;
    return .FIFO_KHR;
}

create_swapchain :: (support: Surface_Support, drawable: VkExtent2D) -> string {
    using renderer;
    using target;
    caps := support.caps;
    options = wanted_options;
    used := possible_options(caps, options);
    extent = caps.currentExtent;
    if extent.width == 0xffffffff {
        extent.width = clamp(drawable.width, caps.minImageExtent.width, caps.maxImageExtent.width);
        extent.height = clamp(drawable.height, caps.minImageExtent.height, caps.maxImageExtent.height);
    }
    if !extent.width || !extent.height return "";
    format = support.format;
    desired := caps.minImageCount + 1;
    if caps.maxImageCount && desired > caps.maxImageCount desired = caps.maxImageCount;
    readable = keeps_shown_frames && cast(bool) (caps.supportedUsageFlags & .TRANSFER_SRC_BIT);
    usage: VkImageUsageFlags = .COLOR_ATTACHMENT_BIT;
    if readable usage |= .TRANSFER_SRC_BIT;
    if used.four_samples {
        usage |= .TRANSFER_DST_BIT;
        samples = ._4_BIT;
    }
    transparent = used.transparent;
    swap_info: VkSwapchainCreateInfoKHR = .{
        sType = .SWAPCHAIN_CREATE_INFO_KHR, surface = surface, minImageCount = desired,
        imageFormat = format, imageColorSpace = .COLOR_SPACE_SRGB_NONLINEAR_KHR,
        imageExtent = extent, imageArrayLayers = 1, imageUsage = usage,
        imageSharingMode = .EXCLUSIVE, preTransform = caps.currentTransform,
        compositeAlpha = ifx transparent then .PRE_MULTIPLIED_BIT_KHR else .OPAQUE_BIT_KHR,
        presentMode = ifx used.unsynchronized then free_present_mode() else .FIFO_KHR, clipped = ifx readable then VK_FALSE else VK_TRUE
    };
    result := vkCreateSwapchainKHR(device, *swap_info, null, *swapchain);
    if result != .SUCCESS return creation_failure("swapchain creation", result, *swapchain);

    error := create_passes(*passes, format, into_texture = false);
    if !error && used.four_samples error = create_sampled_picture();
    if error return error;

    count: u32;
    result = vkGetSwapchainImagesKHR(device, swapchain, *count, null);
    if result != .SUCCESS return failure("swapchain image count", result);
    handles := NewArray(count, VkImage, allocator = temp);
    result = vkGetSwapchainImagesKHR(device, swapchain, *count, handles.data);
    if result != .SUCCESS return failure("swapchain image enumeration", result);
    images.allocator = context.default_allocator;
    array_resize(*images, count);
    for *image, i: images {
        image.handle = handles[i];
        view_info: VkImageViewCreateInfo = .{
            sType = .IMAGE_VIEW_CREATE_INFO, image = handles[i], viewType = ._2D, format = format,
            subresourceRange = .{aspectMask = .COLOR_BIT, levelCount = 1, layerCount = 1}
        };
        result = vkCreateImageView(device, *view_info, null, *image.view);
        if result != .SUCCESS return creation_failure("image view creation", result, *image.view);

        error = create_framebuffer(passes.clear, drawn_view(image), extent, *image.framebuffer);
        if error return error;
    }
    return "";
}

drawn_view :: (image: *Image) -> VkImageView {
    return ifx renderer.target.sampled_picture.view then renderer.target.sampled_picture.view else image.view;
}

create_sampled_picture :: () -> string {
    using renderer.target;
    info: VkImageCreateInfo = .{
        sType = .IMAGE_CREATE_INFO, imageType = ._2D, format = format, extent = .{extent.width, extent.height, 1},
        mipLevels = 1, arrayLayers = 1, samples = samples, tiling = .OPTIMAL,
        usage = .COLOR_ATTACHMENT_BIT | .TRANSFER_SRC_BIT, sharingMode = .EXCLUSIVE
    };
    return create_device_image(*sampled_picture, *info, .COLOR_BIT);
}

draws_3d_in_window :: (batches: [] Batch) -> bool {
    for batches if it.depth && !it.output_id return true;
    return false;
}

create_depth_buffer :: () -> string {
    using renderer;
    using target;
    info: VkImageCreateInfo = .{
        sType = .IMAGE_CREATE_INFO, imageType = ._2D, format = depth_format, extent = .{extent.width, extent.height, 1},
        mipLevels = 1, arrayLayers = 1, samples = samples, tiling = .OPTIMAL,
        usage = .DEPTH_STENCIL_ATTACHMENT_BIT, sharingMode = .EXCLUSIVE
    };
    limits: VkImageFormatProperties;
    result := vkGetPhysicalDeviceImageFormatProperties(physical, info.format, info.imageType, info.tiling, info.usage, 0, *limits);
    if result != .SUCCESS return failure("depth format query", result);
    if extent.width > limits.maxExtent.width || extent.height > limits.maxExtent.height {
        return "Vulkan needs a depth attachment that fits the window.";
    }
    error := create_device_image(*depth, *info, .DEPTH_BIT);
    if !error error = create_depth_passes(*passes, format, into_texture = false);
    for * images if !error error = create_framebuffer(passes.clear_depth, drawn_view(it), extent, *it.depth_framebuffer, depth.view);
    return error;
}

lost_meshes :: (draws: [] Mesh_Draw) -> error: string {
    for draws {
        kept := it.slot < renderer.meshes.count && renderer.meshes[it.slot].queued_id == it.mesh_id;
        if !kept return "Renderer reset before presentation. Recreate the meshes.";
    }
    return "";
}

lost_textures :: (batches: [] Batch) -> error: string {
    for batch: batches {
        if batch.output_id && !find_texture(batch.output_id, queued = true) {
            return "Renderer reset before presentation. Recreate the render targets.";
        }
        if batch.texture_id && !find_texture(batch.texture_id, queued = true) {
            return "Renderer reset before presentation. Recreate the textures.";
        }
    }
    return "";
}

prepare_pipelines :: (batches: [] Batch, shaders: Shader_Draws) -> error: string, harmless: bool {
    for *entry, i: batches {
        if !entry.count continue;
        if entry.mesh && i {
            if entry.shader_setup {
                if same_mesh_bindings(entry, shaders) continue;
            } else if memcmp(entry, entry - 1, size_of(Batch)) == 0 continue;
        }
        batch := entry.*;
        error: string;
        if batch.shader_setup {
            error = prepare_shader_pipeline(batch, shaders);
            if error return error, !renderer.retiring;
            continue;
        }
        if batch.mesh && !batch.texture_id && !renderer.solid_texture.image {
            error = prepare_solid_texture();
            if error return error, false;
        }
        if batch.smooth {
            error = prepare_mesh_sampler(renderer.device, *renderer.mesh_samplers, batch.sampling, renderer.strongest_anisotropy);
            if error return error, !renderer.retiring;
        }
        texture := batch_texture(batch);
        pipeline := pipeline_slot(batch, texture);
        if pipeline.* continue;
        error = create_pipeline(pipeline, batch, texture);
        if error return error, (batch.effect.active || batch.depth) && !renderer.retiring;
    }
    return "", false;
}

source_of :: (texture: *Texture_Image, batch: Batch) -> Source {
    if !texture return .NONE;
    if texture.format == ALPHA_FORMAT && (batch.effect.active || !same_blend(batch.blend, .{})) return .MASK;
    if !texture.framebuffer return .STRAIGHT;
    return ifx texture.format == FLOAT_FORMAT then .PREMULTIPLIED_FLOAT else .PREMULTIPLIED;
}

output_of :: (batch: Batch) -> Output {
    if !batch.output_id return .WINDOW;
    texture := find_texture(batch.output_id, queued = true);
    return ifx texture.format == FLOAT_FORMAT then .FLOAT_TEXTURE else .BYTE_TEXTURE;
}

pipeline_slot :: (batch: Batch, texture: *Texture_Image) -> *VkPipeline {
    using renderer.target;
    key := Pipeline_Key.{
        blend = batch.blend, output = output_of(batch), source = source_of(texture, batch),
        effect = batch.effect.active, depth = batch.depth, instanced = batch.instanced,
        smooth = batch.smooth, opaque = batch.opaque, colored = batch.colored, edges = batch.edges, sampling = batch.sampling
    };
    if batch.smooth key.sampling = .{wrap = batch.sampling.wrap, outside = batch.sampling.outside && batch.sampling.wrap == .MIRROR_CLAMP};
    if !key.sampling.outside key.sampling.wrap = .REPEAT;
    matches :: (candidate: *Pipeline) -> bool #expand {
        return memcmp(*candidate.key, *key, size_of(Pipeline_Key)) == 0;
    }
    if last_pipeline < pipelines.count && matches(*pipelines[last_pipeline]) return *pipelines[last_pipeline].pipeline;
    for * pipelines {
        if !matches(it) continue;
        last_pipeline = it_index;
        return *it.pipeline;
    }
    if !pipelines.data pipelines.allocator = context.default_allocator;
    last_pipeline = pipelines.count;
    added := array_add(*pipelines);
    added.key = key;
    return *added.pipeline;
}

Upload_Places :: struct {
    instances, squares, shader_vertices, shader_copies, constant_inputs, shader_values: VkDeviceSize;
}

prepare_vertices :: (lists: Drawing_Lists) -> Upload_Places, string {
    using renderer;
    using lists;
    if rectangles.count > 0xffffffff / VERTICES_PER_RECTANGLE return .{}, "Too many rectangle vertices for one Vulkan frame.";
    if triangles.count > 0xffffffff / VERTICES_PER_TRIANGLE return .{}, "Too many triangle vertices for one Vulkan frame.";
    if lists.shaders.vertices.count > 0xffffffff || lists.shaders.instances.count > 0xffffffff || lists.shaders.values.count > 0xffffffff return .{}, "Too many shader draws for one Vulkan frame.";

    triangle_offset := rectangles.count * size_of(Rectangle);
    instance_offset := triangle_offset + triangles.count * size_of(Triangle);
    square_offset := instance_offset + instances.count * MESH_BYTES;
    drawn_bytes := square_offset + squares.count * size_of(Square);
    copies_offset := drawn_bytes + lists.shaders.vertices.count * size_of(Shader_Vertex);
    constant_offset := copies_offset + lists.shaders.instances.count * size_of(Shader_Instance);
    value_offset := (constant_offset + size_of(Constant_Inputs) + VALUE_ALIGNMENT - 1) / VALUE_ALIGNMENT * VALUE_ALIGNMENT;
    shaded := lists.shaders.setups.count != 0;
    bytes := ifx shaded then value_offset + lists.shaders.values.count + LARGEST_VALUE_BLOCK else drawn_bytes;
    if bytes > upload.capacity {
        capacity := max(bytes, 2 * upload.capacity);
        destroy_host_buffer(*upload);
        error := create_host_buffer(*upload, capacity, .VERTEX_BUFFER_BIT | .UNIFORM_BUFFER_BIT);
        if error return .{}, error;
    }
    base := cast(*u8) upload.mapped;
    if rectangles.count memcpy(base, rectangles.data, triangle_offset);
    if triangles.count memcpy(base + triangle_offset, triangles.data, instance_offset - triangle_offset);
    if instances.count memcpy(base + instance_offset, instances.data, square_offset - instance_offset);
    if squares.count memcpy(base + square_offset, squares.data, drawn_bytes - square_offset);
    if shaded {
        constants := Constant_Inputs.{};
        memcpy(base + drawn_bytes, lists.shaders.vertices.data, copies_offset - drawn_bytes);
        memcpy(base + copies_offset, lists.shaders.instances.data, constant_offset - copies_offset);
        memcpy(base + constant_offset, *constants, size_of(Constant_Inputs));
        memcpy(base + value_offset, lists.shaders.values.data, lists.shaders.values.count);
    }
    return .{xx instance_offset, xx square_offset, xx drawn_bytes, xx copies_offset, xx constant_offset, xx value_offset}, prepare_shader_sets(batches, xx value_offset);
}

destroy_host_buffer :: (buffer: *Host_Buffer) {
    if buffer.buffer vkDestroyBuffer(renderer.device, buffer.buffer, null);
    if buffer.memory vkFreeMemory(renderer.device, buffer.memory, null);
    buffer.* = .{};
}

create_host_buffer :: (output: *Host_Buffer, capacity: s64, usage: VkBufferUsageFlags) -> string {
    error := create_buffer(output, capacity, usage, .HOST_VISIBLE_BIT | .HOST_COHERENT_BIT);
    if error return error;
    result := vkMapMemory(renderer.device, output.memory, 0, VK_WHOLE_SIZE, 0, *output.mapped);
    if result != .SUCCESS return failure("host buffer memory mapping", result);
    return "";
}

create_buffer :: (output: *Host_Buffer, capacity: s64, usage: VkBufferUsageFlags, flags: VkMemoryPropertyFlags) -> string {
    using renderer;
    info: VkBufferCreateInfo = .{
        sType = .BUFFER_CREATE_INFO, size = xx capacity, usage = usage, sharingMode = .EXCLUSIVE
    };
    result := vkCreateBuffer(device, *info, null, *output.buffer);
    if result != .SUCCESS {
        operation := ifx flags == .DEVICE_LOCAL_BIT then "device buffer creation" else "host buffer creation";
        return creation_failure(operation, result, *output.buffer);
    }

    requirements: VkMemoryRequirements;
    vkGetBufferMemoryRequirements(device, output.buffer, *requirements);
    error := allocate_memory(requirements, flags, *output.memory);
    if error return error;
    result = vkBindBufferMemory(device, output.buffer, output.memory, 0);
    if result != .SUCCESS {
        operation := ifx flags == .DEVICE_LOCAL_BIT then "device buffer memory binding" else "host buffer memory binding";
        return failure(operation, result);
    }
    output.capacity = capacity;
    return "";
}

allocate_memory :: (requirements: VkMemoryRequirements, required: VkMemoryPropertyFlags, output: *VkDeviceMemory) -> string {
    properties: VkPhysicalDeviceMemoryProperties;
    vkGetPhysicalDeviceMemoryProperties(renderer.physical, *properties);
    for i: 0..cast(s64) properties.memoryTypeCount - 1 {
        if !(requirements.memoryTypeBits & (cast(u32) 1 << i)) continue;
        if (properties.memoryTypes[i].propertyFlags & required) != required continue;

        allocation: VkMemoryAllocateInfo = .{
            sType = .MEMORY_ALLOCATE_INFO, allocationSize = requirements.size, memoryTypeIndex = xx i
        };
        result := vkAllocateMemory(renderer.device, *allocation, null, output);
        if result != .SUCCESS return creation_failure("memory allocation", result, output);
        return "";
    }
    return tprint("Vulkan has no compatible memory with flags %.", required);
}

load_shader :: (name: string, set: shader_files.Shader_Set) -> VkShaderModule, string {
    bytes, error := shader_files.load(.VULKAN, name, set);
    if error return null, error;
    defer SDL.SDL_free(bytes.data);
    info: VkShaderModuleCreateInfo = .{sType = .SHADER_MODULE_CREATE_INFO, codeSize = xx bytes.count, pCode = xx bytes.data};
    shader: VkShaderModule;
    result := vkCreateShaderModule(renderer.device, *info, null, *shader);
    if result != .SUCCESS return null, failure(tprint("Vulkan SPIR-V shader creation for %", name), result);
    return shader, "";
}

native_factor :: (factor: renderer_types.BlendFactor) -> VkBlendFactor {
    if #complete factor == {
        case .ZERO;                     return .ZERO;
        case .ONE;                      return .ONE;
        case .SRC_COLOR;                return .SRC_COLOR;
        case .ONE_MINUS_SRC_COLOR;      return .ONE_MINUS_SRC_COLOR;
        case .SRC_ALPHA;                return .SRC_ALPHA;
        case .ONE_MINUS_SRC_ALPHA;      return .ONE_MINUS_SRC_ALPHA;
        case .DST_ALPHA;                return .DST_ALPHA;
        case .ONE_MINUS_DST_ALPHA;      return .ONE_MINUS_DST_ALPHA;
        case .DST_COLOR;                return .DST_COLOR;
        case .ONE_MINUS_DST_COLOR;      return .ONE_MINUS_DST_COLOR;
        case .SRC_ALPHA_SATURATE;       return .SRC_ALPHA_SATURATE;
        case .CONSTANT_COLOR;           return .CONSTANT_COLOR;
        case .ONE_MINUS_CONSTANT_COLOR; return .ONE_MINUS_CONSTANT_COLOR;
        case .CONSTANT_ALPHA;           return .CONSTANT_ALPHA;
        case .ONE_MINUS_CONSTANT_ALPHA; return .ONE_MINUS_CONSTANT_ALPHA;
    }
    return .ONE;
}

native_equation :: (equation: renderer_types.BlendEquation) -> VkBlendOp {
    if #complete equation == {
        case .ADD;              return .ADD;
        case .MIN;              return .MIN;
        case .MAX;              return .MAX;
        case .SUBTRACT;         return .SUBTRACT;
        case .REVERSE_SUBTRACT; return .REVERSE_SUBTRACT;
    }
    return .ADD;
}

blend_attachment :: (rules: Blend) -> VkPipelineColorBlendAttachmentState {
    color, alpha := rules.color, rules.alpha;
    return .{
        blendEnable = VK_TRUE, srcColorBlendFactor = native_factor(color.source),
        dstColorBlendFactor = native_factor(color.destination), colorBlendOp = native_equation(color.equation),
        srcAlphaBlendFactor = native_factor(alpha.source), dstAlphaBlendFactor = native_factor(alpha.destination),
        alphaBlendOp = native_equation(alpha.equation), colorWriteMask = .R_BIT | .G_BIT | .B_BIT | .A_BIT
    };
}

samples_of :: (batch: Batch) -> VkSampleCountFlags {
    return ifx batch.output_id then ._1_BIT else renderer.target.samples;
}

multisampling :: (batch: Batch, every_sample := false) -> VkPipelineMultisampleStateCreateInfo {
    samples := samples_of(batch);
    return .{
        sType = .PIPELINE_MULTISAMPLE_STATE_CREATE_INFO, rasterizationSamples = samples, minSampleShading = 1,
        sampleShadingEnable = ifx every_sample && samples != ._1_BIT && renderer.shades_samples then VK_TRUE else VK_FALSE
    };
}

create_pipeline :: (pipeline: *VkPipeline, batch: Batch, texture: *Texture_Image) -> string {
    using renderer;
    using target;
    textured := texture != null;
    effect := batch.effect.active;
    name := ifx textured then "sprite" else "rectangle";
    if batch.depth name = ifx textured then "mesh" else "triangle";
    vertex_name := ifx batch.instanced then "instances" else name;
    set := shader_files.Shader_Set.DEFAULTS;
    if batch.colored {
        name = "colored_mesh";
        vertex_name = ifx batch.instanced then "colored_instances" else name;
        set = .VERTEX_COLORS;
    }
    vertex, error := load_shader(tprint("%.vert", vertex_name), set);
    if error return error;
    defer vkDestroyShaderModule(device, vertex, null);
    suffix := ifx batch.smooth then ".filtered" else ifx effect then ".effect" else "";
    if effect set = .EFFECTS;
    if batch.smooth && !batch.colored set = .FILTERING;
    fragment, reason := load_shader(tprint("%%.frag", name, suffix), set);
    if reason return reason;
    defer vkDestroyShaderModule(device, fragment, null);

    entry := temp_c_string("main");
    stages: [2] VkPipelineShaderStageCreateInfo = .[
        .{sType = .PIPELINE_SHADER_STAGE_CREATE_INFO, stage = .VERTEX_BIT, module = vertex, pName = entry},
        .{sType = .PIPELINE_SHADER_STAGE_CREATE_INFO, stage = .FRAGMENT_BIT, module = fragment, pName = entry}
    ];
    dimensions: [2] VkSpecializationMapEntry = .[
        .{constantID = 0, offset = offset_of(VkExtent2D, "width"), size = size_of(u32)},
        .{constantID = 1, offset = offset_of(VkExtent2D, "height"), size = size_of(u32)}
    ];
    drawable: VkSpecializationInfo = .{
        mapEntryCount = dimensions.count, pMapEntries = dimensions.data, dataSize = size_of(VkExtent2D), pData = *extent
    };
    if !textured && !batch.output_id && !batch.depth stages[0].pSpecializationInfo = *drawable;
    source := source_of(texture, batch);
    stored_alpha: u32 = ifx source == .NONE then 0 else cast(u32) source - cast(u32) Source.STRAIGHT;
    sampling_constants := u32.[
        stored_alpha, xx batch.sampling.filter, ifx batch.sampling.outside then cast(u32) batch.sampling.wrap + 1 else 0,
        xx batch.sampling.smaller_levels
    ];
    sampling_entries: [sampling_constants.count] VkSpecializationMapEntry;
    for * sampling_entries it.* = .{constantID = xx it_index, offset = xx (it_index * size_of(u32)), size = size_of(u32)};
    texture_reading: VkSpecializationInfo = .{
        mapEntryCount = sampling_entries.count, pMapEntries = sampling_entries.data,
        dataSize = size_of(type_of(sampling_constants)), pData = sampling_constants.data
    };
    if textured stages[1].pSpecializationInfo = *texture_reading;

    bindings: [3] VkVertexInputBindingDescription = .[
        .{stride = size_of(Vertex), inputRate = .VERTEX},
        .{binding = 3, stride = MESH_BYTES, inputRate = .INSTANCE},
        .{}
    ];
    attributes: [8] VkVertexInputAttributeDescription = .[
        .{location = 0, format = .R32G32_SFLOAT, offset = offset_of(Vertex, "position")},
        .{location = 1, format = .R8G8B8A8_UNORM, offset = offset_of(Vertex, "color")},
        .{location = 2, format = .R32G32_SFLOAT, offset = offset_of(Vertex, "texel")},
        .{location = 3, format = .R32G32B32A32_SFLOAT, offset = offset_of(Vertex, "bounds")},
        .{}, .{}, .{}, .{}
    ];
    input: VkPipelineVertexInputStateCreateInfo = .{
        sType = .PIPELINE_VERTEX_INPUT_STATE_CREATE_INFO,
        vertexBindingDescriptionCount = 1, pVertexBindingDescriptions = bindings.data,
        vertexAttributeDescriptionCount = 4, pVertexAttributeDescriptions = attributes.data
    };
    assembly: VkPipelineInputAssemblyStateCreateInfo = .{
        sType = .PIPELINE_INPUT_ASSEMBLY_STATE_CREATE_INFO, topology = .TRIANGLE_LIST
    };
    dynamic_states: [2] VkDynamicState = .[.VIEWPORT, .SCISSOR];
    dynamic: VkPipelineDynamicStateCreateInfo = .{
        sType = .PIPELINE_DYNAMIC_STATE_CREATE_INFO, dynamicStateCount = dynamic_states.count, pDynamicStates = dynamic_states.data
    };
    view: VkPipelineViewportStateCreateInfo = .{
        sType = .PIPELINE_VIEWPORT_STATE_CREATE_INFO, viewportCount = 1, scissorCount = 1
    };
    raster: VkPipelineRasterizationStateCreateInfo = .{
        sType = .PIPELINE_RASTERIZATION_STATE_CREATE_INFO, polygonMode = .FILL, frontFace = .CLOCKWISE, lineWidth = 1
    };
    sampling := multisampling(batch, every_sample = !textured && !batch.depth);
    attachment := blend_attachment(batch.blend);
    blend: VkPipelineColorBlendStateCreateInfo = .{
        sType = .PIPELINE_COLOR_BLEND_STATE_CREATE_INFO, attachmentCount = 1, pAttachments = *attachment
    };
    pipeline_layout := ifx batch.smooth then *target.filtered_layout else *target.layout;
    if !pipeline_layout.* {
        layouts := VkDescriptorSetLayout.[texture_layout, mesh_samplers.layout];
        constants: [2] VkPushConstantRange = .[
            .{stageFlags = .FRAGMENT_BIT, size = EFFECT_BYTES},
            .{stageFlags = .VERTEX_BIT, offset = EFFECT_BYTES, size = MESH_BYTES}
        ];
        layout_info: VkPipelineLayoutCreateInfo = .{
            sType = .PIPELINE_LAYOUT_CREATE_INFO, setLayoutCount = ifx batch.smooth then 2 else 1, pSetLayouts = layouts.data,
            pushConstantRangeCount = constants.count, pPushConstantRanges = constants.data
        };
        result := vkCreatePipelineLayout(device, *layout_info, null, pipeline_layout);
        if result != .SUCCESS return creation_failure("pipeline layout creation", result, pipeline_layout);
    }
    info: VkGraphicsPipelineCreateInfo = .{
        sType = .GRAPHICS_PIPELINE_CREATE_INFO, stageCount = 2, pStages = stages.data,
        pVertexInputState = *input, pInputAssemblyState = *assembly, pViewportState = *view,
        pRasterizationState = *raster, pMultisampleState = *sampling, pColorBlendState = *blend,
        pDynamicState = *dynamic, layout = pipeline_layout.*
    };
    output_passes := ifx batch.output_id then passes_of(find_texture(batch.output_id, queued = true)) else *passes;
    info.renderPass = ifx batch.depth then output_passes.clear_depth else output_passes.clear;
    tests: VkPipelineDepthStencilStateCreateInfo = .{
        sType = .PIPELINE_DEPTH_STENCIL_STATE_CREATE_INFO, depthTestEnable = VK_TRUE,
        depthWriteEnable = VK_TRUE, depthCompareOp = .LESS_OR_EQUAL
    };
    if batch.depth {
        input.vertexAttributeDescriptionCount = 2;
        if textured {
            bindings[0] = .{binding = 2, stride = MESH_VERTEX_BYTES, inputRate = .VERTEX};
            attributes[0] = .{binding = 2, location = 0, format = .R32G32B32_SFLOAT};
            attributes[1] = .{binding = 2, location = 1, format = .R32G32_SFLOAT, offset = size_of([3] float32)};
            if batch.instanced {
                input.vertexBindingDescriptionCount = 2;
                input.vertexAttributeDescriptionCount = 7;
                for i: 0..4 {
                    attributes[2+i] = .{binding = 3, location = xx (2+i), format = .R32G32B32A32_SFLOAT,
                                         offset = xx (i * size_of([4] float32))};
                }
            }
            if batch.colored {
                bindings[input.vertexBindingDescriptionCount] = .{binding = 4, stride = size_of([4] u8), inputRate = .VERTEX};
                attributes[input.vertexAttributeDescriptionCount] = .{
                    binding = 4, location = input.vertexAttributeDescriptionCount, format = .R8G8B8A8_UNORM
                };
                input.vertexBindingDescriptionCount += 1;
                input.vertexAttributeDescriptionCount += 1;
            }
        } else {
            bindings[0] = .{binding = 1, stride = size_of(Vertex_3D), inputRate = .VERTEX};
            attributes[0] = .{binding = 1, location = 0, format = .R32G32B32A32_SFLOAT, offset = offset_of(Vertex_3D, "position")};
            attributes[1] = .{binding = 1, location = 1, format = .R8G8B8A8_UNORM, offset = offset_of(Vertex_3D, "color")};
        }
        raster.cullMode = .BACK_BIT;
        if batch.edges raster.polygonMode = .LINE;
        raster.frontFace = .COUNTER_CLOCKWISE;
        if batch.opaque && same_blend(batch.blend, .{}) attachment.blendEnable = VK_FALSE;
        info.pDepthStencilState = *tests;
    }
    result := vkCreateGraphicsPipelines(device, null, 1, *info, null, pipeline);
    if result != .SUCCESS return creation_failure(tprint("% pipeline creation", vertex_name), result, pipeline);
    return "";
}

begin_commands :: () -> string {
    using renderer;
    result := vkResetCommandBuffer(commands, 0);
    if result != .SUCCESS return failure("command buffer reset", result);
    begin: VkCommandBufferBeginInfo = .{sType = .COMMAND_BUFFER_BEGIN_INFO, flags = .ONE_TIME_SUBMIT_BIT};
    result = vkBeginCommandBuffer(commands, *begin);
    if result != .SUCCESS return failure("begin recording", result);
    return "";
}

submit_commands :: (submit: *VkSubmitInfo) -> string {
    using renderer;
    result := vkEndCommandBuffer(commands);
    if result != .SUCCESS return failure("end recording", result);
    result = vkQueueSubmit(queue, 1, submit, finished);
    track_fence(finished, result);
    if result != .SUCCESS return failure("queue submission", result);
    return "";
}

swapchain_result :: (operation: string, result: VkResult) -> bool, string {
    if result == .SUCCESS return true, "";
    if result != .SUBOPTIMAL_KHR && result != .ERROR_OUT_OF_DATE_KHR {
        return false, failure(operation, result);
    }
    usable := result == .SUBOPTIMAL_KHR;
    renderer.target.status = ifx usable then .SUBOPTIMAL else .OUT_OF_DATE;
    return usable, "";
}

clear_value :: (rgba: [4] u8, premultiplied: bool) -> VkClearValue {
    value: VkClearValue;
    for channel, i: rgba value.color._float32[i] = cast(float32) channel / 255.0;
    if premultiplied {
        for i: 0..2 value.color._float32[i] *= value.color._float32[3];
    }
    return value;
}

clip_area :: (clip: Clip, extent: VkExtent2D) -> VkRect2D {
    if !clip.active return .{extent = extent};
    pixels :: (first: float32, last: float32, size: u32) -> offset: s32, count: u32 {
        start := cast(s32) (first * cast(float32) size + 0.5);
        end := cast(s32) (last * cast(float32) size + 0.5);
        return start, cast(u32) (end - start);
    }
    left, width := pixels(clip.left, clip.right, extent.width);
    top, height := pixels(clip.top, clip.bottom, extent.height);
    return .{.{left, top}, .{width, height}};
}

set_clip :: (clip: Clip) {
    using renderer;
    if same_clip(clip, pass_clip) return;
    pass_clip = clip;
    scissor := clip_area(clip, pass_extent);
    vkCmdSetScissor(commands, 0, 1, *scissor);
}

set_viewport :: (eye: Eye) {
    using renderer;
    pass_eye = eye;
    left, width := part_of_eye(eye, pass_extent.width);
    viewport: VkViewport = .{x = xx left, width = xx width, height = xx pass_extent.height, maxDepth = 1};
    vkCmdSetViewport(commands, 0, 1, *viewport);
}

clear_clip :: (clip: Clip, rgba: [4] u8, color: bool, depth: bool) {
    using renderer;
    area := VkClearRect.{rect = clip_area(clip, pass_extent), layerCount = 1};
    if !area.rect.extent.width || !area.rect.extent.height return;
    clears: [2] VkClearAttachment;
    count: u32;
    if color {
        clears[0] = .{aspectMask = .COLOR_BIT, clearValue = clear_value(rgba, premultiplied = true)};
        count = 1;
    }
    if depth {
        clears[count].aspectMask = .DEPTH_BIT;
        clears[count].clearValue.depthStencil.depth = 1;
        count += 1;
    }
    vkCmdClearAttachments(commands, count, clears.data, 1, *area);
}

begin_pass :: (pass: VkRenderPass, framebuffer: VkFramebuffer, extent: VkExtent2D, rgba: [4] u8, into_texture := false) {
    clear: [2] VkClearValue;
    clear[0] = clear_value(rgba, premultiplied = into_texture || renderer.target.transparent);
    clear[1].depthStencil.depth = 1;
    render: VkRenderPassBeginInfo = .{
        sType = .RENDER_PASS_BEGIN_INFO, renderPass = pass, framebuffer = framebuffer,
        renderArea = .{extent = extent}, clearValueCount = clear.count, pClearValues = clear.data
    };
    if renderer.vertex_stage_reads_pictures pictures_reach_vertex_stage();
    vkCmdBeginRenderPass(renderer.commands, *render, .INLINE);
    renderer.in_pass = true;
    renderer.pass_extent = extent;
    renderer.pass_clip = .{};
    set_viewport(.BOTH);
    scissor: VkRect2D = .{extent = extent};
    vkCmdSetScissor(renderer.commands, 0, 1, *scissor);
}

end_pass :: () {
    if renderer.in_pass vkCmdEndRenderPass(renderer.commands);
    renderer.in_pass = false;
}

draw :: (rgba: [4] u8, lists: Drawing_Lists, native_draws: *s64) -> bool, string, bool {
    using renderer;
    using target;
    places, upload_error := prepare_vertices(lists);
    if upload_error return false, upload_error, false;
    index: u32;
    result := vkAcquireNextImageKHR(device, swapchain, 0xffffffffffffffff, acquired, acquisition, *index);
    track_fence(acquisition, result);
    usable, error := swapchain_result("image acquisition", result);
    if !usable return false, error, false;
    image := *images[index];

    error = begin_commands();
    if error return false, error, false;

    if lists.mesh_draws.count record_mesh_copies();
    vertex_stage_reads_pictures = any_vertex_stage_reads_pictures(lists);
    begin_pass(passes.clear, image.framebuffer, extent, rgba);
    wrote_target:, error = record_batches(image, rgba, lists, places, native_draws);
    end_pass();
    if error return false, error, wrote_target;
    if samples != ._1_BIT resolve_samples(image.handle);
    if readable copy_frame(image.handle);

    wait_stage: VkPipelineStageFlags = .COLOR_ATTACHMENT_OUTPUT_BIT;
    submit: VkSubmitInfo = .{
        sType = .SUBMIT_INFO, waitSemaphoreCount = 1, pWaitSemaphores = *acquired, pWaitDstStageMask = *wait_stage,
        commandBufferCount = 1, pCommandBuffers = *commands, signalSemaphoreCount = 1, pSignalSemaphores = *ready
    };
    error = submit_commands(*submit);
    if error return false, error, false;

    fence_info: VkSwapchainPresentFenceInfoKHR = .{
        sType = .SWAPCHAIN_PRESENT_FENCE_INFO_KHR, swapchainCount = 1, pFences = *presented
    };
    presentation: VkPresentInfoKHR = .{
        sType = .PRESENT_INFO_KHR, pNext = *fence_info, waitSemaphoreCount = 1, pWaitSemaphores = *ready,
        swapchainCount = 1, pSwapchains = *swapchain, pImageIndices = *index
    };
    result = vkQueuePresentKHR(queue, *presentation);
    track_fence(presented, result);
    accepted, reason := swapchain_result("presentation", result);
    if accepted && readable show_frame_copy();
    return accepted, reason, wrote_target;
}

next_frame_copy :: () -> *Texture_Image {
    return *renderer.frame_copies[1 - renderer.shown_copy];
}

show_frame_copy :: () {
    next_frame_copy().initialized = true;
    renderer.shown_copy = 1 - renderer.shown_copy;
}

prepare_frame_copy :: () -> error: string {
    using renderer.target;
    copy := next_frame_copy();
    if copy.image && copy.format == format && copy.extent.width == extent.width && copy.extent.height == extent.height return "";
    destroy_resource(copy);
    copy.format = format;
    copy.extent = .{extent.width, extent.height, 1};
    copy.levels = 1;
    return create_texture_image(copy, .SHOWN);
}

copy_frame :: (window_image: VkImage) {
    using renderer;
    copy := next_frame_copy();
    from, to := image_barrier(window_image), image_barrier(copy.image);
    from.oldLayout, from.newLayout = .PRESENT_SRC_KHR, .TRANSFER_SRC_OPTIMAL;
    from.srcAccessMask, from.dstAccessMask = .COLOR_ATTACHMENT_WRITE_BIT, .TRANSFER_READ_BIT;
    to.newLayout, to.dstAccessMask = .TRANSFER_DST_OPTIMAL, .TRANSFER_WRITE_BIT;
    barriers := VkImageMemoryBarrier.[from, to];
    vkCmdPipelineBarrier(commands, .COLOR_ATTACHMENT_OUTPUT_BIT, .TRANSFER_BIT, 0, 0, null, 0, null, barriers.count, barriers.data);

    whole := VkImageSubresourceLayers.{aspectMask = .COLOR_BIT, layerCount = 1};
    region := VkImageCopy.{srcSubresource = whole, dstSubresource = whole, extent = copy.extent};
    vkCmdCopyImage(commands, window_image, from.newLayout, copy.image, to.newLayout, 1, *region);

    from.oldLayout, from.newLayout = .TRANSFER_SRC_OPTIMAL, .PRESENT_SRC_KHR;
    from.srcAccessMask, from.dstAccessMask = .TRANSFER_READ_BIT, 0;
    to.oldLayout, to.newLayout = .TRANSFER_DST_OPTIMAL, .SHADER_READ_ONLY_OPTIMAL;
    to.srcAccessMask, to.dstAccessMask = .TRANSFER_WRITE_BIT, .SHADER_READ_BIT;
    barriers = VkImageMemoryBarrier.[from, to];
    vkCmdPipelineBarrier(commands, .TRANSFER_BIT, .FRAGMENT_SHADER_BIT, 0, 0, null, 0, null, barriers.count, barriers.data);
}

resolve_samples :: (window_image: VkImage) {
    using renderer;
    from, to := image_barrier(target.sampled_picture.image), image_barrier(window_image);
    from.oldLayout, from.newLayout = .COLOR_ATTACHMENT_OPTIMAL, .TRANSFER_SRC_OPTIMAL;
    from.srcAccessMask, from.dstAccessMask = .COLOR_ATTACHMENT_WRITE_BIT, .TRANSFER_READ_BIT;
    to.newLayout, to.dstAccessMask = .TRANSFER_DST_OPTIMAL, .TRANSFER_WRITE_BIT;
    barriers := VkImageMemoryBarrier.[from, to];
    vkCmdPipelineBarrier(commands, .COLOR_ATTACHMENT_OUTPUT_BIT, .TRANSFER_BIT, 0, 0, null, 0, null, barriers.count, barriers.data);

    whole := VkImageSubresourceLayers.{aspectMask = .COLOR_BIT, layerCount = 1};
    region := VkImageResolve.{srcSubresource = whole, dstSubresource = whole, extent = .{target.extent.width, target.extent.height, 1}};
    vkCmdResolveImage(commands, from.image, from.newLayout, window_image, to.newLayout, 1, *region);

    to.oldLayout, to.newLayout = .TRANSFER_DST_OPTIMAL, .PRESENT_SRC_KHR;
    to.srcAccessMask, to.dstAccessMask = .TRANSFER_WRITE_BIT, .COLOR_ATTACHMENT_WRITE_BIT;
    vkCmdPipelineBarrier(commands, .TRANSFER_BIT, .COLOR_ATTACHMENT_OUTPUT_BIT, 0, 0, null, 0, null, 1, *to);
}

image_barrier :: (image: VkImage) -> VkImageMemoryBarrier {
    return .{
        sType = .IMAGE_MEMORY_BARRIER, image = image,
        srcQueueFamilyIndex = VK_QUEUE_FAMILY_IGNORED, dstQueueFamilyIndex = VK_QUEUE_FAMILY_IGNORED,
        subresourceRange = .{aspectMask = .COLOR_BIT, levelCount = 1, layerCount = 1}
    };
}

Drawing_Lists :: struct {
    rectangles: [] Rectangle;
    triangles: [] Triangle;
    mesh_draws: [] Mesh_Draw;
    instances: [] Mesh_Data;
    squares: [] Square;
    shaders: Shader_Draws;
    batches: [] Batch;
}

Open_Pass :: struct {
    output_id: u64;
    with_depth: bool;
}

open_pass_for :: (batch: Batch, image: *Image, rgba: [4] u8, open: *Open_Pass) {
    if !batch.output_id {
        if open.output_id == 0 && open.with_depth == batch.depth && !batch.clear_depth return;
        end_pass();
        using renderer.target;
        if !batch.depth                  begin_pass(passes.resume, image.framebuffer, extent, rgba);
        else if batch.clear_depth        begin_pass(passes.clear_depth, image.depth_framebuffer, extent, rgba);
        else                             begin_pass(passes.resume_depth, image.depth_framebuffer, extent, rgba);
        open.* = .{0, batch.depth};
        return;
    }
    output := find_texture(batch.output_id, queued = true);
    clears := !batch.count;
    replaces := clears && !batch.clip.active;
    with_depth := batch.depth || (clears && output.depth_framebuffer != null);
    if !replaces && open.output_id == batch.output_id && open.with_depth == with_depth return;
    end_pass();
    passes := passes_of(output);
    pass := ifx replaces then passes.clear else passes.resume;
    if with_depth pass = ifx replaces then passes.clear_depth else passes.resume_depth;
    begin_pass(pass, ifx with_depth then output.depth_framebuffer else output.framebuffer,
               .{output.extent.width, output.extent.height}, batch.clear, into_texture = true);
    output.initialized = true;
    open.* = .{batch.output_id, with_depth};
}

record_batches :: (image: *Image, rgba: [4] u8, lists: Drawing_Lists, places: Upload_Places, native_draws: *s64) -> wrote_target: bool, error: string {
    using renderer;
    using target;
    using lists;
    instance_start, square_start := places.instances, places.squares;
    if rectangles.count {
        offset: VkDeviceSize;
        vkCmdBindVertexBuffers(commands, 0, 1, *upload.buffer, *offset);
    }
    if triangles.count {
        offset: VkDeviceSize = xx (rectangles.count * size_of(Rectangle));
        vkCmdBindVertexBuffers(commands, 1, 1, *upload.buffer, *offset);
    }
    copies_start := places.shader_copies;
    if lists.shaders.setups.count {
        buffers := VkBuffer.[upload.buffer, upload.buffer];
        offsets := VkDeviceSize.[places.shader_vertices, places.constant_inputs];
        vkCmdBindVertexBuffers(commands, SHADER_VERTEX_PLACE, buffers.count, buffers.data, offsets.data);
    }
    first, first_3d, first_shaded: u32;
    next_mesh: s64;
    bound: VkPipeline;
    open := Open_Pass.{};
    wrote_target: bool;
    for *entry, i: batches {
        if i && same_mesh_bindings(entry, lists.shaders) && mesh_draws[next_mesh].slot == mesh_draws[next_mesh - 1].slot {
            setup := lists.shaders.setups[entry.shader_setup - 1];
            bind_shader_values(find_shader(setup.shader_id, queued = true), setup);
            draw_bound_mesh(*mesh_draws[next_mesh], entry);
            next_mesh += 1;
            native_draws.* += 1;
            continue;
        }
        batch := entry.*;
        open_pass_for(batch, image, rgba, *open);
        if batch.output_id wrote_target = true;
        if !batch.count {
            if batch.clip.active clear_clip(batch.clip, batch.clear, color = batch.output_id != 0, depth = open.with_depth);
            continue;
        }
        set_clip(batch.clip);
        if batch.eye != pass_eye set_viewport(batch.eye);
        if batch.shader_setup {
            error := bind_shader(batch, lists.shaders, *bound);
            if error return wrote_target, error;
            if batch.mesh {
                draw_shaded_mesh(batch, mesh_draws[next_mesh], *copies_start);
                next_mesh += 1;
            } else {
                vkCmdDraw(commands, batch.count, 1, first_shaded, 0);
                first_shaded += batch.count;
            }
            native_draws.* += 1;
            continue;
        }
        reuse := batch.mesh && !batch.square && !batch.clear_depth && i > 0 &&
                 memcmp(entry, entry - 1, size_of(Batch)) == 0;
        draw_layout := ifx batch.smooth then filtered_layout else layout;
        if !reuse {
            texture := batch_texture(batch);
            pipeline := pipeline_slot(batch, texture).*;
            if pipeline != bound {
                vkCmdBindPipeline(commands, .GRAPHICS, pipeline);
                bound = pipeline;
            }
            if batch.smooth {
                sets := VkDescriptorSet.[texture.binding, mesh_samplers.sets[mesh_sampler_index(batch.sampling)]];
                vkCmdBindDescriptorSets(commands, .GRAPHICS, draw_layout, 0, sets.count, sets.data, 0, null);
            } else if texture {
                vkCmdBindDescriptorSets(commands, .GRAPHICS, layout, 0, 1, *texture.binding, 0, null);
            }
            if batch.effect.active {
                vkCmdPushConstants(commands, layout, .FRAGMENT_BIT, 0, size_of(batch.effect.parameters), batch.effect.parameters.data);
            }
        }
        if batch.mesh {
            call := *mesh_draws[next_mesh];
            mesh := *renderer.meshes[call.slot];
            if !reuse || call.slot != mesh_draws[next_mesh - 1].slot {
                offset: VkDeviceSize;
                if batch.square {
                    vkCmdBindVertexBuffers(commands, 2, 1, *upload.buffer, *square_start);
                    square_start += size_of(Square);
                } else {
                    vkCmdBindVertexBuffers(commands, 2, 1, *mesh.buffer, *offset);
                }
                vkCmdBindIndexBuffer(commands, mesh.buffer, xx mesh.offsets[renderer_types.MeshBuffer.INDICES], .UINT32);
                if batch.colored {
                    offset = xx mesh.offsets[renderer_types.MeshBuffer.COLOR];
                    vkCmdBindVertexBuffers(commands, 4, 1, *mesh.buffer, *offset);
                }
            }
            next_mesh += 1;
            if batch.instanced {
                remaining := batch.count;
                while remaining {
                    count := min(remaining, INSTANCES_PER_DRAW);
                    vkCmdBindVertexBuffers(commands, 3, 1, *upload.buffer, *instance_start);
                    vkCmdDrawIndexed(commands, call.index_count, count, 0, 0, 0);
                    native_draws.* += 1;
                    instance_start += cast(VkDeviceSize) (count * MESH_BYTES);
                    remaining -= count;
                }
                continue;
            }
            vkCmdPushConstants(commands, draw_layout, .VERTEX_BIT, EFFECT_BYTES, MESH_BYTES, *call.data);
            vkCmdDrawIndexed(commands, call.index_count, 1, 0, 0, 0);
        } else if batch.depth {
            count := batch.count * VERTICES_PER_TRIANGLE;
            vkCmdDraw(commands, count, 1, first_3d, 0);
            first_3d += count;
        } else {
            count := batch.count * VERTICES_PER_RECTANGLE;
            vkCmdDraw(commands, count, 1, first, 0);
            first += count;
        }
        native_draws.* += 1;
    }
    return wrote_target, "";
}

find_resource :: inline (resources: [] $Resource, id: u64, queued := false) -> *Resource {
    if !id || renderer.retiring return null;
    for *resource: resources {
        key := ifx queued then resource.queued_id else resource.id;
        if key == id return resource;
    }
    return null;
}

find_mesh :: inline (id: u64) -> *Mesh_Buffer, slot: s64 {
    if renderer.retiring return null, 0;
    candidate := slot_in_upload_order(renderer.meshes, renderer.last_mesh, id);
    if candidate >= 0 return *renderer.meshes[candidate], candidate;
    slot := table_find_pointer(*renderer.mesh_slots, id);
    if !slot return null, 0;
    renderer.last_mesh = slot.*;
    return *renderer.meshes[slot.*], slot.*;
}

prepare_mesh :: (window: *SDL.SDL_Window, drawable_width: s32, drawable_height: s32, facts: Mesh_Facts) -> *Mesh_Buffer, string {
    error := prepare_resource(window, drawable_width, drawable_height);
    if error return null, error;
    mesh := resource_slot(*renderer.meshes);
    mesh.facts = facts;
    error = create_mesh_storage(mesh, STAGE_MESHES && !facts.dynamic);
    if !error return mesh, "";
    if renderer.retiring return null, shutdown_after_error(error);
    destroy_resource(mesh);
    return null, error;
}

create_mesh_storage :: (mesh: *Mesh_Buffer, local := false) -> error: string {
    using mesh.facts;
    bytes := vertex_count * MESH_VERTEX_BYTES;
    for SEPARATE_ARRAYS {
        mesh.offsets[it] = bytes;
        bytes += stored_bytes(it, array_bytes[it]);
    }
    mesh.offsets[renderer_types.MeshBuffer.INDICES] = bytes;
    bytes += index_count * size_of(u32);
    if local {
        error := create_local_mesh(*mesh.storage, bytes);
        if !error || renderer.retiring return error;
        destroy_host_buffer(*mesh.storage);
    }
    return create_host_buffer(*mesh.storage, bytes, .VERTEX_BUFFER_BIT | .INDEX_BUFFER_BIT);
}

write_array :: (mesh: *Mesh_Buffer, buffer: renderer_types.MeshBuffer, offset: s64, data: [] u8) {
    if !data.count return;
    place := cast(*u8) mesh.mapped + mesh.offsets[buffer] + stored_bytes(buffer, offset);
    put_array(place, buffer, data);
}

number_mesh :: (mesh: *Mesh_Buffer) -> id: u64 {
    mesh.id = renderer_types.take_ids();
    place_mesh(mesh);
    return mesh.id;
}

place_mesh :: (mesh: *Mesh_Buffer) {
    if !renderer.mesh_slots.allocator.proc renderer.mesh_slots.allocator = context.default_allocator;
    table_set(*renderer.mesh_slots, mesh.id, mesh - renderer.meshes.data);
}

writable_copy :: (id: u64) -> *Mesh_Buffer, error: string {
    error := check_allocation_limit();
    if error return null, error;
    copy := resource_slot(*renderer.meshes);
    queued := find_mesh(id);
    error = create_host_buffer(*copy.storage, queued.capacity, .VERTEX_BUFFER_BIT | .INDEX_BUFFER_BIT | .TRANSFER_DST_BIT);
    if error {
        if !renderer.retiring destroy_resource(copy);
        return null, error;
    }
    if queued.mapped memcpy(copy.mapped, queued.mapped, queued.capacity);
    else {
        error = read_mesh(queued, copy);
        if error {
            renderer.retiring = true;
            return null, error;
        }
    }
    copy.offsets = queued.offsets;
    copy.facts = queued.facts;
    copy.id = id;
    release_resource(queued);
    place_mesh(copy);
    return copy, "";
}

find_texture :: inline (id: u64, queued := false) -> *Texture_Image {
    return find_resource(renderer.textures, id, queued);
}

batch_texture :: (batch: Batch) -> *Texture_Image {
    if batch.mesh && !batch.texture_id return *renderer.solid_texture;
    return find_texture(batch.texture_id, queued = true);
}

prepare_solid_texture :: () -> string {
    return prepare_single_color(*renderer.solid_texture, .[255, 255, 255, 255]);
}

prepare_black_cube :: () -> string {
    renderer.black_cube.layers = CUBE_LAYERS;
    return prepare_single_color(*renderer.black_cube, .[0, 0, 0, 255]);
}

prepare_single_color :: (texture: *Texture_Image, color: [4] u8) -> string {
    error := check_allocation_limit();
    if error return error;
    texture.extent = .{1, 1, 1};
    texture.levels = 1;
    pixels: [CUBE_LAYERS] [4] u8;
    for * pixels it.* = color;
    error = create_texture_image(texture, .SHOWN);
    if !error error = transfer_texture(texture, .UPLOAD, .{texture.layers * size_of([4] u8), xx pixels.data}, size_of([4] u8));
    if !error return recycle_commands();
    if !renderer.retiring destroy_resource(texture);
    return error;
}

prepare_resource :: (window: *SDL.SDL_Window, drawable_width: s32, drawable_height: s32) -> string {
    error := prepare_device(window, drawable_width, drawable_height);
    return ifx error then error else check_allocation_limit();
}

prepare_device :: (window: *SDL.SDL_Window, drawable_width: s32, drawable_height: s32) -> string {
    if renderer.retiring {
        reason := shutdown();
        if reason return reason;
    }
    error: string;
    if renderer.device == null {
        error = initialize(window, .{xx drawable_width, xx drawable_height});
    } else {
        error = recycle_commands();
    }
    return ifx error then shutdown_after_error(error) else "";
}

check_allocation_limit :: () -> string {
    properties: VkPhysicalDeviceProperties;
    vkGetPhysicalDeviceProperties(renderer.physical, *properties);
    VERTEX_STAGING_AND_DEPTH_ALLOCATIONS :: 3 + cast(s64) STAGE_MESHES;
    limit := cast(s64) properties.limits.maxMemoryAllocationCount - VERTEX_STAGING_AND_DEPTH_ALLOCATIONS;
    occupied: s64;
    for VkImage.[renderer.solid_texture.image, renderer.black_cube.image, renderer.target.sampled_picture.image] if it occupied += 1;
    if occupied + renderer.textures.count + renderer.meshes.count < limit return "";
    for *texture: renderer.textures if texture.image occupied += 1;
    for *mesh: renderer.meshes if mesh.storage.buffer occupied += 1;
    if occupied >= limit {
        return "Vulkan memory allocation limit reached. Release unused textures or meshes.";
    }
    return "";
}

resource_slot :: (resources: *[..] $Resource) -> *Resource {
    for *resource: resources.* if !resource.id && !resource.queued_id return resource;
    if !resources.data resources.allocator = context.default_allocator;
    return array_add(resources);
}

allocate_texture :: (window: *SDL.SDL_Window, drawable_width: s32, drawable_height: s32,
                     width: s32, height: s32, pixels: [] u8, pitch: s64, supplied_levels: s32 = 1,
                     format := PixelFormat.UNCOMPRESSED_R8G8B8A8, layers: u32 = 1, reserved_id: u64 = 0) -> u64, string {
    error := prepare_resource(window, drawable_width, drawable_height);
    if error return 0, error;

    texture := resource_slot(*renderer.textures);
    texture.pixel_format = format;
    texture.format = native_format(format);
    texture.layers = layers;
    texture.extent = .{xx width, xx height, 1};
    texture.levels = xx supplied_levels;
    error = create_texture_image(texture, ifx pixels.count then .SHOWN else .DRAWN_INTO);
    if !error && pixels.count error = transfer_texture(texture, .UPLOAD, pixels, pitch, supplied_levels);
    if error {
        if renderer.retiring return 0, shutdown_after_error(error);
        destroy_resource(texture);
        return 0, error;
    }
    texture.id = ifx reserved_id then reserved_id else renderer_types.take_ids(ifx pixels.count then 1 else 2);
    texture.picture_id = texture.id;
    texture.initialized = pixels.count != 0;
    texture.opaque = pixels.count && all_opaque(pixels, format);
    return texture.id, "";
}

read_picture :: (texture: *Texture_Image, pixels: [] u8) -> bool, string {
    error := recycle_commands();
    if error return false, shutdown_after_error(error);
    error = transfer_texture(texture, .READBACK, pixels, 0);
    if error {
        if renderer.retiring return false, shutdown_after_error(error);
        return false, error;
    }
    error = recycle_commands(pixels);
    if error return false, shutdown_after_error(error);
    return true, "";
}

change_in_place :: (texture: *Texture_Image, area: Pixel_Area, pixels: [] u8) -> string {
    using renderer;
    defer if !pending_count destroy_host_buffer(*staging);
    error := create_host_buffer(*staging, pixels.count, .TRANSFER_SRC_BIT);
    if error return error;
    memcpy(staging.mapped, pixels.data, pixels.count);
    copy := VkBufferImageCopy.{
        imageOffset = .{x = area.x, y = area.y}, imageExtent = .{xx area.width, xx area.height, 1},
        imageSubresource = .{aspectMask = .COLOR_BIT, layerCount = 1}
    };
    error = copy_levels(texture, .UPLOAD, VkBufferImageCopy.[copy]);
    if !error {
        texture.initialized = true;
        texture.opaque &= all_opaque(pixels, texture.pixel_format);
    }
    return error;
}

change_a_copy :: (texture: *Texture_Image, area: Pixel_Area, pixels: [] u8) -> string {
    picture, error := read_levels(texture, texture.levels);
    if error return error;
    defer free(picture.data);
    pixel := pixel_bytes(texture);
    row, changed_row := cast(s64) texture.extent.width * pixel, cast(s64) area.width * pixel;
    for y: 0..cast(s64) area.height - 1 {
        memcpy(picture.data + (area.y + y) * row + area.x * pixel, pixels.data + y * changed_row, changed_row);
    }
    return replace_picture(texture, picture, xx texture.levels, mipmaps = false);
}

read_levels :: (texture: *Texture_Image, levels: u32) -> pixels: [] u8, error: string {
    copies: [MAX_MIP_LEVELS] VkBufferImageCopy;
    bytes := texture_copies(texture, levels, copies.data);
    pixels: [] u8 = .{bytes, alloc(bytes)};
    if !pixels.data return .{}, "Could not allocate memory for the texture pixels.";
    error := transfer_texture(texture, .READBACK, pixels, 0, xx levels);
    if !error error = recycle_commands(pixels);
    if error {
        free(pixels.data);
        return .{}, error;
    }
    return pixels, "";
}

replace_picture :: (texture: *Texture_Image, pixels: [] u8, supplied_levels: s32, mipmaps: bool) -> string {
    error := check_allocation_limit();
    if error return error;
    id := texture.id;
    extent := texture.extent;
    format, pixel_format := texture.format, texture.pixel_format;
    sampling := texture.sampling;
    pitch := cast(s64) extent.width * pixel_bytes(texture);
    renderable := texture.framebuffer != null;
    replacement := resource_slot(*renderer.textures);
    replacement.format = format;
    replacement.pixel_format = pixel_format;
    replacement.sampling = sampling;
    replacement.extent = extent;
    replacement.levels = ifx mipmaps then mip_level_count(extent.width, extent.height) else xx supplied_levels;
    error = create_texture_image(replacement, ifx renderable then .DRAWN_INTO else .SHOWN);
    depth := ifx renderable then find_texture(renderer_types.depth_id(id));
    if !error && depth error = attach_depth(replacement, depth);
    if !error error = transfer_texture(replacement, .UPLOAD, pixels, pitch, supplied_levels);
    if error {
        if !renderer.retiring destroy_resource(replacement);
        return error;
    }
    previous := find_texture(id);
    if renderable {
        replacement.picture_id = id;
        replacement.queued_id = previous.queued_id;
        previous.queued_id = 0;
    } else {
        replacement.picture_id = renderer_types.take_ids();
    }
    release_resource(previous);
    replacement.id = id;
    replacement.initialized = true;
    replacement.opaque = !renderable && all_opaque(pixels, pixel_format);
    return "";
}

texture_bytes :: (texture: *Texture_Image) -> s64 {
    first_level: VkBufferImageCopy;
    return texture_copies(texture, 1, *first_level);
}

release_resource :: (resource: *$Resource) -> bool {
    if !resource return false;
    resource.id = 0;
    if !resource.queued_id retire_resource(resource);
    return true;
}

discard_queue :: (resources: [] $Resource) {
    for *resource: resources if resource.queued_id unqueue_resource(resource);
}

unqueue_resource :: (resource: *$Resource) {
    resource.queued_id = 0;
    if !resource.id retire_resource(resource);
}

retire_resource :: (resource: *$Resource) {
    if renderer.pending_count renderer.pending_releases = true;
    else destroy_resource(resource);
}

destroy_resource :: (mesh: *Mesh_Buffer) {
    if mesh.buffer && !mesh.mapped discard_mesh_copy(mesh.buffer);
    destroy_host_buffer(*mesh.storage);
    mesh.* = .{};
}

destroy_resource :: (texture: *Texture_Image) {
    if !texture.image return;
    vkDestroyFramebuffer(renderer.device, texture.framebuffer, null);
    vkDestroyFramebuffer(renderer.device, texture.depth_framebuffer, null);
    vkDestroyImageView(renderer.device, texture.drawn_level, null);
    vkDestroyDescriptorPool(renderer.device, texture.descriptors, null);
    destroy_device_image(*texture.storage);
    texture.* = .{};
}

destroy_device_image :: (storage: *Device_Image) {
    vkDestroyImageView(renderer.device, storage.view, null);
    vkDestroyImage(renderer.device, storage.image, null);
    vkFreeMemory(renderer.device, storage.memory, null);
}

create_device_image :: (storage: *Device_Image, info: *VkImageCreateInfo, aspect: VkImageAspectFlags) -> string {
    using renderer;
    result := vkCreateImage(device, info, null, *storage.image);
    if result != .SUCCESS return creation_failure("image creation", result, *storage.image);
    requirements: VkMemoryRequirements;
    vkGetImageMemoryRequirements(device, storage.image, *requirements);
    error := allocate_memory(requirements, .DEVICE_LOCAL_BIT, *storage.memory);
    if error return error;
    result = vkBindImageMemory(device, storage.image, storage.memory, 0);
    if result != .SUCCESS return failure("image memory binding", result);
    return create_view(storage.image, info, aspect, *storage.view);
}

create_view :: (image: VkImage, info: *VkImageCreateInfo, aspect: VkImageAspectFlags, output: *VkImageView) -> string {
    view_info: VkImageViewCreateInfo = .{
        sType = .IMAGE_VIEW_CREATE_INFO, image = image, viewType = ifx info.arrayLayers == CUBE_LAYERS then .CUBE else ._2D, format = info.format,
        subresourceRange = .{aspectMask = aspect, levelCount = info.mipLevels, layerCount = info.arrayLayers}
    };
    if info.format == ALPHA_FORMAT view_info.components = .{.ONE, .ONE, .ONE, .R};
    result := vkCreateImageView(renderer.device, *view_info, null, output);
    if result != .SUCCESS return creation_failure("image view creation", result, output);
    return "";
}

passes_of :: (texture: *Texture_Image) -> *Passes {
    return ifx texture.format == FLOAT_FORMAT then *renderer.float_passes else *renderer.byte_passes;
}

pixel_bytes :: (texture: *Texture_Image) -> s64 {
    return renderer_types.block_of(texture.pixel_format).bytes;
}

native_format :: (format: PixelFormat) -> VkFormat {
    if format == {
        case .UNCOMPRESSED_R8G8B8A8;     return .R8G8B8A8_UNORM;
        case .UNCOMPRESSED_GRAYSCALE;    return ALPHA_FORMAT;
        case .UNCOMPRESSED_R16G16B16A16; return FLOAT_FORMAT;
        case .COMPRESSED_DXT1_RGB;       return .BC1_RGB_UNORM_BLOCK;
        case .COMPRESSED_DXT1_RGBA;      return .BC1_RGBA_UNORM_BLOCK;
        case .COMPRESSED_DXT3_RGBA;      return .BC2_UNORM_BLOCK;
        case .COMPRESSED_DXT5_RGBA;      return .BC3_UNORM_BLOCK;
        case .COMPRESSED_ETC1_RGB;       #through;
        case .COMPRESSED_ETC2_RGB;       return .ETC2_R8G8B8_UNORM_BLOCK;
        case .COMPRESSED_ETC2_EAC_RGBA;  return .ETC2_R8G8B8A8_UNORM_BLOCK;
        case .COMPRESSED_ASTC_4x4_RGBA;  return .ASTC_4x4_UNORM_BLOCK;
        case .COMPRESSED_ASTC_8x8_RGBA;  return .ASTC_8x8_UNORM_BLOCK;
    }
    return .UNDEFINED;
}

create_target_depth :: (render_target_id: u64) -> error: string {
    depth := resource_slot(*renderer.textures);
    target := find_texture(render_target_id);
    depth.format = renderer.depth_format;
    depth.extent = target.extent;
    depth.levels = 1;
    error := create_texture_image(depth, .DEPTH);
    if !error error = attach_depth(target, depth);
    if !error error = fill_depth(depth);
    if error {
        if renderer.retiring return error;
        vkDestroyFramebuffer(renderer.device, target.depth_framebuffer, null);
        target.depth_framebuffer = null;
        destroy_resource(depth);
        return error;
    }
    depth.id = renderer_types.depth_id(render_target_id);
    depth.picture_id = depth.id;
    if target.queued_id depth.queued_id = depth.id;
    depth.initialized = true;
    return "";
}

attach_depth :: (target: *Texture_Image, depth: *Texture_Image) -> error: string {
    passes := passes_of(target);
    if !passes.resume_depth {
        error := create_depth_passes(passes, target.format, into_texture = true);
        if error return error;
    }
    color := ifx target.drawn_level then target.drawn_level else target.view;
    return create_framebuffer(passes.clear_depth, color, .{target.extent.width, target.extent.height},
                              *target.depth_framebuffer, depth.view);
}

fill_depth :: (depth: *Texture_Image) -> error: string {
    using renderer;
    error := begin_commands();
    if error return error;
    barrier := image_barrier(depth.image);
    barrier.subresourceRange.aspectMask = .DEPTH_BIT;
    barrier.newLayout = .TRANSFER_DST_OPTIMAL;
    barrier.dstAccessMask = .TRANSFER_WRITE_BIT;
    vkCmdPipelineBarrier(commands, .TOP_OF_PIPE_BIT, .TRANSFER_BIT, 0, 0, null, 0, null, 1, *barrier);
    farthest := VkClearDepthStencilValue.{depth = 1};
    vkCmdClearDepthStencilImage(commands, depth.image, barrier.newLayout, *farthest, 1, *barrier.subresourceRange);
    barrier.oldLayout, barrier.newLayout = .TRANSFER_DST_OPTIMAL, .SHADER_READ_ONLY_OPTIMAL;
    barrier.srcAccessMask, barrier.dstAccessMask = .TRANSFER_WRITE_BIT, .SHADER_READ_BIT;
    vkCmdPipelineBarrier(commands, .TRANSFER_BIT, .FRAGMENT_SHADER_BIT, 0, 0, null, 0, null, 1, *barrier);
    submit: VkSubmitInfo = .{sType = .SUBMIT_INFO, commandBufferCount = 1, pCommandBuffers = *commands};
    return submit_commands(*submit);
}

Picture_Use :: enum { SHOWN; DRAWN_INTO; DEPTH; }

create_texture_image :: (texture: *Texture_Image, use: Picture_Use) -> string {
    using renderer;
    aspect: VkImageAspectFlags = ifx use == .DEPTH then .DEPTH_BIT else .COLOR_BIT;
    info: VkImageCreateInfo = .{
        sType = .IMAGE_CREATE_INFO, imageType = ._2D, format = texture.format, extent = texture.extent,
        mipLevels = texture.levels, arrayLayers = texture.layers, samples = ._1_BIT, tiling = .OPTIMAL,
        usage = .TRANSFER_DST_BIT | .SAMPLED_BIT, sharingMode = .EXCLUSIVE
    };
    if texture.layers == CUBE_LAYERS info.flags = .CUBE_COMPATIBLE_BIT;
    info.usage |= ifx use == .DEPTH then .DEPTH_STENCIL_ATTACHMENT_BIT else .TRANSFER_SRC_BIT;
    if use == .DRAWN_INTO {
        info.usage |= .COLOR_ATTACHMENT_BIT;
        properties: VkPhysicalDeviceProperties;
        vkGetPhysicalDeviceProperties(physical, *properties);
        limits := *properties.limits;
        if info.extent.width > min(limits.maxFramebufferWidth, limits.maxViewportDimensions[0]) ||
            info.extent.height > min(limits.maxFramebufferHeight, limits.maxViewportDimensions[1]) {
            return "Render target exceeds Vulkan framebuffer or viewport limits.";
        }
    }
    limits: VkImageFormatProperties;
    result := vkGetPhysicalDeviceImageFormatProperties(physical, info.format, info.imageType, info.tiling, info.usage, info.flags, *limits);
    if result != .SUCCESS return failure("texture support query", result);
    if info.extent.width > limits.maxExtent.width || info.extent.height > limits.maxExtent.height ||
        info.mipLevels > limits.maxMipLevels || info.arrayLayers > limits.maxArrayLayers return "The texture dimensions or mip levels exceed Vulkan device limits.";
    copies: [MAX_MIP_LEVELS] VkBufferImageCopy;
    bytes := texture_copies(texture, texture.levels, copies.data);
    if bytes == 0 || cast(u64) bytes > limits.maxResourceSize return "The texture storage exceeds Vulkan device limits.";

    error := create_device_image(*texture.storage, *info, aspect);
    if error return error;

    if texture.layers == CUBE_LAYERS return "";
    if use == .DRAWN_INTO {
        passes := passes_of(texture);
        if !passes.resume {
            error = create_passes(passes, info.format, into_texture = true);
            if error return error;
        }
        output := texture.view;
        if texture.levels > 1 {
            info.mipLevels = 1;
            error = create_view(texture.image, *info, .COLOR_BIT, *texture.drawn_level);
            if error return error;
            output = texture.drawn_level;
        }
        error = create_framebuffer(passes.clear, output, .{info.extent.width, info.extent.height}, *texture.framebuffer);
        if error return error;
    }

    size: VkDescriptorPoolSize = .{type = .SAMPLED_IMAGE, descriptorCount = 1};
    pool_info: VkDescriptorPoolCreateInfo = .{
        sType = .DESCRIPTOR_POOL_CREATE_INFO, maxSets = 1, poolSizeCount = 1, pPoolSizes = *size
    };
    result = vkCreateDescriptorPool(device, *pool_info, null, *texture.descriptors);
    if result != .SUCCESS return creation_failure("texture descriptor pool creation", result, *texture.descriptors);
    allocation: VkDescriptorSetAllocateInfo = .{
        sType = .DESCRIPTOR_SET_ALLOCATE_INFO, descriptorPool = texture.descriptors,
        descriptorSetCount = 1, pSetLayouts = *texture_layout
    };
    result = vkAllocateDescriptorSets(device, *allocation, *texture.binding);
    if result != .SUCCESS return failure("texture descriptor allocation", result);
    image: VkDescriptorImageInfo = .{imageView = texture.view, imageLayout = .SHADER_READ_ONLY_OPTIMAL};
    descriptor: VkWriteDescriptorSet = .{
        sType = .WRITE_DESCRIPTOR_SET, dstSet = texture.binding, descriptorCount = 1,
        descriptorType = .SAMPLED_IMAGE, pImageInfo = *image
    };
    vkUpdateDescriptorSets(device, 1, *descriptor, 0, null);
    return "";
}

Transfer :: enum { UPLOAD; READBACK; }

transfer_texture :: (texture: *Texture_Image, direction: Transfer, pixels: [] u8, pitch: s64, supplied_levels: s32 = 1) -> string {
    using renderer;
    uploading := direction == .UPLOAD;
    usage: VkBufferUsageFlags = ifx uploading then .TRANSFER_SRC_BIT else .TRANSFER_DST_BIT;
    levels := ifx uploading then texture.levels else xx supplied_levels;
    copies: [MAX_MIP_LEVELS] VkBufferImageCopy;
    bytes := texture_copies(texture, levels, copies.data);
    defer if !pending_count destroy_host_buffer(*staging);
    error := create_host_buffer(*staging, bytes, usage);
    if error return error;
    has_blocks := renderer_types.block_of(texture.pixel_format).edge > 1;
    if uploading && (supplied_levels > 1 || has_blocks || texture.layers == CUBE_LAYERS) {
        memcpy(staging.mapped, pixels.data, bytes);
    } else if uploading {
        row := cast(s64) texture.extent.width * pixel_bytes(texture);
        for y: 0..cast(s64) texture.extent.height - 1 {
            memcpy(cast(*u8) staging.mapped + y * row, pixels.data + y * pitch, row);
        }
        for level: 1..levels - 1 {
            if texture.format == FLOAT_FORMAT {
                build_float_mip_level(staging.mapped, copies[level - 1], copies[level]);
                continue;
            }
            channels := pixel_bytes(texture);
            build_mip_level(packed_level(staging.mapped, copies[level - 1], channels), packed_level(staging.mapped, copies[level], channels), channels);
        }
    }
    return copy_levels(texture, direction, array_view(copies, 0, levels));
}

copy_levels :: (texture: *Texture_Image, direction: Transfer, copies: [] VkBufferImageCopy) -> string {
    using renderer;
    error := begin_commands();
    if error return error;
    barrier := image_barrier(texture.image);
    barrier.subresourceRange.levelCount = xx copies.count;
    barrier.subresourceRange.layerCount = texture.layers;
    earlier_use: VkPipelineStageFlags = .TOP_OF_PIPE_BIT;
    if texture.initialized {
        earlier_use = .FRAGMENT_SHADER_BIT | .COLOR_ATTACHMENT_OUTPUT_BIT;
        barrier.oldLayout = .SHADER_READ_ONLY_OPTIMAL;
        barrier.srcAccessMask = .SHADER_READ_BIT | .COLOR_ATTACHMENT_WRITE_BIT;
    }
    if direction == .UPLOAD {
        barrier.newLayout = .TRANSFER_DST_OPTIMAL;
        barrier.dstAccessMask = .TRANSFER_WRITE_BIT;
        vkCmdPipelineBarrier(commands, earlier_use, .TRANSFER_BIT, 0, 0, null, 0, null, 1, *barrier);
        vkCmdCopyBufferToImage(commands, staging.buffer, texture.image, barrier.newLayout, xx copies.count, copies.data);
    } else {
        barrier.newLayout = .TRANSFER_SRC_OPTIMAL;
        barrier.dstAccessMask = .TRANSFER_READ_BIT;
        vkCmdPipelineBarrier(commands, earlier_use, .TRANSFER_BIT, 0, 0, null, 0, null, 1, *barrier);
        vkCmdCopyImageToBuffer(commands, texture.image, barrier.newLayout, staging.buffer, xx copies.count, copies.data);
        host: VkMemoryBarrier = .{
            sType = .MEMORY_BARRIER, srcAccessMask = .TRANSFER_WRITE_BIT, dstAccessMask = .HOST_READ_BIT
        };
        vkCmdPipelineBarrier(commands, .TRANSFER_BIT, .HOST_BIT, 0, 1, *host, 0, null, 0, null);
    }
    barrier.oldLayout = barrier.newLayout;
    barrier.newLayout = .SHADER_READ_ONLY_OPTIMAL;
    barrier.srcAccessMask = barrier.dstAccessMask;
    barrier.dstAccessMask = .SHADER_READ_BIT;
    vkCmdPipelineBarrier(commands, .TRANSFER_BIT, .FRAGMENT_SHADER_BIT, 0, 0, null, 0, null, 1, *barrier);

    submit: VkSubmitInfo = .{sType = .SUBMIT_INFO, commandBufferCount = 1, pCommandBuffers = *commands};
    return submit_commands(*submit);
}
