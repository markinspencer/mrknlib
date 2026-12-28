#load "window_scene.jai";
Math :: #import "Math";
Direct3D :: #import "d3d12";

WIDTH :: 400;
HEIGHT :: 200;
CELL :: 80;
COUNTS_FROM_THE_START :: "MSAA_4X_HINT, WINDOW_TRANSPARENT and INTERLACED_HINT count for the next init_window() only. Close this window first.";
ALWAYS_WHITE :: #string END
#version 330
out vec4 finalColor;
void main() { finalColor = vec4(1.0); }
END

Edges :: enum { STEPPED; SMOOTH; }

log_lines: [..] string;
white: m.Texture2D;
stamp: m.RenderTexture2D;
always_white: m.Shader;
plain, shaded: m.Model;
picture: m.Image;
beside_smooth_line: s64;

keep_line :: (level: m.TraceLogLevel, message: string) {
    array_add(*log_lines, copy_string(message));
}

load_pictures :: () {
    error: string;
    dot := m.gen_image_color(40, 40, m.WHITE);
    white, error = m.load_texture_from_image(dot);
    check(!error, error);
    m.unload_image(dot);
    stamp, error = m.load_render_texture(CELL, CELL);
    check(!error, error);
    always_white, error = m.load_shader_from_memory("", ALWAYS_WHITE);
    check(!error, error);
    plain = square_model();
    shaded = square_model();
    shaded.materials[0].shader = always_white;
}

