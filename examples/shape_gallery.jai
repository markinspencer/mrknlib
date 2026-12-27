#import "Basic";
#import "mrknlib";

CELL :: 96;
COLUMNS :: 10;
ROWS :: 7;
NIGHT :: Color.{22, 28, 46, 255};
PAPER :: Color.{226, 232, 240, 255};
INK :: Color.{244, 63, 94, 128};
SEA :: Color.{14, 165, 233, 255};

next_cell: s64;

place :: () -> Vector2 {
    column, row := next_cell % COLUMNS, next_cell / COLUMNS;
    next_cell += 1;
    return .{cast(float32) (column * CELL + CELL / 2), cast(float32) (row * CELL + CELL / 2)};
}

draw_background :: () {
    clear_background(NIGHT);
    for 0..COLUMNS-1 draw_rectangle(xx (it * CELL + CELL / 2), 0, CELL / 2, ROWS * CELL, PAPER);
}

draw_filled :: () {
    c := place();
    draw_triangle(c + .{0, -36}, c + .{-36, 30}, c + .{36, 30}, INK);
    c = place();
    draw_triangle_fan(.[c, c + .{-36, 24}, c + .{-24, 36}, c + .{0, 40}, c + .{24, 36}, c + .{36, 24}, c + .{0, -36}], INK);
    c = place();
    draw_triangle_strip(.[c + .{-40, -20}, c + .{-30, 24}, c + .{-12, -28}, c + .{0, 20}, c + .{14, -20}, c + .{30, 30}, c + .{40, -24}], INK);
    c = place();
    draw_rectangle_rounded(.{c.x - 40, c.y - 28, 80, 56}, 0.5, 0, INK);
    c = place();
    draw_poly(c, 6, 40, 15, INK);
    c = place();
    draw_circle_sector(c, 40, 0, 270, 0, INK);
    c = place();
    draw_circle_sector(c, 40, -30, 30, 0, INK);
    c = place();
    draw_ring(c, 22, 40, 0, 270, 0, INK);
    c = place();
    draw_ring(c, 26, 40, 0, 360, 0, INK);
    c = place();
    draw_ellipse(c, 42, 24, INK);
}

draw_gradients :: () {
    c := place();
    draw_rectangle_gradient_v(xx (c.x - 40), xx (c.y - 28), 80, 56, RED, BLUE);
    c = place();
    draw_rectangle_gradient_h(xx (c.x - 40), xx (c.y - 28), 80, 56, RED, BLUE);
    c = place();
    draw_rectangle_gradient(.{c.x - 40, c.y - 28, 80, 56}, RED, GREEN, BLUE, YELLOW);
    c = place();
    draw_triangle_gradient(c + .{0, -36}, c + .{-36, 30}, c + .{36, 30}, RED, GREEN, BLUE);
    c = place();
    draw_circle_gradient(c, 40, GOLD, SEA);
    c = place();
    draw_circle_gradient(c, 40, INK, BLANK);
}

draw_thin_outlines :: () {
    next_cell = 2 * COLUMNS;
    c := place();
    draw_triangle_lines(c + .{0, -36}, c + .{-36, 30}, c + .{36, 30}, INK);
    c = place();
    draw_line_strip(.[c + .{-40, 30}, c + .{-24, -30}, c + .{-6, 30}, c + .{10, -30}, c + .{26, 30}, c + .{40, -10}], INK);
    c = place();
    draw_rectangle_lines(xx (c.x - 40), xx (c.y - 28), 80, 56, INK);
    c = place();
    draw_rectangle_rounded_lines(.{c.x - 40, c.y - 28, 80, 56}, 0.5, 0, INK);
    c = place();
    draw_poly_lines(c, 6, 40, 15, INK);
    c = place();
    draw_circle_sector_lines(c, 40, 0, 270, 0, INK);
    c = place();
    draw_circle_sector_lines(c, 40, -30, 30, 0, INK);
    c = place();
    draw_ring_lines(c, 22, 40, 0, 270, 0, INK);
    c = place();
    draw_ring_lines(c, 26, 40, 0, 360, 0, INK);
    c = place();
    draw_ellipse_lines(c, 42, 24, INK);
}

