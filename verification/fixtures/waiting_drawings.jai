#import "Basic";
#import "mrknlib";
#import "dxgi";
Win :: #import "Windows";
capture :: #import,dir "capture";

TITLE :: "mrknlib waiting drawings";
WIDTH :: 240;
HEIGHT :: 120;
FACTORY :: Win.GUID.{0x770aae78, 0xf26f, 0x4dba, .[0xa8, 0x29, 0x25, 0x3c, 0x83, 0xd1, 0xb3, 0x87]};
ADAPTER :: Win.GUID.{0x645967a4, 0x1392, 0x4310, .[0xa7, 0x98, 0x80, 0x53, 0xce, 0x3e, 0x93, 0xfd]};
PICTURES :: 64;
PICTURE_EDGE :: 1024;
PICTURE_BYTES :: PICTURE_EDGE * PICTURE_EDGE * size_of(Color);

check :: (ok: bool, action: string) {
    if ok return;
    print("FAIL %\n", action);
    close_window();
    exit(1);
}

check_rejected :: (ok: bool, error: string, expected: string) {
    check(!ok && error == expected, tprint("expected the error '%', got '%'", expected, error));
}

load_target :: (width: s32, height: s32) -> RenderTexture2D {
    target, error := load_render_texture(width, height);
    check(is_render_texture_valid(target), error);
    return target;
}

fill :: (texture: Texture2D, color: Color) {
    colors: [4] Color;
    for * colors it.* = color;
    ok, error := update_texture(texture, .{size_of(type_of(colors)), cast(*u8) colors.data});
    check(ok, error);
}

check_picture :: (texture: Texture2D, expected: [] Color, name: string) {
    image, error := load_image_from_texture(texture);
    check(!error && image.data.count == expected.count * size_of(Color), error);
    defer unload_image(image);
    colors := cast(*Color) image.data.data;
    for expected {
        actual := colors[it_index];
        check(memcmp(*actual, *it, size_of(Color)) == 0, tprint("% pixel % is %, expected %", name, it_index, actual, it));
    }
}

Change :: enum { UPDATE; MIPMAPS; DRAW_AND_READ; }

draw_small :: (picture: Texture2D, x: float32) {
    ok, error := draw_texture(picture, .{0, 0, 2, 2}, .{x, 0, 1, 1}, .{}, 0);
    check(ok, error);
}

check_moments :: (picture: *Texture2D, drawn: RenderTexture2D, change: Change, in_frame: bool) {
    shown := load_target(2, 1);
    fill(picture.*, RED);
    if change == .MIPMAPS {
        ok, error := gen_texture_mipmaps(picture);
        check(ok, error);
        ok, error = set_texture_filter(picture.*, .POINT);
        check(ok, error);
        fill(picture.*, BLUE);
    }
    if in_frame begin_drawing();
    begin_texture_mode(shown);
    draw_small(picture.*, 0);
    if change == {
        case .UPDATE;
            fill(picture.*, BLUE);
        case .MIPMAPS;
            ok, error := gen_texture_mipmaps(picture);
            check(ok, error);
        case .DRAW_AND_READ;
            end_texture_mode();
            begin_texture_mode(drawn);
            clear_background(BLUE);
            end_texture_mode();
            check_picture(picture.*, .[BLUE, BLUE, BLUE, BLUE], "picture read between two drawings");
            begin_texture_mode(shown);
    }
    draw_small(picture.*, 1);
    end_texture_mode();
    if in_frame {
        ok, error := end_drawing();
        check(ok, error);
    }
    check_picture(shown.texture, .[RED, BLUE], tprint("% in a frame % with a render texture %", change, in_frame, drawn.id != 0));
    unload_render_texture(shown);
}

check_every_moment :: () {
    for in_frame: bool.[false, true] {
        for change: Change.[.UPDATE, .MIPMAPS, .DRAW_AND_READ] {
            target := load_target(2, 2);
            check_moments(*target.texture, target, change, in_frame);
            unload_render_texture(target);
            if change == .DRAW_AND_READ continue;
            pixels: [4] Color;
            texture, error := load_texture_from_image(.{width = 2, height = 2, data = .{size_of(type_of(pixels)), cast(*u8) pixels.data}});
            check(is_texture_valid(texture), error);
            check_moments(*texture, .{}, change, in_frame);
            unload_texture(texture);
        }
    }
}

start_blue :: (target: RenderTexture2D) -> FrameOwner {
    fill(target.texture, RED);
    owner, error := begin_frame(BLACK);
    check(owner.status == .READY, error);
    begin_texture_mode(target);
    clear_background(BLUE);
    end_texture_mode();
    return owner;
}

