#import "Basic";
#import "mrknlib";
Win :: #import "Windows";
capture :: #import,dir "capture";

TITLE :: "mrknlib whole numbers";
WIDTH :: 240;
HEIGHT :: 160;
PANEL_WIDTH :: 40;
PANEL_HEIGHT :: 32;
CELL :: 8;
PAST :: 0x1_0000_0000;
PAPER :: Color.{20, 30, 40, 255};
TILE :: Color.[RED, GREEN, BLUE, WHITE];

Panel :: struct {
    target: RenderTexture2D;
    image: Image;
    texture: Texture2D;
}

check :: (ok: bool, action: string) {
    if ok return;
    print("FAIL %\n", action);
    close_window();
    exit(1);
}

check_error :: (error: string, expected: string) {
    check(error == expected, tprint("expected the error '%', got '%'", expected, error));
}

tile_image :: () -> Image {
    return .{data = .{size_of(type_of(TILE)), cast(*u8) TILE.data}, width = 2, height = 2};
}

require_equal_circles :: (by_number: Image, by_vector: Image) {
    same := cast(string) by_number.data == cast(string) by_vector.data;
    check(same, "image_draw_circle draws another circle for whole numbers than for a Vector2");
    unload_image(by_number);
    unload_image(by_vector);
}

draw_literals :: (panel: *Panel, tile: Texture2D) {
    draw_rectangle(-4, -3, 10, 8, RED);
    draw_line(10, 2, 20, 2, GREEN);
    draw_pixel(24, 2, BLUE);
    draw_texture(tile, 28, 2, WHITE);
    draw_circle(12, 20, 6, YELLOW);
    draw_text("!", 28, 12, 10, WHITE);

    image_draw_rectangle(*panel.image, -4, -3, 10, 8, RED);
    image_draw_line(*panel.image, 10, 2, 20, 2, GREEN);
    image_draw_pixel(*panel.image, 24, 2, BLUE);
    image_draw_image(*panel.image, tile_image(), 28, 2, WHITE);
    image_draw_rectangle_lines(*panel.image, 6, 14, 12, 12, YELLOW);
    by_number, by_vector := gen_image_color(12, 12, BLANK), gen_image_color(12, 12, BLANK);
    image_draw_circle(*by_number, 2, 5, 4, RED);
    image_draw_circle(*by_vector, .{2, 5}, 4, RED);
    require_equal_circles(by_number, by_vector);

    check(get_random_value(-3, -3) == -3, "a range of one literal has another value");
}

draw_variables :: (panel: *Panel, tile: Texture2D, $X: Type, $Y: Type) {
    left: X = -4;  top: Y = -3;  width: X = 10;  height: Y = 8;
    start_x: X = 10;  start_y: Y = 2;  end_x: Y = 20;  end_y: X = 2;
    pixel_x: X = 24;  pixel_y: Y = 2;
    tile_x: X = 28;  tile_y: Y = 2;
    center_x: X = 12;  center_y: Y = 20;
    text_x: X = 28;  text_y: Y = 12;  text_size: X = 10;
    draw_rectangle(left, top, width, height, RED);
    draw_line(start_x, start_y, end_x, end_y, GREEN);
    draw_pixel(pixel_x, pixel_y, BLUE);
    draw_texture(tile, tile_x, tile_y, WHITE);
    draw_circle(center_x, center_y, 6, YELLOW);
    draw_text("!", text_x, text_y, text_size, WHITE);

    frame_x: X = 6;  frame_y: Y = 14;  edge: Y = 12;  radius: X = 4;
    image_draw_rectangle(*panel.image, left, top, width, height, RED);
    image_draw_line(*panel.image, start_x, start_y, end_x, end_y, GREEN);
    image_draw_pixel(*panel.image, pixel_x, pixel_y, BLUE);
    image_draw_image(*panel.image, tile_image(), tile_x, tile_y, WHITE);
    image_draw_rectangle_lines(*panel.image, frame_x, frame_y, edge, edge, YELLOW);
    by_number, by_vector := gen_image_color(edge, edge, BLANK), gen_image_color(edge, edge, BLANK);
    image_draw_circle(*by_number, start_y, center_x / 2 - 1, radius, RED);
    image_draw_circle(*by_vector, .{2, 5}, radius, RED);
    require_equal_circles(by_number, by_vector);

    check(get_random_value(left, left) == left, "a range of one variable has another value");
    check(get_random_value(left, top) <= top, "a value is above the range of two variables");
}

