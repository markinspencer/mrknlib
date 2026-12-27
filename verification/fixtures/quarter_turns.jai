#import "Basic";
#import "mrknlib";
Win :: #import "Windows";
capture :: #import,dir "capture";

TITLE :: "mrknlib quarter turns";
WIDTH :: 400;
HEIGHT :: 280;
CELL :: 40;
ANGLES :: float32.[0, 90, 180, 270, -90, -180, -270, 360, 450, 540];
PAPER :: Color.{12, 18, 30, 255};
CORNERS :: Color.[RED, GREEN, BLUE, GOLD];
F_ROWS :: u8.[0, 0xfc, 0x80, 0x80, 0xf8, 0x80, 0x80, 0x80, 0, 0];

Row :: enum {
    RECTANGLE;
    BOTH_SIDES_NEGATIVE;
    ONE_SIDE_NEGATIVE;
    TEXTURE;
    MIRRORED_ACROSS;
    MIRRORED_DOWN;
    TEXT;
}

check :: (ok: bool, action: string) {
    if ok return;
    print("FAIL %\n", action);
    close_window();
    exit(1);
}

rgb :: (color: Color) -> [3] u8 {
    return .[color.r, color.g, color.b];
}

turned_back :: (x: float32, y: float32, quarters: s64) -> float32, float32 {
    if quarters & 3 == {
        case 1; return y, -x;
        case 2; return -x, -y;
        case 3; return -y, x;
    }
    return x, y;
}

in_letter :: (x: float32, y: float32, pixel: float32) -> bool {
    column, row := x / pixel, y / pixel;
    if column < 0 || row < 0 || column >= 6 || row >= 10 return false;
    return (F_ROWS[cast(s64) row] & (0x80 >> cast(s64) column)) != 0;
}

cell_color :: (row: Row, x: float32, y: float32) -> Color {
    if row == .TEXT return ifx in_letter(x + 6, y + 10, 2) then WHITE else PAPER;
    if row == .ONE_SIDE_NEGATIVE return PAPER;
    if x < -12 || x >= 12 || y < -6 || y >= 6 return PAPER;
    if row == .RECTANGLE || row == .BOTH_SIDES_NEGATIVE return RED;
    right, below := x >= 0, y >= 0;
    if row == .MIRRORED_ACROSS right = !right;
    if row == .MIRRORED_DOWN below = !below;
    return CORNERS[(cast(s64) below) * 2 + cast(s64) right];
}

cells :: (x: s64, y: s64) -> [3] u8 {
    from_center :: (value: s64) -> float32 #expand {
        return cast(float32) (value % CELL) + 0.5 - CELL / 2;
    }
    quarters := cast(s64) (ANGLES[x / CELL] / 90);
    across, down := turned_back(from_center(x), from_center(y), quarters);
    return rgb(cell_color(cast(Row) (y / CELL), across, down));
}

LARGE_PIXEL :: 257;
LARGE_AT :: Vector2.{317, 554};

large_letter :: (x: s64, y: s64) -> [3] u8 {
    across, down := LARGE_AT.x - x - 0.5, LARGE_AT.y - y - 0.5;
    return rgb(ifx in_letter(across, down, LARGE_PIXEL) then WHITE else PAPER);
}

draw_cells :: (texture: Texture2D) {
    for angle, column: ANGLES for row: Row.RECTANGLE..Row.TEXT {
        center := Vector2.{xx (column * CELL + CELL / 2), xx (cast(s64) row * CELL + CELL / 2)};
        dest := Rectangle.{center.x, center.y, 24, 12};
        middle := Vector2.{12, 6};
        ok: bool;
        error: string;
        if row == {
            case .RECTANGLE;       ok, error = draw_rectangle(dest, middle, angle, RED);
            case .BOTH_SIDES_NEGATIVE;
                ok, error = draw_rectangle(.{center.x, center.y, -24, -12}, .{-12, -6}, angle, RED);
            case .ONE_SIDE_NEGATIVE;
                ok, error = draw_rectangle(.{center.x, center.y, -24, 12}, .{-12, 6}, angle, RED);
                check(ok, error);
                ok, error = draw_rectangle(.{center.x, center.y, 24, -12}, .{12, -6}, angle, RED);
            case .TEXTURE;         ok, error = draw_texture(texture, .{0, 0, 2, 2}, dest, middle, angle);
            case .MIRRORED_ACROSS; ok, error = draw_texture(texture, .{0, 0, -2, 2}, dest, middle, angle);
            case .MIRRORED_DOWN;   ok, error = draw_texture(texture, .{0, 0, 2, -2}, dest, middle, angle);
            case .TEXT;            ok, error = draw_text(get_font_default(), "F", center, .{6, 10}, angle, 20, 0, WHITE);
        }
        check(ok, error);
    }
}

main :: () {
    args := get_command_line_arguments();
    defer free(args.data);
    check(args.count == 2, "usage: quarter-turns.exe OUTPUT_DIRECTORY");
    check(Win.SetEnvironmentVariableA("SDL_WINDOW_ACTIVATE_WHEN_SHOWN", "0") != 0, "disable window activation");
    ok, error := init_window(WIDTH, HEIGHT, TITLE);
    check(ok, error);
    corners := CORNERS;
    texture:, error = load_texture_from_image(.{data = .{size_of(type_of(corners)), cast(*u8) corners.data}, width = 2, height = 2});
    check(is_texture_valid(texture), error);

    for large: bool.[false, true] {
        for 1..3 {
            begin_drawing();
            clear_background(PAPER);
            if large {
                ok, error = draw_text(get_font_default(), "F", LARGE_AT, .{}, 180, 10 * LARGE_PIXEL, 0, WHITE);
                check(ok, error);
            } else draw_cells(texture);
            ok, error = end_drawing();
            check(ok, error);
        }
        file := tprint("%/%.bmp", args[1], ifx large then "large" else "cells");
        check(capture.check_image(TITLE, file, WIDTH, HEIGHT, ifx large then large_letter else cells), file);
    }
    close_window();
    print("PASS quarter turns\n");
}