square_model :: () -> m.Model {
    square := m.Mesh.{vertex_count = 4, triangle_count = 2, vertices = .[0, 0, 0, 1, 0, 0, 1, 1, 0, 0, 1, 0], indices = .[0, 1, 2, 0, 2, 3]};
    succeed("upload_mesh", #code m.upload_mesh(*square, false));
    square.vertices, square.indices = .[], .[];
    model, error := m.load_model_from_mesh(square);
    check(!error, error);
    return model;
}

slanted :: (column: s64, row: s64, color := m.WHITE) {
    x, y := cast(float32) column * CELL, cast(float32) row * CELL;
    m.draw_triangle(.{x + 8, y + 8}, .{x + 20, y + 72}, .{x + 72, y + 30}, color);
}

SLANTED_AREA :: 1916;

THIN :: 25;
THIN_TOP :: 2 * CELL + 5;
THIN_LEFT :: s64.[10, 50, 90];
ONE_SAMPLE_OF_FOUR :: 64;

offers_narrow_lines :: () -> bool {
    DEVICE :: Win.GUID.{0x189819f1, 0x1db6, 0x4b57, .[0xbe, 0x54, 0x18, 0x21, 0x33, 0x9b, 0x85, 0xf7]};
    OPTIONS_19 :: cast(Direct3D.D3D12_FEATURE) 48;
    NEWEST_RASTERIZER :: 3;
    NARROW_LINES :: 4;
    device: *Direct3D.ID3D12Device;
    iid := DEVICE;
    created := Direct3D.D3D12CreateDevice(null, ._11_0, *iid, xx *device);
    check(created >= 0, "D3D12CreateDevice returned %", created);
    defer Win.IUnknown_Release(xx device);
    options: [10] u32;
    asked := Direct3D.ID3D12Device_CheckFeatureSupport(device, OPTIONS_19, options.data, size_of(type_of(options)));
    return asked >= 0 && options[NEWEST_RASTERIZER] && options[NARROW_LINES];
}

choose_expected_lines :: () {
    narrow := m.renderer_info().backend != .D3D12 || offers_narrow_lines();
    beside_smooth_line = ifx narrow then 0 else ONE_SAMPLE_OF_FOUR;
    print("Expecting % beside a thin line with four samples\n", beside_smooth_line);
}

draw_thin_lines :: () {
    place :: (x: s64, y: s64) -> m.Vector3 { return .{x + 0.5, HEIGHT - y - 0.5, 0}; }
    BOTTOM :: THIN_TOP + THIN;
    succeed("begin_shader_mode", #code m.begin_shader_mode(always_white));
    for s64.[THIN_TOP, BOTTOM] {
        succeed("draw_line_3d", #code m.draw_line_3d(place(THIN_LEFT[0], it), place(THIN_LEFT[0] + THIN, it), m.BLACK));
    }
    succeed("end_shader_mode", #code m.end_shader_mode());
    succeed("draw_model_wires", #code m.draw_model_wires(plain, place(THIN_LEFT[1], BOTTOM), THIN));
    succeed("draw_model_wires with a shader", #code m.draw_model_wires(shaded, place(THIN_LEFT[2], BOTTOM), THIN, m.BLACK));
}

expect_thin_lines :: (action: string, edges: Edges) {
    beside := ifx edges == .SMOOTH then beside_smooth_line else 0;
    for left: THIN_LEFT for side: 0..1 {
        row := THIN_TOP + side * THIN;
        x := left + ifx side then 15 else 10;
        for -1..1 {
            gray, expected := gray_at(x, row + it), ifx it then beside else 255;
            check(gray == expected, "%: pixel (%, %) of the line at row % is %, expected %", action, x, row + it, row, gray, expected);
        }
    }
    for THIN_LEFT if it_index {
        between: s64;
        for y: THIN_TOP + 5..THIN_TOP + THIN - 5 for x: it + 5..it + THIN - 5 if gray_at(x, y) % 255 between += 1;
        check((between > 0) == (edges == .SMOOTH), "%: a slanted line has % pixels between black and white", action, between);
    }
}

draw_crossing_planes :: () {
    LEFT :: 4 * CELL + 10;
    TOP :: HEIGHT - CELL - 10;
    place :: (x: float32, y: float32, tilted: bool) -> m.Vector3 {
        return .{LEFT + x, TOP - y, ifx tilted then (x - 30) + 0.3 * (y - 30) else 0};
    }
    plane :: (tilted: bool, color: m.Color) {
        succeed("draw_triangle_3d", #code m.draw_triangle_3d(place(0, 0, tilted), place(0, 60, tilted), place(60, 60, tilted), color));
        succeed("draw_triangle_3d", #code m.draw_triangle_3d(place(0, 0, tilted), place(60, 60, tilted), place(60, 0, tilted), color));
    }
    width, height := cast(float32) m.get_screen_width(), cast(float32) m.get_screen_height();
    middle := m.Vector2.{width / 2, HEIGHT - height / 2};
    succeed("begin_mode_3d", #code m.begin_mode_3d(.{
        position = .{middle.x, middle.y, 100}, target = .{middle.x, middle.y, 0}, up = .{0, 1, 0}, fovy = height, projection = .ORTHOGRAPHIC
    }));
    plane(false, m.WHITE);
    plane(true, m.BLACK);
    draw_thin_lines();
    succeed("end_mode_3d", #code m.end_mode_3d());
}

draw_edges :: () {
    succeed("begin_drawing", #code m.begin_drawing());
    m.draw_rectangle(0, 0, 2 * WIDTH, 2 * HEIGHT, m.WHITE);
    slanted(1, 1);
    m.clear_background(m.BLACK);
    slanted(0, 0);
    m.begin_texture_mode(stamp);
    m.clear_background(m.BLACK);
    m.begin_scissor_mode(0, 0, CELL / 2, CELL);
    slanted(0, 0);
    m.end_scissor_mode();
    m.begin_scissor_mode(CELL / 2, 0, CELL / 2, CELL);
    m.begin_shader_mode(always_white);
    slanted(0, 0, m.BLACK);
    m.end_shader_mode();
    m.end_scissor_mode();
    m.end_texture_mode();
    m.draw_rectangle(CELL + 10, 10, 60, 50, m.WHITE);
    m.draw_circle(2 * CELL + 40, 40, 30, m.WHITE);
    m.draw_texture(white, .{0, 0, 40, 40}, .{3 * CELL + 40, 40, 40, 40}, .{20, 20}, 20, m.WHITE);
    m.draw_poly_lines(.{4 * CELL + 40, 40}, 4, 30, 10, m.WHITE);

    m.draw_texture(stamp.texture, 0, CELL, m.WHITE);
    m.begin_scissor_mode(CELL + 10, CELL + 10, 40, 60);
    m.draw_triangle(.{CELL, CELL}, .{CELL, 2 * CELL}, .{2 * CELL, CELL + 40}, m.WHITE);
    m.end_scissor_mode();
    slanted(2, 1, .{255, 255, 255, 128});
    succeed("begin_shader_mode", #code m.begin_shader_mode(always_white));
    slanted(3, 1, m.BLACK);
    succeed("end_shader_mode", #code m.end_shader_mode());
    draw_crossing_planes();
    succeed("end_drawing", #code m.end_drawing());
    reset_temporary_storage();
}

gray_at :: (x: s64, y: s64) -> s64 {
    pixel := (cast(*m.Color) picture.data.data)[y * picture.width + x];
    check(pixel.r == pixel.g && pixel.g == pixel.b && pixel.a == 255, "pixel (%, %) is %", x, y, pixel);
    return pixel.r;
}

expect_cell :: (action: string, column: s64, row: s64, edges: Edges, area: float64, tolerance: float64, full := 255.0) {
    levels: [5] s64;
    for y: row * CELL..(row + 1) * CELL - 1 for x: column * CELL..(column + 1) * CELL - 1 {
        gray := gray_at(x, y);
        level := cast(s64) Math.floor(gray * 4 / full + 0.5);
        check(Math.abs(gray - level * full / 4) <= 1, "%: pixel (%, %) is %, which is no quarter of %", action, x, y, gray, full);
        levels[level] += 1;
    }
    between := levels[1] && levels[2] && levels[3];
    if edges == .SMOOTH check(xx between, "%: a slanted edge must show every quarter: %", action, levels);
    else check(levels[1] + levels[2] + levels[3] == 0, "%: an edge has levels in between: %", action, levels);
    covered := levels[4] + (levels[1] + 2 * levels[2] + 3 * levels[3]) / 4.0;
    check(Math.abs(covered - area) <= area * tolerance, "%: % pixels are covered, expected %", action, covered, area);
}

shown_rgb :: (x: s64, y: s64) -> [3] u8 {
    gray := cast(u8) gray_at(x, y);
    return .[gray, gray, gray];
}

expect_edges :: (action: string, edges: Edges) {
    check(m.is_window_state(.MSAA_4X_HINT) == (edges == .SMOOTH), "%: MSAA_4X_HINT is %", action, m.is_window_state(.MSAA_4X_HINT));
    for 1..3 draw_edges();
    error: string;
    picture, error = m.load_image_from_screen();
    check(!error, "%: %", action, error);
    defer m.unload_image(picture);
    expect_shown(action, shown_rgb);

    expect_cell("triangle", 0, 0, edges, SLANTED_AREA, 0.02);
    expect_cell("straight rectangle", 1, 0, .STEPPED, 60 * 50, 0);
    expect_cell("circle", 2, 0, edges, Math.PI * 30 * 30, 0.02);
    expect_cell("turned texture", 3, 0, edges, 40 * 40, 0.02);
    if edges == .SMOOTH expect_cell("thin outline", 4, 0, .SMOOTH, 4 * 30 * Math.sqrt(2.0), 0.05);
    expect_cell("render texture", 0, 1, .STEPPED, SLANTED_AREA, 0.02);
    expect_cell("clipped triangle", 1, 1, edges, 1950, 0.02);
    for x: s64.[9, 50] check(gray_at(CELL + x, CELL + 40) == 0, "clipping: column % must be black", x);
    for x: s64.[10, 49] check(gray_at(CELL + x, CELL + 40) == 255, "clipping: column % must be white", x);
    expect_cell("half transparent triangle", 2, 1, edges, SLANTED_AREA, 0.02, full = 128);
    expect_cell("own shader", 3, 1, edges, SLANTED_AREA, 0.02);
    expect_cell("crossing planes", 4, 1, edges, 60 * 60 / 2, 0.02);
    expect_thin_lines(action, edges);
    print("PASS %: %\n", action, edges);
}

open :: (expected_log: ..string) {
    log_lines.count = 0;
    m.set_trace_log_callback(keep_line);
    open_window(WIDTH, HEIGHT);
    m.set_trace_log_callback(null);
    check(log_lines.count == expected_log.count, "init_window wrote %, expected %", log_lines, expected_log);
    for expected_log check(log_lines[it_index] == it, "the log says '%', expected '%'", log_lines[it_index], it);
}

expect_only_at_start :: () {
    for on: bool.[true, false] {
        change := ifx on then m.set_window_state else m.clear_window_state;
        ok, error := change(.MSAA_4X_HINT);
        if on == m.is_window_state(.MSAA_4X_HINT) check(ok && !error, "a flag that stays the same: %", error);
        else check(!ok && error == COUNTS_FROM_THE_START, "changing MSAA_4X_HINT returned '%'", error);
    }
}

check_smooth_window :: () {
    m.set_config_flags(.MSAA_4X_HINT | .WINDOW_ALWAYS_RUN);
    open();
    choose_expected_lines();
    load_pictures();
    expect_edges("opened", .SMOOTH);
    expect_only_at_start();
    expect_edges("after refused calls", .SMOOTH);
    succeed("set_window_size", #code m.set_window_size(WIDTH + 90, HEIGHT + 50));
    expect_edges("resized", .SMOOTH);
    succeed("minimize_window", #code m.minimize_window());
    for 1..3 draw_edges();
    succeed("restore_window", #code m.restore_window());
    expect_edges("restored", .SMOOTH);
    succeed("clear_window_state", #code m.clear_window_state(.VSYNC_HINT));
    expect_edges("without synchronization", .SMOOTH);
    succeed("set_window_state", #code m.set_window_state(.VSYNC_HINT));
    m.close_window();
    open();
    load_pictures();
    expect_edges("opened again", .SMOOTH);
    m.close_window();
}

check_stepped_window :: (expected_log: ..string) {
    open(..expected_log);
    load_pictures();
    expect_edges("without four samples", .STEPPED);
    expect_only_at_start();
    expect_edges("after refused calls", .STEPPED);
    m.close_window();
}

main :: () {
    args := get_command_line_arguments();
    title = sprint("mrknlib smooth edges %", Win.GetCurrentProcessId());
    if args.count > 1 && args[1] == "without-samples" {
        m.set_config_flags(.MSAA_4X_HINT);
        check_stepped_window("init_window() opens the window without MSAA_4X_HINT. This graphics card does not offer it.");
    } else {
        check_smooth_window();
        succeed("clear_window_state without a window", #code m.clear_window_state(.MSAA_4X_HINT));
        check_stepped_window();
    }
    print("PASS smooth edges\n");
}