draw_fractions :: (panel: *Panel, tile: Texture2D) {
    two, ten, wide, x: float32 = 2.75, 10.75, 20.5, 28.25;
    draw_rectangle(xx -4.5, xx -3.25, xx ten, xx 8.5, RED);
    draw_line(xx ten, xx two, xx wide, xx two, GREEN);
    draw_pixel(xx 24.5, xx two, BLUE);
    draw_texture(tile, xx x, xx two, WHITE);
    draw_circle(xx 12.5, xx wide, 6, YELLOW);
    draw_text("!", xx x, xx 12.5, xx ten, WHITE);

    image_draw_rectangle(*panel.image, xx -4.5, xx -3.25, xx ten, xx 8.5, RED);
    image_draw_line(*panel.image, xx ten, xx two, xx wide, xx two, GREEN);
    image_draw_pixel(*panel.image, xx 24.5, xx two, BLUE);
    image_draw_image(*panel.image, tile_image(), xx x, xx two, WHITE);
    image_draw_rectangle_lines(*panel.image, xx 6.5, xx 14.5, xx 12.5, xx 12.5, YELLOW);
    by_number, by_vector := gen_image_color(xx 12.5, 12, BLANK), gen_image_color(12, xx 12.5, BLANK);
    image_draw_circle(*by_number, xx two, xx 5.5, xx 4.5, RED);
    image_draw_circle(*by_vector, .{2, 5}, xx 4.5, RED);
    require_equal_circles(by_number, by_vector);

    check(get_random_value(xx two, xx two) == 2, "a range of one fraction has another value");
}

open_panel :: () -> Panel {
    panel: Panel;
    error: string;
    panel.target, error = load_render_texture(PANEL_WIDTH, PANEL_HEIGHT);
    check(!error, error);
    panel.image, error = gen_image_color(PANEL_WIDTH, PANEL_HEIGHT, PAPER);
    check(!error, error);
    return panel;
}

draw_panels :: (panels: *[6] Panel, tile: Texture2D) {
    for * panels.* {
        ok, error := begin_texture_mode(it.target);
        check(ok, error);
        clear_background(PAPER);
        if it_index == {
            case 0; draw_literals(it, tile);
            case 1; draw_variables(it, tile, s32, s32);
            case 2; draw_variables(it, tile, s64, s64);
            case 3; draw_variables(it, tile, s32, s64);
            case 4; draw_variables(it, tile, s64, s32);
            case 5; draw_fractions(it, tile);
        }
        ok, error = end_texture_mode();
        check(ok, error);
        it.texture, error = load_texture_from_image(it.image);
        check(!error, error);
    }
}

draw_calculated :: (tile: Texture2D) {
    size := 20;
    draw_rectangle(get_screen_width() / 2 - size / 2, get_screen_height() / 2 - size / 2, size, size, ORANGE);
    for 0..9 {
        draw_rectangle(it * CELL, 64, CELL - 2, CELL - 2, BLUE);
        draw_pixel(it * CELL, 72, WHITE);
        draw_line(it * CELL, 75, it * CELL + 4, 75, GREEN);
        draw_circle(it * CELL + 4, 82, 3, YELLOW);
        draw_text("!", it * CELL, 90, 10, WHITE);
        draw_texture(tile, it * CELL, 102, WHITE);
    }
}

