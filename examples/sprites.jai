#import "Basic";
mrknlib :: #import "mrknlib";

show_sprites :: () -> string {
    ok, error := mrknlib.open_window("mrknlib sprites", 640, 360);
    if !ok return error;
    defer mrknlib.close_window();

    atlas: mrknlib.Texture;
    atlas, error = mrknlib.load_texture("verification/fixtures/texture.bmp");
    if error return error;
    defer mrknlib.release_texture(atlas);

    while true {
        reset_temporary_storage();
        mrknlib.poll_events();
        if mrknlib.window_should_close() || mrknlib.key_state(.ESCAPE).pressed break;

        owner, start_error := mrknlib.begin_frame(.{17, 24, 39, 255});
        if owner.status == .FAILED return start_error;
        if owner.status == .SKIPPED {
            sleep_milliseconds(16);
            continue;
        }
        defer mrknlib.cancel_frame(owner);
        if !mrknlib.draw_sprite(atlas, .{80, 116}, scale = .{64, 64}) return "Could not draw the atlas.";
        if !mrknlib.draw_sprite(atlas, .{464, 180}, source = .{0, 0, 2, 2}, origin = .{1, 1},
                                scale = .{64, 64}, rotation = 1.5707964, tint = .{128, 255, 255, 255}) {
            return "Could not draw the rotated region.";
        }
        ok, error = mrknlib.end_frame(owner);
        if error return error;
        if !ok sleep_milliseconds(16);
    }
    return "";
}

main :: () {
    error := show_sprites();
    if error {
        print("%\n", error);
        exit(1);
    }
}