check_refused_calls :: () {
    SHOWN :: "The window already shows this render texture in the current frame. Change it after end_drawing().";
    target := load_target(2, 2);
    owner := start_blue(target);
    draw_texture(target.texture, 0, 0);
    green: [4] Color;
    ok, error := update_texture(target.texture, .{size_of(type_of(green)), cast(*u8) green.data});
    check_rejected(ok, error, SHOWN);
    ok, error = gen_texture_mipmaps(*target.texture);
    check_rejected(ok, error, SHOWN);
    check(cancel_frame(owner), "cancel the frame after refused calls");
    check_picture(target.texture, .[RED, RED, RED, RED], "render texture after refused calls");

    owner = start_blue(target);
    check_picture(target.texture, .[BLUE, BLUE, BLUE, BLUE], "render texture read within a frame");
    check(cancel_frame(owner), "cancel the frame after reading");
    check_picture(target.texture, .[BLUE, BLUE, BLUE, BLUE], "render texture after a cancelled frame");
    unload_render_texture(target);
}

used_video_memory :: () -> u64 {
    factory: *IDXGIFactory1;
    check(CreateDXGIFactory2(0, FACTORY, xx *factory) >= 0, "list the graphics cards");
    defer Win.IUnknown_Release(xx factory);
    used: u64;
    for card: 0..15 {
        adapter: *IDXGIAdapter1;
        if IDXGIFactory1_EnumAdapters1(factory, xx card, *adapter) < 0 break;
        defer Win.IUnknown_Release(xx adapter);
        adapter3: *IDXGIAdapter3;
        iid := ADAPTER;
        if Win.IUnknown_QueryInterface(xx adapter, *iid, xx *adapter3) < 0 continue;
        defer Win.IUnknown_Release(xx adapter3);
        memory: DXGI_QUERY_VIDEO_MEMORY_INFO;
        check(IDXGIAdapter3_QueryVideoMemoryInfo(adapter3, 0, .LOCAL, *memory) >= 0, "read the used video memory");
        used += memory.CurrentUsage;
    }
    return used;
}

draw_and_unload_picture :: (red: u8) {
    target := load_target(PICTURE_EDGE, PICTURE_EDGE);
    begin_texture_mode(target);
    clear_background(.{red, 0, 0, 255});
    end_texture_mode();
    image, error := load_image_from_texture(target.texture);
    check(!error && image.data[0] == red, error);
    unload_image(image);
    unload_render_texture(target);
}

check_unloaded_pictures :: () {
    draw_and_unload_picture(0);
    before := used_video_memory();
    for 1..PICTURES draw_and_unload_picture(xx it);
    grown := cast(s64) used_video_memory() - cast(s64) before;
    print("% unloaded pictures of % bytes leave % bytes\n", PICTURES, PICTURE_BYTES, grown);
    check(grown < PICTURES * PICTURE_BYTES / 4, "free the memory of unloaded pictures before the first frame");
}

draw_cell :: (texture: Texture2D, x: float32) {
    ok, error := draw_texture(texture, .{2, 0, 1, 1}, .{x, 0, 80, HEIGHT}, .{}, 0);
    check(ok, error);
}

check_settings :: (directory: string) {
    pixels := Color.[RED, BLUE];
    texture, error := load_texture_from_image(.{width = 2, height = 1, data = .{size_of(type_of(pixels)), cast(*u8) pixels.data}});
    check(is_texture_valid(texture), error);
    other := load_target(2, 1);
    for 1..3 {
        begin_drawing();
        set_texture_wrap(texture, .REPEAT);
        draw_cell(texture, 0);
        begin_texture_mode(other);
        clear_background(BLANK);
        set_texture_wrap(texture, .CLAMP);
        end_texture_mode();
        check_picture(other.texture, .[BLANK, BLANK], "other render texture");
        draw_cell(texture, 80);
        set_texture_wrap(texture, .REPEAT);
        draw_cell(texture, 160);
        ok:, error = end_drawing();
        check(ok, error);
        reset_temporary_storage();
    }
    file := tprint("%/settings.bmp", directory);
    check(capture.check_image(TITLE, file, WIDTH, HEIGHT, expected), file);
}

expected :: (x: s64, y: s64) -> [3] u8 {
    color := ifx x >= 80 && x < 160 then BLUE else RED;
    return .[color.r, color.g, color.b];
}

main :: () {
    args := get_command_line_arguments();
    defer free(args.data);
    check(args.count == 2, "usage: waiting_drawings.exe OUTPUT_DIRECTORY");
    check(Win.SetEnvironmentVariableA("SDL_WINDOW_ACTIVATE_WHEN_SHOWN", "0") != 0, "disable window activation");
    ok, error := init_window(WIDTH, HEIGHT, TITLE);
    check(ok, error);
    check_unloaded_pictures();
    check_every_moment();
    check_refused_calls();
    check_settings(args[1]);
    close_window();
    print("PASS waiting drawings\n");
}