draw_texture_forms :: (tile: Texture2D) {
    x32: s32 = 100;
    x: float32 = 100;
    y := 64;
    place :: (index: s64) -> Vector2 { return .{100, cast(float32) (64 + index * 2)}; }
    whole := Rectangle.{0, 0, 2, 2};
    draw_texture(tile, 100, 64);
    draw_texture(tile, x32, y + 2);
    draw_texture(tile, y + 36, x32 - 32);
    draw_texture(tile, xx x, xx 70.0);
    draw_texture(tile, 100, xx 72.0);
    draw_texture(tile, y + 36, xx 74.0);
    draw_texture(tile, xx y + 36, xx y + 12);
    draw_texture(tile, xx x, xx 78.0, WHITE);
    draw_texture(tile, xx x, xx 80.0, tint = WHITE);
    draw_texture(tile, place(9));
    draw_texture(tile, place(10), WHITE);
    draw_texture(tile, .{x, 86});
    draw_texture(tile, .{x, 88}, WHITE);
    draw_texture(tile, .{x, 90}, .{255, 255, 255, 255});
    draw_texture(tile, place(14), 0, 1);
    draw_texture(tile, .{100, 94}, 0, 1);
    draw_texture(tile, .{0, 0, 2, 2}, .{100, 96});
    draw_texture(tile, whole, place(17), WHITE);
    draw_texture(tile, whole, .{100, 100, 2, 2}, .{}, 0);
}

draw_past_32_bits :: (tile: Texture2D) {
    draw_rectangle(-PAST, 112, 2 * PAST, 4, GREEN);
    draw_line(-PAST, 120, PAST, 120, WHITE);
    ok, error := begin_scissor_mode(-PAST, 124, PAST + 100, 4);
    check(ok == (renderer_info().backend == .VULKAN), error);
    if ok draw_rectangle(0, 120, WIDTH, 20, ORANGE);
    else  draw_rectangle(0, 124, 100, 4, ORANGE);
    end_scissor_mode();

    draw_rectangle(PAST + 4, 136, 10, 10, MAGENTA);
    draw_rectangle(4, PAST + 136, 10, 10, MAGENTA);
    draw_rectangle_lines(PAST + 20, 136, 10, 10, MAGENTA);
    draw_rectangle_gradient_v(PAST + 36, 136, 10, 10, MAGENTA, MAGENTA);
    draw_rectangle_gradient_h(PAST + 52, 136, 10, 10, MAGENTA, MAGENTA);
    draw_pixel(PAST + 70, 136, MAGENTA);
    draw_line(PAST + 80, 136, PAST + 90, 136, MAGENTA);
    draw_circle(PAST + 104, 142, 6, MAGENTA);
    draw_circle_lines(PAST + 120, 142, 6, MAGENTA);
    draw_ellipse(PAST + 136, 142, 6, 4, MAGENTA);
    draw_ellipse_lines(PAST + 152, 142, 6, 4, MAGENTA);
    draw_text("!", PAST + 164, 136, 10, MAGENTA);
    draw_texture(tile, PAST + 172, 136, MAGENTA);
    draw_fps(PAST + 180, 136);
}

panel_color :: (x: s64, y: s64) -> Color {
    inside :: (left: s64, top: s64, width: s64, height: s64) -> bool #expand {
        return x >= left && y >= top && x < left + width && y < top + height;
    }
    is_image := y >= PANEL_HEIGHT;
    row := y % PANEL_HEIGHT;
    if x < 6 && row < 5 return RED;
    if row == 2 && x >= 10 && x < ifx is_image then 21 else 20 return GREEN;
    if row == 2 && x == 24 return BLUE;
    if x >= 28 && x < 30 && row >= 2 && row < 4 return TILE[(row - 2) * 2 + x - 28];
    if is_image {
        y = row;
        if inside(6, 14, 12, 12) && !inside(7, 15, 10, 10) return YELLOW;
        return PAPER;
    }
    if in_circle(x - 12, row - 20, 6) return YELLOW;
    if x == 28 && in_mark(row - 12) return WHITE;
    return PAPER;
}

in_circle :: (x: s64, y: s64, radius: float64) -> bool {
    return (x + 0.5) * (x + 0.5) + (y + 0.5) * (y + 0.5) <= radius * radius;
}

in_mark :: (row: s64) -> bool {
    return (row >= 0 && row < 6) || row == 7;
}

