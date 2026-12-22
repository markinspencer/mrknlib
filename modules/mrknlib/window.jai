open_window :: (title: string, width: s32, height: s32) -> bool, string {
    if window.handle != null return false, "Close the current window before opening another.";
    if width <= 0 || height <= 0 return false, "Window width and height must be positive.";
    for byte: title if byte == 0 return false, "Window title cannot contain a null byte.";

    SDL_SetMainReady();
    if SDL_WasInit(.VIDEO) return false, "Close the existing SDL video session before opening a window.";
    if !SDL_Init(.VIDEO) return startup_error("Could not initialize SDL video");

    flags: SDL_WindowFlags = .RESIZABLE | .HIGH_PIXEL_DENSITY;
    #if !D3D12 flags |= .VULKAN;
    window.handle = SDL_CreateWindow(temp_c_string(title), width, height, flags);
    if window.handle == null {
        #if D3D12 return startup_error("Could not create a Direct3D 12 window");
        else return startup_error("Could not create a Vulkan window");
    }

    return true, "";
}

#load "input.jai";

key_state :: (key: Key) -> Button_State {
    code := cast(u32) key;
    if code >= input.keys.count return .{};
    return input.keys[code];
}

mouse_button_state :: (button: Mouse_Button) -> Button_State {
    code := cast(u8) button;
    if code >= input.buttons.count return .{};
    return input.buttons[code];
}

pointer_position :: () -> float32, float32 {
    return input.x, input.y;
}

#scope_file

Input_State :: struct {
    keys: [SDL_SCANCODE_COUNT] Button_State;
    buttons: [SDL_BUTTON_X2 + 1] Button_State;
    x, y: float32;
}

input: Input_State;

clear_edges :: (states: [] Button_State) {
    for *state: states {
        state.pressed = false;
        state.released = false;
        state.press_count = 0;
    }
}

record_input_event :: (event: *SDL_Event, id: SDL_WindowID) {
    if event.type == SDL_EVENT_KEY_DOWN || event.type == SDL_EVENT_KEY_UP {
        if event.key.windowID != id || event.key.repeat return;
        code := cast(u32) event.key.scancode;
        if code < input.keys.count set_held(*input.keys[code], event.type == SDL_EVENT_KEY_DOWN);
    } else if event.type == SDL_EVENT_MOUSE_BUTTON_DOWN || event.type == SDL_EVENT_MOUSE_BUTTON_UP {
        if event.button.windowID != id return;
        code := event.button.button;
        if code < input.buttons.count set_held(*input.buttons[code], event.type == SDL_EVENT_MOUSE_BUTTON_DOWN);
        input.x = event.button.x;
        input.y = event.button.y;
    } else if event.type == SDL_EVENT_MOUSE_MOTION && event.motion.windowID == id {
        input.x = event.motion.x;
        input.y = event.motion.y;
    } else if event.type == SDL_EVENT_WINDOW_FOCUS_LOST && event.window.windowID == id {
        for *state: input.keys set_held(state, false);
        for *state: input.buttons set_held(state, false);
    }
}

set_held :: (state: *Button_State, down: bool) {
    if state.held == down return;
    state.held = down;
    if down {
        state.pressed = true;
        state.press_count += 1;
    } else {
        state.released = true;
    }
}

#scope_export

poll_events :: () {
    if window.handle == null return;

    clear_edges(input.keys);
    clear_edges(input.buttons);
    id := SDL_GetWindowID(window.handle);
    event: SDL_Event;
    while SDL_PollEvent(*event) {
        if event.type == SDL_EVENT_QUIT ||
            (event.type == SDL_EVENT_WINDOW_CLOSE_REQUESTED && event.window.windowID == id) {
            window.close_requested = true;
        } else {
            record_input_event(*event, id);
        }
    }
}

window_should_close :: () -> bool {
    return window.handle == null || window.close_requested;
}

window_size :: () -> s32, s32 {
    width, height: s32;
    if window.handle == null || !SDL_GetWindowSize(window.handle, *width, *height) return 0, 0;
    return width, height;
}

drawable_size :: () -> s32, s32 {
    if window.handle == null || SDL_GetWindowFlags(window.handle) & .MINIMIZED return 0, 0;

    width, height: s32;
    if !SDL_GetWindowSizeInPixels(window.handle, *width, *height) return 0, 0;
    return width, height;
}

Texture :: struct {
    id: u64;
    width, height: s32;
}

create_texture :: (width: s32, height: s32, pixels: [] u8, stride: s64 = 0) -> Texture, string {
    if window.handle == null return .{}, "Open a window before creating a texture.";
    drawable_width, drawable_height := drawable_size();
    window.stop_renderer = backend.shutdown;
    id, error := backend.create_texture(window.handle, drawable_width, drawable_height, width, height, pixels, stride);
    if error return .{}, error;
    return .{id, width, height}, "";
}

load_texture :: (path: string) -> Texture, string {
    if window.handle == null return .{}, "Open a window before loading a texture.";
    if !path return .{}, "Provide a BMP file path.";
    for byte: path if byte == 0 return .{}, "Texture path cannot contain a null byte.";

    file := SDL_IOFromFile(temp_c_string(path), "rb");
    if !file return .{}, tprint("Could not open % (%).", path, to_string(SDL_GetError()));
    defer SDL_CloseIO(file);

    texture, error := upload_bmp(file);
    if error return .{}, tprint("Could not load %. %", path, error);
    return texture, "";
}