draw_thick_outlines :: (row: s64, size: float32, thick: float32) {
    next_cell = row * COLUMNS;
    c := place();
    draw_triangle_lines(c + .{0, -size}, c + .{-size, size}, c + .{size, size}, thick, INK);
    c = place();
    draw_triangle_lines(c + .{-size, -size}, c + .{-size, size}, c + .{size, size}, thick, INK);
    c = place();
    draw_rectangle_lines(.{c.x - size, c.y - size, 2 * size, 2 * size}, thick, INK);
    c = place();
    draw_rectangle_rounded_lines(.{c.x - size, c.y - size, 2 * size, 2 * size}, 0.5, 0, thick, INK);
    c = place();
    draw_poly_lines(c, 6, size, 15, thick, INK);
    c = place();
    draw_circle_sector_lines(c, size, 0, 270, 0, thick, INK);
    c = place();
    draw_circle_sector_lines(c, size, -45, 45, 0, thick, INK);
    c = place();
    draw_ring_lines(c, size * 0.45, size, 0, 270, 0, thick, INK);
    c = place();
    draw_ring_lines(c, size * 0.45, size, 0, 360, 0, thick, INK);
    c = place();
    draw_ellipse_lines(c, size, size * 0.6, thick, INK);
}

draw_strokes :: () {
    next_cell = 5 * COLUMNS;
    c := place();
    draw_spline_linear(.[c + .{-36, 30}, c + .{-20, -30}, c + .{0, 26}, c + .{36, 26}, c + .{36, -30}], 7, INK);
    c = place();
    draw_spline_basis(.[c + .{-60, 30}, c + .{-36, -40}, c + .{-6, 50}, c + .{16, -50}, c + .{40, 40}, c + .{60, -30}], 7, INK);
    c = place();
    draw_spline_catmull_rom(.[c + .{-60, 30}, c + .{-36, -20}, c + .{-10, 24}, c + .{14, -24}, c + .{36, 20}, c + .{60, -30}], 7, INK);
    c = place();
    draw_spline_bezier_quadratic(.[c + .{-40, 0}, c + .{-20, -50}, c, c + .{20, 50}, c + .{40, 0}], 7, INK);
    c = place();
    draw_spline_bezier_cubic(.[c + .{-40, 30}, c + .{-40, -50}, c + .{0, -50}, c + .{0, 0}, c + .{0, 50}, c + .{40, 50}, c + .{40, -30}], 7, INK);
    c = place();
    draw_spline_bezier_quadratic(.[c + .{-40, 30}, c + .{-20, -60}, c + .{0, 30}, c + .{20, -60}, c + .{40, 30}], 7, INK);
    c = place();
    draw_line_bezier(c + .{-38, 30}, c + .{38, -30}, 7, INK);
    c = place();
    draw_line_dashed(c + .{-40, 30}, c + .{40, -30}, 10, 6, INK);
    draw_line_dashed(c + .{-40, -30}, c + .{40, -30}, 10, 6, INK);
    c = place();
    draw_spline_bezier_cubic(.[c + .{-30, 40}, c + .{40, -60}, c + .{-40, -60}, c + .{30, 40}], 22, INK);
    c = place();
    begin_scissor_mode(xx (c.x - 24), xx (c.y - 24), 48, 48);
    draw_spline_catmull_rom(.[c + .{-60, 30}, c + .{-36, -20}, c + .{-10, 24}, c + .{14, -24}, c + .{36, 20}, c + .{60, -30}], 7, INK);
    end_scissor_mode();
}

draw_stroke_segments :: () {
    next_cell = 6 * COLUMNS;
    c := place();
    draw_spline_segment_linear(c + .{-36, 24}, c + .{36, -24}, 9, INK);
    c = place();
    draw_spline_segment_basis(c + .{-80, 60}, c + .{-40, -50}, c + .{40, 50}, c + .{80, -60}, 9, INK);
    c = place();
    draw_spline_segment_catmull_rom(c + .{-80, 60}, c + .{-36, -20}, c + .{36, 20}, c + .{80, -60}, 9, INK);
    c = place();
    draw_spline_segment_bezier_quadratic(c + .{-36, 30}, c + .{0, -70}, c + .{36, 30}, 9, INK);
    c = place();
    draw_spline_segment_bezier_cubic(c + .{-36, 30}, c + .{-36, -50}, c + .{36, 50}, c + .{36, -30}, 9, INK);
}

draw_shapes :: () {
    next_cell = 0;
    draw_filled();
    draw_gradients();
    draw_thin_outlines();
    draw_thick_outlines(row = 3, size = 38, thick = 6);
    draw_thick_outlines(row = 4, size = 30, thick = -6);
    draw_strokes();
    draw_stroke_segments();
}

main :: () {
    init_window(COLUMNS * CELL, ROWS * CELL, "mrknlib shape gallery");
    defer close_window();
    set_target_fps(60);
    while !window_should_close() {
        reset_temporary_storage();
        begin_drawing();
        draw_background();
        if is_key_down(.SPACE) {
            begin_mode_2d(.{target = .{40, 60}, rotation = 12, zoom = 1.25});
            draw_shapes();
            end_mode_2d();
        } else {
            draw_shapes();
        }
        end_drawing();
    }
}