calculated_color :: (x: s64, y: s64) -> Color {
    if x >= 100 && x < 102 && y < 102 return TILE[(y % 2) * 2 + x - 100];
    if x >= 110 && x < 130 && y >= 70 && y < 90 return ORANGE;
    if y >= 112 && y < 116 return GREEN;
    if y == 120 return WHITE;
    if y >= 124 && y < 128 && x < 100 return ORANGE;
    if x >= 10 * CELL return PAPER;
    column := x % CELL;
    if y >= 64 && y < 70 && column < 6 return BLUE;
    if y == 72 && column == 0 return WHITE;
    if y == 75 && column < 4 return GREEN;
    if in_circle(column - 4, y - 82, 3) return YELLOW;
    if column == 0 && in_mark(y - 90) return WHITE;
    if column < 2 && y >= 102 && y < 104 return TILE[(y - 102) * 2 + column];
    return PAPER;
}

expected :: (x: s64, y: s64) -> [3] u8 {
    color := ifx y < 2 * PANEL_HEIGHT then panel_color(x % PANEL_WIDTH, y) else calculated_color(x, y);
    return .[color.r, color.g, color.b];
}

check_images_past_32_bits :: () {
    TOO_LARGE :: "The pixels of an image must fit in 2147483647 bytes.";
    _, error := gen_image_color(PAST + 8, 8, RED);
    check_error(error, TOO_LARGE);
    _, error = gen_image_checked(8, PAST + 8, 2, 2, RED, BLUE);
    check_error(error, TOO_LARGE);
    _, error = get_pixel_data_size(PAST + 4, PAST + 4, .COMPRESSED_ASTC_8x8_RGBA);
    check_error(error, TOO_LARGE);
    _, error = load_image_raw("missing.raw", 8, PAST + 8, .UNCOMPRESSED_GRAYSCALE);
    check_error(error, TOO_LARGE);

    image := gen_image_color(8, 4, PAPER);
    defer unload_image(image);
    untouched := image_copy(image);
    defer unload_image(untouched);
    ok:, error = image_resize(*image, PAST + 8, 8);
    check_error(error, TOO_LARGE);
    ok, error = image_resize_canvas(*image, 8, PAST + 8);
    check_error(error, TOO_LARGE);
    _, error = get_image_color(image, PAST, 0);
    check_error(error, "The pixel lies outside the image.");
    _, error = image_from_channel(image, PAST);
    check_error(error, "Choose channel 0 for red, 1 for green, 2 for blue or 3 for alpha.");
    _, found := image_row(image, PAST);
    check(!found, "an image has a row past 32 bits");
    _, found = image_level(image, PAST);
    check(!found, "an image has a mip level past 32 bits");

    image_draw_rectangle(*image, PAST, 0, 4, 4, RED);
    image_draw_rectangle_lines(*image, 0, PAST, 4, 4, RED);
    image_draw_pixel(*image, PAST + 1, 1, RED);
    image_draw_line(*image, PAST, 0, PAST + 4, 0, RED);
    image_draw_circle(*image, PAST + 4, 2, 2, RED);
    image_draw_circle_lines(*image, PAST + 4, 2, 2, RED);
    image_draw_image(*image, tile_image(), PAST + 1, 1, WHITE);
    check(cast(string) image.data == cast(string) untouched.data, "drawing past 32 bits changed an image");

    image_draw_rectangle(*image, -PAST, 1, PAST + 3, 2, RED);
    for y: 0..3 for x: 0..7 {
        wanted := ifx x < 3 && y >= 1 && y < 3 then RED else PAPER;
        check(get_image_color(image, x, y) == wanted, tprint("pixel (%, %) of a wide rectangle is not %", x, y, wanted));
    }
    ok, error = image_resize_canvas(*image, 8, 4, PAST, 0, BLUE);
    check(ok && get_image_color(image, 0, 0) == BLUE && get_image_color(image, 7, 3) == BLUE, "an image moved past 32 bits stays visible");
    ok, error = image_color_brightness(*image, PAST);
    check(ok && get_image_color(image, 0, 0) == WHITE, "a brightness past 32 bits is not the highest");
}