create_render_target :: (width: s32, height: s32) -> Texture, string {
    if window.handle == null return .{}, "Open a window before creating a render target.";
    drawable_width, drawable_height := drawable_size();
    window.stop_renderer = backend.shutdown;
    id, error := backend.create_render_target(window.handle, drawable_width, drawable_height, width, height);
    if error return .{}, error;
    return .{id, width, height}, "";
}

resize_render_target :: (target: Texture, width: s32, height: s32) -> Texture, string {
    if !backend.is_render_target(target.id) return .{}, "Provide a live render target to resize.";
    if target.id == frame.output_id return .{}, "Call end_target() before resizing the active render target.";
    replacement, error := create_render_target(width, height);
    if error return .{}, error;
    backend.release_texture(target.id);
    return replacement, "";
}

release_texture :: (texture: Texture) -> bool {
    return window.handle != null && texture.id != frame.output_id && backend.release_texture(texture.id);
}

Mesh :: struct {
    id: u64;
}

Mesh_Vertex :: struct {
    position: Vec3;
    uv: Vec2;
}

Mesh_Instance :: struct {
    transform: Transform3;
    tint: Color = .{255, 255, 255, 255};
}

create_mesh :: (vertices: [] Mesh_Vertex, indices: [] u32) -> Mesh, string {
    if window.handle == null return .{}, "Open a window before creating a mesh.";
    if !vertices.data || vertices.count <= 0 || vertices.count > 0x1000000 {
        return .{}, "Provide between 1 and 16,777,216 mesh vertices.";
    }
    if !indices.data || indices.count <= 0 || indices.count % 3 {
        return .{}, "Provide mesh indices in groups of three.";
    }
    vertex_bytes := vertices.count * size_of(Mesh_Vertex);
    if indices.count > (0x40000000 - vertex_bytes) / size_of(u32) {
        return .{}, "Mesh vertices and indices cannot exceed 1 GiB.";
    }
    for index: indices {
        if index >= vertices.count return .{}, "Mesh index outside the vertex array.";
    }

    bounds: [3] float32;
    for vertex: vertices {
        if !finite_vector(vertex.position) || !finite_point(vertex.uv) {
            return .{}, "Mesh positions and texture coordinates must be finite.";
        }
        bounds[0] = max(bounds[0], Math.abs(vertex.position.x));
        bounds[1] = max(bounds[1], Math.abs(vertex.position.y));
        bounds[2] = max(bounds[2], Math.abs(vertex.position.z));
    }

    #assert size_of(Mesh_Vertex) == size_of([5] float32);
    #assert offset_of(Mesh_Vertex, "uv") == size_of([3] float32);
    packed: [] [5] float32 = .{vertices.count, xx vertices.data};
    width, height := drawable_size();
    window.stop_renderer = backend.shutdown;
    id, error := backend.create_mesh(window.handle, width, height, packed, indices, bounds);
    return .{id}, error;
}

release_mesh :: (mesh: Mesh) -> bool {
    return window.handle != null && backend.release_mesh(mesh.id);
}

load_font :: (path: string) -> Font, string {
    if last_font_id == 0xffffffffffffffff return .{}, "No more font IDs are available.";
    face, error := bitmap.load(path);
    if error return .{}, error;

    if !fonts.data fonts.allocator = context.default_allocator;
    last_font_id += 1;
    array_add(*fonts, Loaded_Font.{id = last_font_id, face = face});
    return .{last_font_id}, "";
}

release_font :: (font: Font) -> bool {
    index := font_index(font);
    if index < 0 return false;

    loaded := *fonts[index];
    for *page: loaded.pages if page.texture.id loaded.release_page(page.texture);
    bitmap.release(*loaded.face);
    array_unordered_remove_by_index(*fonts, index);
    if !fonts.count array_reset(*fonts);
    return true;
}

measure_text :: (font: Font, text: string, scale: s32 = 1) -> Text_Metrics, string {
    index := font_index(font);
    if index < 0 return .{}, "Provide a live font to measure text.";
    if scale <= 0 return .{}, "Text scale must be positive.";

    cursor := bitmap.layout(*fonts[index].face, text, scale);
    while cursor.offset < text.count {
        _, _, error := bitmap.next_glyph(*cursor);
        if error return .{}, error;
    }
    return cursor.metrics, "";
}

draw_text :: (font: Font, text: string, position: Vec2, scale: s32 = 1,
              tint: Color = .{255, 255, 255, 255}) -> bool, string {
    if !frame.active return false, "Call begin_frame() before draw_text().";
    if frame.view.active return false, "Call end_3d() before draw_text().";
    index := font_index(font);
    if index < 0 return false, "Provide a live font to draw text.";
    if scale <= 0 return false, "Text scale must be positive.";
    if !finite_point(position) return false, "Text position must be finite.";

    loaded := *fonts[index];
    saved_error := frame.sprite_error;
    defer frame.sprite_error = saved_error;
    ready: [MAX_GLYPH_PAGES] bool;
    for prepare: bool.[true, false] {
        cursor := bitmap.layout(*loaded.face, text, scale);
        while cursor.offset < text.count {
            glyph, pen, error := bitmap.next_glyph(*cursor);
            if error return false, error;
            if !glyph || glyph.codepoint == 32 continue;

            baseline := cursor.metrics.height - loaded.face.descent * scale;
            x := glyph_coordinate(position.x, pen, glyph.x_offset * scale);
            y := glyph_coordinate(position.y, baseline, -(glyph.y_offset + glyph.height) * scale);
            if x >= frame.width || y >= frame.height || x + cast(float64) (glyph.width * scale) <= 0 ||
               y + cast(float64) (glyph.height * scale) <= 0 continue;

            slot := glyph - loaded.face.glyphs.data;
            number := slot / GLYPHS_PER_PAGE;
            if prepare {
                if ready[number] continue;
                error = prepare_glyph_page(loaded, number);
                if error return false, error;
                ready[number] = true;
                continue;
            }
            page := *loaded.pages[number];
            region := glyph_region(page, slot % GLYPHS_PER_PAGE, glyph);
            if scale > MAX_SINGLE_SPRITE_SCALE {
                draw_glyph_cells(page.texture, region, x, y, scale, tint);
                continue;
            }
            factor := cast(float32) scale;
            if !draw_sprite(page.texture, .{xx x, xx y}, region, scale = .{factor, factor}, tint = tint) {
                return false, draw_sprite_error();
            }
        }
    }
    return true, "";
}

Sprite_Source :: struct {
    x, y, width, height: s32;
}

Frame_Stats :: struct {
    rectangle_calls: s64;
    native_draws: s64;
}

frame_stats :: () -> Frame_Stats {
    return frame.last_stats;
}

begin_frame :: (background: Color, rectangle_batch_limit: s32 = 0) -> bool, string {
    if window.handle == null return false, "Open a window before drawing.";
    if frame.active return false, "Call end_frame() before starting another frame.";
    if rectangle_batch_limit < 0 return false, "Rectangle batch limit must be zero or positive.";
    pixels_x, pixels_y := drawable_size();
    if pixels_x <= 0 || pixels_y <= 0 return false, "";
    width, height := window_size();
    if width <= 0 || height <= 0 return false, "";

    frame.active = true;
    frame.background = background;
    frame.drawing = .{width = xx width, height = xx height};
    frame.sprite_error = "";
    frame.batch_limit = ifx rectangle_batch_limit then cast(u32) rectangle_batch_limit else 0xffffffff;
    frame.rectangle_calls = 0;
    frame.rectangles.count = 0;
    frame.triangles.count = 0;
    frame.meshes.count = 0;
    frame.instances.count = 0;
    frame.batches.count = 0;
    if !frame.rectangles.data frame.rectangles.allocator = context.default_allocator;
    if !frame.triangles.data frame.triangles.allocator = context.default_allocator;
    if !frame.meshes.data frame.meshes.allocator = context.default_allocator;
    if !frame.instances.data frame.instances.allocator = context.default_allocator;
    if !frame.batches.data frame.batches.allocator = context.default_allocator;
    return true, "";
}

begin_target :: (target: Texture, background: Color) -> bool, string {
    if !frame.active return false, "Call begin_frame() before begin_target().";
    if frame.view.active return false, "Call end_3d() before begin_target().";
    if frame.output_id return false, "Call end_target() before starting another target.";
    if !backend.is_render_target(target.id) return false, "Provide a live render target to begin_target().";

    width, height := backend.texture_size(target.id);
    frame.window_drawing = frame.drawing;
    frame.drawing = .{output_id = target.id, width = xx width, height = xx height};
    backend.queue_texture(target.id);
    array_add(*frame.batches, backend.Batch.{output_id = target.id, clear = color_bytes(background)});
    return true, "";
}

end_target :: () -> bool, string {
    if !frame.output_id return false, "Call begin_target() before end_target().";
    if frame.effect.active return false, "Call end_effect() before end_target().";
    frame.drawing = frame.window_drawing;
    return true, "";
}

begin_effect :: (parameters: [4] float32) -> bool, string {
    if !frame.active return false, "Call begin_frame() before begin_effect().";
    if frame.view.active return false, "Call end_3d() before begin_effect().";
    if frame.effect.active return false, "Call end_effect() before starting another effect.";
    for parameters if !Math.is_finite(it) return false, "Effect parameters must be finite.";
    frame.effect = .{active = true, parameters = parameters};
    return true, "";
}

end_effect :: () -> bool, string {
    if !frame.effect.active return false, "Call begin_effect() before end_effect().";
    frame.effect = .{};
    return true, "";
}

begin_3d :: (camera: Camera3) -> bool, string {
    if !frame.active return false, "Call begin_frame() before begin_3d().";
    if frame.view.active return false, "Call end_3d() before starting another 3D view.";
    if frame.output_id return false, "Call end_target() before begin_3d().";
    if frame.effect.active return false, "Call end_effect() before begin_3d().";
    width, height := drawable_size();
    if width <= 0 || height <= 0 return false, "A 3D view needs a drawable window.";
    view, error := perspective(camera, cast(float64) width / height);
    if error return false, error;
    frame.view = view;
    frame.view.first_batch = frame.batches.count;
    return true, "";
}

draw_triangle_3d :: (a: Vec3, b: Vec3, c: Vec3, color: Color) -> bool, string {
    if !frame.view.active return false, "Call begin_3d() before draw_triangle_3d().";
    if color.alpha != 255 return false, "A 3D triangle needs an opaque color.";
    if !finite_vector(a) || !finite_vector(b) || !finite_vector(c) {
        return false, "Triangle vertices must be finite.";
    }
    normal := cross_product(difference(b, a), difference(c, a));
    if dot(normal, normal) == 0 return false, "A 3D triangle needs three noncollinear points.";

    triangle: backend.Triangle;
    for point, index: Vec3.[a, b, c] {
        clip := project(*frame.view, point);
        for clip if !Math.is_finite(it) return false, "Triangle exceeds the clip coordinate range.";
        triangle[index] = .{position = clip, color = color_bytes(color)};
    }
    array_add(*frame.triangles, triangle);
    append_3d(0);
    return true, "";
}