check_turns_past_32_bits :: () {
    EQUAL_ANGLE :: 256;
    #assert PAST % 360 == EQUAL_ANGLE;
    turned, expected := gen_image_color(16, 4, RED), gen_image_color(16, 4, RED);
    ok, error := image_rotate(*turned, PAST);
    check(ok, error);
    image_rotate(*expected, EQUAL_ANGLE);
    check(turned.width == expected.width && cast(string) turned.data == cast(string) expected.data, "an image turned past 32 bits has another angle");
    unload_image(turned);
    unload_image(expected);

    turned = gen_image_gradient_linear(16, 16, PAST, RED, BLUE);
    expected = gen_image_gradient_linear(16, 16, EQUAL_ANGLE, RED, BLUE);
    check(cast(string) turned.data == cast(string) expected.data, "a gradient turned past 32 bits has another angle");
    unload_image(turned);
    unload_image(expected);
}

check_window_past_32_bits :: () {
    for s64.[PAST + 8, -PAST - 8] {
        value := get_random_value(it, it);
        check(value == ifx it > 0 then 0x7fff_ffff else -0x8000_0000, tprint("the limit % gives %", it, value));
    }
    check(!get_monitor_width(PAST) && !get_monitor_name(PAST), "a monitor past 32 bits has a size");
    ok, error := set_window_monitor(PAST);
    check(!ok && error, "the window moves to a monitor past 32 bits");
    check(measure_text("!!!!!!!!!!", PAST) == 0x7fff_ffff, "a text wider than 32 bits has another width");

    target:, error = load_render_texture(PAST + 8, 8);
    check(!target.id && error, "a render texture is larger than 32 bits");
    _, error = load_font("assets/fonts/noto-sans/NotoSans-Regular.ttf", PAST + 20);
    check_error(error, "Could not load assets/fonts/noto-sans/NotoSans-Regular.ttf. TrueType size must be 1 to 64 pixels.");
    ok, error = set_window_size(PAST + 100, 100);
    check(get_screen_width() != 100, "a window size past 32 bits starts again at 0");
    set_window_position(PAST + 50, 60);
    check(get_window_position().x != 50, "a window position past 32 bits starts again at 0");
    set_window_position(50, 60);
}

open_fixture_window :: () {
    width: s64 = WIDTH;
    height: s32 = HEIGHT;
    ok, error := init_window(width + 60, height + 20, TITLE);
    check(ok, error);
    check(get_screen_width() == WIDTH + 60 && get_screen_height() == HEIGHT + 20, "init_window opened another size");
}

return_to_size :: () {
    width: s64 = WIDTH;
    height: s32 = HEIGHT;
    ok, error := set_window_size(width, height);
    check(ok, error);
    check(get_screen_width() == WIDTH && get_screen_height() == HEIGHT, "set_window_size set another size");
}

main :: () {
    args := get_command_line_arguments();
    defer free(args.data);
    check(args.count == 2, "usage: whole_numbers.exe OUTPUT_DIRECTORY");
    check(Win.SetEnvironmentVariableA("SDL_WINDOW_ACTIVATE_WHEN_SHOWN", "0") != 0, "disable window activation");
    check_images_past_32_bits();
    check_turns_past_32_bits();
    open_fixture_window();
    check_window_past_32_bits();
    return_to_size();

    tile, error := load_texture_from_image(tile_image());
    check(!error, error);
    panels: [6] Panel;
    for * panels it.* = open_panel();
    draw_panels(*panels, tile);
    for 1..3 {
        begin_drawing();
        clear_background(PAPER);
        for panels {
            draw_texture(it.target.texture, it_index * PANEL_WIDTH, 0, WHITE);
            draw_texture(it.texture, it_index * PANEL_WIDTH, PANEL_HEIGHT, WHITE);
        }
        draw_calculated(tile);
        draw_texture_forms(tile);
        draw_past_32_bits(tile);
        ok:, error = end_drawing();
        check(ok, error);
    }
    file := tprint("%/whole-numbers.bmp", args[1]);
    check(capture.check_image(TITLE, file, WIDTH, HEIGHT, expected), file);
    for panels unload_image(it.image);
    close_window();
    print("PASS whole numbers\n");
}