draw_mesh :: (mesh: Mesh, texture: Texture, transform: Transform3 = .{},
              tint: Color = .{255, 255, 255, 255}) -> bool, string {
    bounds, error := mesh_draw_bounds(mesh, texture, "draw_mesh");
    if error return false, error;
    draw := backend.Mesh_Draw.{mesh_id = mesh.id};
    _, error = project_mesh(*draw.data, bounds, transform, tint);
    if error return false, error;
    append_mesh(draw, texture);
    return true, "";
}

draw_mesh_instances :: (mesh: Mesh, texture: Texture, instances: [] Mesh_Instance) -> bool, string {
    return capture_mesh_instances(mesh, texture, instances, cull = false);
}

draw_mesh_instances_in_view :: (mesh: Mesh, texture: Texture, instances: [] Mesh_Instance) -> bool, string {
    return capture_mesh_instances(mesh, texture, instances, cull = true);
}

end_3d :: () -> bool, string {
    if !frame.view.active return false, "Call begin_3d() before end_3d().";
    frame.view = .{};
    return true, "";
}

draw_rectangle :: (x: float32, y: float32, width: float32, height: float32, color: Color) {
    if !frame.active return;
    frame.rectangle_calls += 1;
    if frame.view.active return;
    if width <= 0 || height <= 0 return;
    if !Math.is_finite(x) || !Math.is_finite(y) || !Math.is_finite(width) || !Math.is_finite(height) return;

    left := max(x, 0.0);
    top := max(y, 0.0);
    right := min(x + width, frame.width);
    bottom := min(y + height, frame.height);
    if right <= left || bottom <= top return;

    append_box(left, top, right, bottom, .{color = color_bytes(color)});
}

draw_line :: (start: Vec2, end: Vec2, thickness: float32, color: Color) {
    if !frame.active || frame.view.active || thickness <= 0 || !Math.is_finite(thickness) return;
    if !finite_point(start) || !finite_point(end) return;

    dx := cast(float64) end.x - start.x;
    dy := cast(float64) end.y - start.y;
    length := Math.sqrt(dx * dx + dy * dy);
    if length == 0 return;
    x := dx / length;
    y := dy / length;
    half := cast(float64) thickness * 0.5;
    reach_x := Math.abs(y) * half;
    reach_y := Math.abs(x) * half;
    if max(start.x, end.x) <= -reach_x || min(start.x, end.x) >= frame.width + reach_x return;
    if max(start.y, end.y) <= -reach_y || min(start.y, end.y) >= frame.height + reach_y return;

    offset := (cast(float64) start.y * end.x - cast(float64) start.x * end.y) / length;
    first, last := clip_line_axis(x, y, x * start.x + y * start.y, x * end.x + y * end.y);
    near, far := clip_line_axis(-y, x, offset - half, offset + half);
    if first >= last || near >= far return;

    rgba := color_bytes(color);
    append_quad(0, .[
        line_vertex(x, y, first, near, rgba),
        line_vertex(x, y, last, near, rgba),
        line_vertex(x, y, last, far, rgba),
        line_vertex(x, y, first, far, rgba)
    ]);
}

draw_circle :: (center: Vec2, radius: float32, color: Color) {
    draw_circle_outline(center, radius, radius, color);
}

draw_circle_outline :: (center: Vec2, radius: float32, thickness: float32, color: Color) {
    if !frame.active || frame.view.active || radius <= 0 || thickness <= 0 return;
    if !finite_point(center) || !Math.is_finite(radius) || !Math.is_finite(thickness) return;

    left := max(center.x - radius, 0.0);
    top := max(center.y - radius, 0.0);
    right := min(center.x + radius, frame.width);
    bottom := min(center.y + radius, frame.height);
    if right <= 0 || bottom <= 0 || left >= frame.width || top >= frame.height return;

    circle := backend.Vertex.{
        color = color_bytes(color),
        texel = .[frame.width, frame.height],
        bounds = .[center.x, center.y, radius, max(radius - thickness, 0.0)]
    };
    append_box(left - 0.5, top - 0.5, right + 0.5, bottom + 0.5, circle);
}

draw_sprite_error :: () -> string {
    return frame.sprite_error;
}

draw_sprite :: (texture: Texture, position: Vec2, source: Sprite_Source = .{}, origin: Vec2 = .{},
                scale: Vec2 = .{1, 1}, rotation: float32 = 0, tint: Color = .{255, 255, 255, 255}) -> bool {
    frame.sprite_error = "";
    if !frame.active return reject_sprite("Call begin_frame() before draw_sprite().");
    if frame.view.active return reject_sprite("Call end_3d() before draw_sprite().");
    if frame.output_id && texture.id == frame.output_id {
        return reject_sprite("Cannot sample the active render target. Call end_target() first.");
    }
    if !finite_point(position) || !finite_point(origin) || !finite_point(scale) || !Math.is_finite(rotation) {
        return reject_sprite("Sprite position, origin, scale and rotation must be finite.");
    }
    if scale.x <= 0 || scale.y <= 0 return reject_sprite("Both sprite scale factors must be positive.");

    width, height, ready := backend.texture_size(texture.id);
    if width == 0 return reject_sprite("Provide a live texture to draw_sprite().");
    if !ready return reject_sprite("Uninitialized render target. Call begin_target() and end_target() first.");
    region := source;
    if source.x == 0 && source.y == 0 && source.width == 0 && source.height == 0 {
        region = .{0, 0, width, height};
    }
    if region.x < 0 || region.y < 0 || region.width <= 0 || region.height <= 0 ||
       region.x > width - region.width || region.y > height - region.height {
        return reject_sprite("The sprite source region must have positive size and fit inside the texture.");
    }

    transform := sprite_transform(position, scale, rotation);
    left := cast(float32) region.x;
    top := cast(float32) region.y;
    right := cast(float32) (region.x + region.width);
    bottom := cast(float32) (region.y + region.height);
    corners: [4] backend.Vertex = .[
        .{texel = .[left, top]}, .{texel = .[right, top]},
        .{texel = .[right, bottom]}, .{texel = .[left, bottom]}
    ];
    minimum := Vec2.{frame.width, frame.height};
    maximum := Vec2.{};
    for *corner: corners {
        local := Vec2.{corner.texel[0] - left - origin.x, corner.texel[1] - top - origin.y};
        point := transform_point(transform, local);
        if !finite_point(point) return reject_sprite("Transformed sprite coordinates must be finite.");
        minimum.x = min(minimum.x, point.x);
        minimum.y = min(minimum.y, point.y);
        maximum.x = max(maximum.x, point.x);
        maximum.y = max(maximum.y, point.y);
        corner.position = .[point.x / frame.width * 2 - 1, point.y / frame.height * 2 - 1];
        if !Math.is_finite(corner.position[0]) || !Math.is_finite(corner.position[1]) {
            return reject_sprite("Transformed sprite coordinates must be finite.");
        }
        corner.color = color_bytes(tint);
        corner.bounds = .[left, top, right - 1, bottom - 1];
    }
    if maximum.x <= 0 || maximum.y <= 0 || minimum.x >= frame.width || minimum.y >= frame.height return true;
    backend.queue_texture(texture.id);
    append_quad(texture.id, corners);
    return true;
}

end_frame :: () -> bool, string {
    if !frame.active return false, "Call begin_frame() before end_frame().";
    frame.active = false;
    defer backend.discard_draws();
    frame.last_stats = .{rectangle_calls = frame.rectangle_calls};
    defer frame.drawing = .{};
    if frame.view.active return false, "Frame discarded. Call end_3d() before end_frame().";
    if frame.output_id return false, "Frame discarded. Call end_target() before end_frame().";
    if frame.effect.active return false, "Frame discarded. Call end_effect() before end_frame().";
    width, height := drawable_size();
    if width <= 0 || height <= 0 return false, "";

    window.stop_renderer = backend.shutdown;
    presented, error, draws := backend.present(window.handle, width, height, color_bytes(frame.background),
                                              frame.rectangles, frame.batches, frame.triangles, frame.meshes,
                                              frame.instances);
    frame.last_stats.native_draws = draws;
    return presented, error;
}

present_clear :: (color: Color) -> bool, string {
    ok, error := begin_frame(color);
    if !ok return false, error;
    return end_frame();
}

renderer_info :: () -> string {
    return backend.description();
}

close_window :: () {
    if window.handle == null return;

    array_free(frame.rectangles);
    array_free(frame.triangles);
    array_free(frame.meshes);
    array_free(frame.instances);
    array_free(frame.batches);
    frame = .{};
    if window.stop_renderer != null {
        error := window.stop_renderer();
        if error {
            log_error("%", error);
            return;
        }
    }
    SDL_DestroyWindow(window.handle);
    window = .{};
    input = .{};
    quit_video();
}

#scope_file

#import "Basic";
#import "Extensions/SDL3";

Math :: #import "Math";
Win :: #import "Windows";
bitmap :: #import "mrknlib/bitmap_font";

use_d3d12 :: () -> bool {
    Compiler :: #import "Compiler";
    String :: #import "String";
    choice: string;
    for arg: Compiler.get_build_options().compile_time_command_line {
        if !String.begins_with_nocase(arg, "mrkn_") continue;
        if choice || (arg != "mrkn_backend=vulkan" && arg != "mrkn_backend=d3d12") {
            Compiler.compiler_report(tprint("Invalid or repeated option %. Specify mrkn_backend=vulkan or mrkn_backend=d3d12 once.", arg));
        }
        choice = arg;
    }
    return choice == "mrkn_backend=d3d12";
}

D3D12 :: #run use_d3d12();
#if D3D12 {
    backend :: #import "mrknlib/d3d12";
} else {
    backend :: #import "mrknlib/vulkan";
}

GLYPH_COLUMNS :: 16;
MAX_SINGLE_SPRITE_SCALE :: 256;
GLYPHS_PER_PAGE :: GLYPH_COLUMNS * 8;
MAX_GLYPH_PAGES :: (bitmap.MAX_GLYPHS + GLYPHS_PER_PAGE - 1) / GLYPHS_PER_PAGE;

Glyph_Page :: struct {
    texture: Texture;
    cell_width, cell_height: s32;
}

Loaded_Font :: struct {
    id: u64;
    face: bitmap.Face;
    pages: [MAX_GLYPH_PAGES] Glyph_Page;
    release_page: #type (texture: Texture) -> bool;
}

fonts: [..] Loaded_Font;
last_font_id: u64;

font_index :: (font: Font) -> s64 {
    for *entry, index: fonts if entry.id == font.id return index;
    return -1;
}

glyph_coordinate :: (origin: float32, distance: s64, bearing: s64) -> float64 {
    high := (distance >> 32) << 32;
    low := distance - high + bearing;
    return cast(float64) origin + cast(float64) high + cast(float64) low;
}

draw_glyph_cells :: (texture: Texture, region: Sprite_Source, x: float64, y: float64, scale: s32, tint: Color) {
    step := cast(float64) scale;
    first_column := cast(s32) (max(-x, 0.0) / step);
    first_row := cast(s32) (max(-y, 0.0) / step);
    rgba := color_bytes(tint);
    backend.queue_texture(texture.id);
    for row: first_row..region.height-1 {
        y0 := y + cast(float64) row * step;
        if y0 >= frame.height break;
        top := cast(float32) max(0.0, y0);
        bottom := cast(float32) min(y0 + step, cast(float64) frame.height);
        v := cast(float32) (region.y + row);
        for column: first_column..region.width-1 {
            x0 := x + cast(float64) column * step;
            if x0 >= frame.width break;
            left := cast(float32) max(0.0, x0);
            right := cast(float32) min(x0 + step, cast(float64) frame.width);
            u := cast(float32) (region.x + column);
            cell := backend.Vertex.{color = rgba, texel = .[u, v], bounds = .[u, v, u, v]};
            append_box(left, top, right, bottom, cell, texture.id);
        }
    }
}

glyph_region :: (page: *Glyph_Page, cell: s64, glyph: *bitmap.Glyph) -> Sprite_Source {
    x := cast(s32) (cell % GLYPH_COLUMNS) * page.cell_width;
    y := cast(s32) (cell / GLYPH_COLUMNS) * page.cell_height;
    return .{x, y, xx glyph.width, xx glyph.height};
}

prepare_glyph_page :: (loaded: *Loaded_Font, number: s64) -> string {
    page := *loaded.pages[number];
    if backend.texture_size(page.texture.id) return "";

    first := number * GLYPHS_PER_PAGE;
    count := min(GLYPHS_PER_PAGE, loaded.face.glyphs.count - first);
    glyphs: [] bitmap.Glyph = .{count, loaded.face.glyphs.data + first};
    for *glyph: glyphs {
        page.cell_width = max(page.cell_width, cast(s32) glyph.width);
        page.cell_height = max(page.cell_height, cast(s32) glyph.height);
    }
    width := page.cell_width * cast(s32) min(count, GLYPH_COLUMNS);
    height := page.cell_height * cast(s32) ((count + GLYPH_COLUMNS - 1) / GLYPH_COLUMNS);
    bytes := width * height * 4;
    pixels: [] u8 = .{bytes, cast(*u8) SDL_calloc(cast(u64) bytes, 1)};
    if !pixels.data return "Could not allocate memory for the glyph atlas.";
    defer SDL_free(pixels.data);

    colors := cast(*Color) pixels.data;
    for *glyph, cell: glyphs {
        region := glyph_region(page, cell, glyph);
        for y: 0..region.height-1 {
            row := (region.y + y) * width + region.x;
            for x: 0..region.width-1 {
                if glyph.rows[y] & (0x8000000000000000 >> x) colors[row + x] = .{255, 255, 255, 255};
            }
        }
    }
    texture, error := create_texture(width, height, pixels);
    if error return error;
    page.texture = texture;
    loaded.release_page = release_texture;
    return "";
}

Window_State :: struct {
    handle: *SDL_Window;
    close_requested: bool;
    stop_renderer: #type () -> string;
}

window: Window_State;

Drawing_State :: struct {
    output_id: u64;
    width, height: float32;
    effect: backend.Effect;
    view: Perspective;
}

Frame :: struct {
    active: bool;
    using drawing: Drawing_State;
    window_drawing: Drawing_State;
    background: Color;
    sprite_error: string;
    rectangles: [..] backend.Rectangle;
    triangles: [..] backend.Triangle;
    meshes: [..] backend.Mesh_Draw;
    instances: [..] backend.Mesh_Data;
    batches: [..] backend.Batch;
    batch_limit: u32;
    rectangle_calls: s64;
    last_stats: Frame_Stats;
}

frame: Frame;

Direction :: struct {
    x, y, z: float64;
}

Perspective :: struct {
    active: bool;
    first_batch: s64;
    position: Vec3;
    right, up, forward: Direction;
    scale_x, scale_y, near, scale_z: float64;
}

finite_vector :: (v: Vec3) -> bool {
    return Math.is_finite(v.x) && Math.is_finite(v.y) && Math.is_finite(v.z);
}

difference :: (a: Vec3, b: Vec3) -> Direction {
    return .{cast(float64) a.x - b.x, cast(float64) a.y - b.y, cast(float64) a.z - b.z};
}

dot :: (a: Direction, b: Direction) -> float64 {
    return a.x * b.x + a.y * b.y + a.z * b.z;
}

cross_product :: (a: Direction, b: Direction) -> Direction {
    return .{a.y * b.z - a.z * b.y, a.z * b.x - a.x * b.z, a.x * b.y - a.y * b.x};
}

unit :: (v: Direction) -> Direction {
    length := Math.sqrt(dot(v, v));
    return .{v.x / length, v.y / length, v.z / length};
}

perspective :: (camera: Camera3, aspect: float64) -> Perspective, string {
    if !finite_vector(camera.position) || !finite_vector(camera.target) || !finite_vector(camera.up) {
        return .{}, "Camera position, target and up must be finite.";
    }
    if !Math.is_finite(camera.fov_y) || camera.fov_y <= 0 || camera.fov_y >= Math.PI {
        return .{}, "Vertical field of view must be between zero and pi radians.";
    }
    if !Math.is_finite(camera.near) || !Math.is_finite(camera.far) || camera.near <= 0 || camera.near >= camera.far {
        return .{}, "Camera distances must satisfy 0 < near < far and be finite.";
    }
    forward := difference(camera.target, camera.position);
    if dot(forward, forward) == 0 return .{}, "Camera position and target must differ.";
    right := cross_product(forward, .{camera.up.x, camera.up.y, camera.up.z});
    if dot(right, right) == 0 return .{}, "Camera up must be nonzero and not parallel to the viewing direction.";

    forward = unit(forward);
    right = unit(right);
    scale := 1.0 / Math.tan(cast(float64) camera.fov_y * 0.5);
    far: float64 = camera.far;
    return .{active = true, position = camera.position, right = right, up = cross_product(right, forward),
             forward = forward, scale_x = scale / aspect, scale_y = -scale, near = camera.near,
             scale_z = far / (far - camera.near)}, "";
}

project :: (view: *Perspective, point: Vec3, direction := false) -> [4] float32 {
    offset: Direction = .{point.x, point.y, point.z};
    near: float64;
    if !direction {
        offset = difference(point, view.position);
        near = view.near;
    }
    distance := dot(offset, view.forward);
    return .[cast(float32) (dot(offset, view.right) * view.scale_x),
             cast(float32) (dot(offset, view.up) * view.scale_y),
             cast(float32) ((distance - near) * view.scale_z),
             cast(float32) distance];
}

capture_mesh_instances :: (mesh: Mesh, texture: Texture, instances: [] Mesh_Instance, cull: bool) -> bool, string {
    call := ifx cull then "draw_mesh_instances_in_view" else "draw_mesh_instances";
    bounds, error := mesh_draw_bounds(mesh, texture, call);
    if error return false, error;
    if !instances.count return true, "";
    if instances.count < 0 || !instances.data return false, "Provide a valid mesh instance array.";

    LIMIT :: 0x40000000 / size_of(backend.Mesh_Data);
    if instances.count > LIMIT - frame.instances.count return false, "Mesh instance data cannot exceed 1 GiB per frame.";
    total := frame.instances.count + instances.count;
    if total > frame.instances.allocated {
        array_reserve(*frame.instances, min(LIMIT, max(total, 2 * frame.instances.allocated)));
    }
    next := frame.instances.data + frame.instances.count;
    count: s64;
    for *instance: instances {
        draw := next + count;
        maximum, projection_error := project_mesh(draw, bounds, instance.transform, instance.tint);
        if projection_error return false, projection_error;
        if cull && outside_view(draw.clip[3], maximum) continue;
        count += 1;
    }
    if !count return true, "";
    frame.instances.count += count;
    append_mesh(.{mesh_id = mesh.id}, texture, cast(u32) count);
    return true, "";
}

mesh_draw_bounds :: (mesh: Mesh, texture: Texture, call: string) -> [3] float32, string {
    if !frame.view.active return .{}, tprint("Call begin_3d() before %().", call);
    bounds, live := backend.mesh_bounds(mesh.id);
    if !live return .{}, tprint("Provide a live mesh to %().", call);
    width, _, ready := backend.texture_size(texture.id);
    if width == 0 return .{}, tprint("Provide a live texture to %().", call);
    if !ready return .{}, "Uninitialized render target. Call begin_target() and end_target() first.";
    return bounds, "";
}

project_mesh :: (draw: *backend.Mesh_Data, bounds: [3] float32, transform: Transform3, tint: Color) -> [4] float64, string {
    if tint.alpha != 255 return .{}, "A mesh needs an opaque tint.";
    draw.tint = .[tint.red / 255.0, tint.green / 255.0, tint.blue / 255.0, 1];
    for axis, i: Vec3.[transform.x_axis, transform.y_axis, transform.z_axis] {
        draw.clip[i] = project(*frame.view, axis, direction = true);
    }
    draw.clip[3] = project(*frame.view, transform.offset);
    maximum: [4] float64;
    for *value, row: maximum {
        value.* = Math.abs(draw.clip[3][row]);
        for bound, i: bounds value.* += cast(float64) bound * Math.abs(draw.clip[i][row]);
        if !Math.is_finite(value.*) || value.* > 3.4e38 {
            return .{}, "Mesh transform exceeds the finite clip coordinate range.";
        }
    }
    return maximum, "";
}

outside_view :: (center: [4] float32, maximum: [4] float64) -> bool {
    radius: [4] float64;
    for value, row: maximum {
        rounding := 2.0e-6 * value + 1.0e-36;
        radius[row] = value - Math.abs(center[row]) + rounding;
    }
    max_w := center[3] + radius[3];
    return max_w < 0 ||
           Math.abs(center[0]) > max_w + radius[0] ||
           Math.abs(center[1]) > max_w + radius[1] ||
           center[2] < -radius[2] || center[2] > max_w + radius[2];
}

append_mesh :: (draw: backend.Mesh_Draw, texture: Texture, instances: u32 = 0) {
    backend.queue_mesh(draw.mesh_id);
    backend.queue_texture(texture.id);
    array_add(*frame.meshes, draw);
    append_3d(texture.id, instances);
}

append_3d :: (texture_id: u64, instances: u32 = 0) {
    first := frame.batches.count == frame.view.first_batch;
    if !first && !texture_id {
        last := *frame.batches[frame.batches.count - 1];
        if !last.texture_id {
            last.count += 1;
            return;
        }
    }
    array_add(*frame.batches, backend.Batch.{depth = true, clear_depth = first, texture_id = texture_id,
                                             count = max(instances, 1), instanced = instances > 0});
}

reject_sprite :: (error: string) -> bool {
    frame.sprite_error = error;
    return false;
}

finite_point :: (point: Vec2) -> bool {
    return Math.is_finite(point.x) && Math.is_finite(point.y);
}

clip_line_axis :: (x: float64, y: float64, low: float64, high: float64) -> float64, float64 {
    width := x * frame.width;
    height := y * frame.height;
    first := min(width, 0.0) + min(height, 0.0);
    last := max(width, 0.0) + max(height, 0.0);
    return max(low, first), min(high, last);
}

line_vertex :: (x: float64, y: float64, along: float64, across: float64, color: [4] u8) -> backend.Vertex {
    px := cast(float32) ((x * along - y * across) * 2 / frame.width - 1);
    py := cast(float32) ((y * along + x * across) * 2 / frame.height - 1);
    return .{position = .[px, py], color = color};
}

append_box :: (left: float32, top: float32, right: float32, bottom: float32, vertex: backend.Vertex,
               texture_id: u64 = 0) {
    x0 := 2 * left / frame.width - 1;
    x1 := 2 * right / frame.width - 1;
    y0 := 2 * top / frame.height - 1;
    y1 := 2 * bottom / frame.height - 1;
    corners := backend.Vertex.[vertex, vertex, vertex, vertex];
    corners[0].position = .[x0, y0];
    corners[1].position = .[x1, y0];
    corners[2].position = .[x1, y1];
    corners[3].position = .[x0, y1];
    append_quad(texture_id, corners);
}

sprite_transform :: (position: Vec2, scale: Vec2, radians: float32) -> Transform2 {
    transform := compose(rotation(radians), scaling(scale));
    transform.offset = position;
    return transform;
}

same_effect :: (a: *backend.Effect, b: *backend.Effect) -> bool {
    if !a.active return !b.active;
    return b.active && memcmp(*a.parameters, *b.parameters, size_of(a.parameters)) == 0;
}

append_quad :: (texture_id: u64, corners: [4] backend.Vertex) {
    rectangle: backend.Rectangle = .[corners[0], corners[1], corners[2], corners[0], corners[2], corners[3]];
    array_add(*frame.rectangles, rectangle);
    if frame.batches.count {
        last := *frame.batches[frame.batches.count - 1];
        if !last.depth && last.count && last.count < frame.batch_limit && last.output_id == frame.output_id &&
           last.texture_id == texture_id && same_effect(*last.effect, *frame.effect) {
            last.count += 1;
            return;
        }
    }
    array_add(*frame.batches, backend.Batch.{output_id = frame.output_id, texture_id = texture_id,
                                             count = 1, effect = frame.effect});
}

color_bytes :: (color: Color) -> [4] u8 {
    return .[color.red, color.green, color.blue, color.alpha];
}

upload_bmp :: (file: *SDL_IOStream) -> Texture, string {
    header: Win.BITMAPFILEHEADER;
    info: Win.BITMAPINFOHEADER;
    if SDL_ReadIO(file, *header, size_of(Win.BITMAPFILEHEADER)) != size_of(Win.BITMAPFILEHEADER) ||
       SDL_ReadIO(file, *info, size_of(Win.BITMAPINFOHEADER)) != size_of(Win.BITMAPINFOHEADER) {
        return .{}, "Incomplete BMP header.";
    }
    if header.bfType != 0x4d42 || info.biSize != size_of(Win.BITMAPINFOHEADER) ||
       info.biPlanes != 1 || info.biCompression != Win.BI_RGB || (info.biBitCount != 24 && info.biBitCount != 32) {
        return .{}, "Expected a 24-bit or 32-bit uncompressed BMP with a BITMAPINFOHEADER.";
    }
    width := info.biWidth;
    if width <= 0 || info.biHeight == 0 || info.biHeight == -2147483648 return .{}, "Invalid BMP dimensions.";
    height := Math.abs(info.biHeight);
    channels := cast(u64) info.biBitCount / 8;
    pitch := (cast(u64) width * channels + 3) / 4 * 4;
    bytes := pitch * cast(u64) height;
    if header.bfOffBits < size_of(Win.BITMAPFILEHEADER) + info.biSize ||
       header.bfSize != SDL_GetIOSize(file) || bytes + header.bfOffBits > header.bfSize ||
       (info.biSizeImage != 0 && info.biSizeImage != bytes) {
        return .{}, "Invalid BMP size or incomplete pixel data.";
    }
    if SDL_SeekIO(file, header.bfOffBits, SDL_IO_SEEK_SET) < 0 return .{}, "Could not seek to the BMP pixels.";

    count := cast(s64) width * height * 4;
    pixels: [] u8 = .{count, cast(*u8) SDL_malloc(cast(u64) count)};
    if !pixels.data return .{}, "Could not allocate memory for BMP pixels.";
    defer SDL_free(pixels.data);

    for y: 0..height-1 {
        row := y;
        if info.biHeight > 0 row = height - 1 - y;
        source := pixels.data + cast(s64) row * width * 4;
        if SDL_ReadIO(file, source, pitch) != pitch return .{}, "Incomplete BMP pixel row.";
        destination := cast(*Color) source;
        for < x: 0..width-1 {
            i := cast(u64) x * channels;
            color := Color.{red = source[i+2], green = source[i+1], blue = source[i]};
            if channels == 4 color.alpha = source[i+3];
            destination[x] = color;
        }
    }
    return create_texture(width, height, pixels);
}

startup_error :: (operation: string) -> bool, string {
    message := tprint("% (%).", operation, to_string(SDL_GetError()));
    quit_video();
    return false, message;
}

quit_video :: () {
    if SDL_WasInit(.VIDEO) SDL_QuitSubSystem(.VIDEO);
    if !SDL_WasInit(0) SDL_Quit();
}
