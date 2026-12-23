#import "Basic";
mrknlib :: #import "mrknlib";

load_cabin :: () -> mrknlib.Mesh, string {
    model, error := mrknlib.load_obj("assets/models/cabin.obj");
    if error return .{}, error;
    defer mrknlib.release_model(*model);
    return mrknlib.create_mesh(model.vertices, model.indices);
}

create_facade :: () -> mrknlib.Texture, string {
    red :: mrknlib.Color.{245, 101, 78, 255};
    oak :: mrknlib.Color.{185, 104, 77, 255};
    tan :: mrknlib.Color.{255, 219, 160, 255};
    ink :: mrknlib.Color.{70, 46, 60, 255};
    sea :: mrknlib.Color.{24, 139, 143, 255};
    sun :: mrknlib.Color.{255, 232, 86, 255};
    pixels := mrknlib.Color.[
        red, red, red, red, red, red, red, red, red, red, red, red, red, red, red, red,
        oak, oak, oak, oak, oak, oak, oak, oak, oak, oak, oak, oak, oak, oak, oak, oak,
        tan, tan, ink, ink, ink, ink, tan, tan, ink, ink, ink, ink, ink, ink, ink, tan,
        tan, tan, ink, sea, sea, ink, tan, tan, ink, sun, sun, ink, sun, sun, ink, tan,
        tan, tan, ink, sea, sea, ink, tan, tan, ink, sun, sun, ink, sun, sun, ink, tan,
        tan, tan, ink, sea, sun, ink, tan, tan, ink, ink, ink, ink, ink, ink, ink, tan,
        tan, tan, ink, sea, sea, ink, tan, tan, tan, tan, tan, tan, tan, tan, tan, tan,
        ink, ink, ink, sea, sea, ink, ink, ink, ink, ink, ink, ink, ink, ink, ink, ink
    ];
    return mrknlib.create_texture(16, 8, .{size_of(pixels), xx pixels.data});
}

show_model :: () -> string {
    ok, error := mrknlib.open_window("mrknlib model", 640, 400);
    if !ok return error;
    defer mrknlib.close_window();

    cabin: mrknlib.Mesh;
    cabin, error = load_cabin();
    if error return error;
    defer mrknlib.release_mesh(cabin);

    facade: mrknlib.Texture;
    facade, error = create_facade();
    if error return error;
    defer mrknlib.release_texture(facade);

    font: mrknlib.Font;
    font, error = mrknlib.load_font("assets/fonts/6x13.bdf");
    if error return error;
    defer mrknlib.release_font(font);

    camera := mrknlib.Camera3.{position = .{3, 2.5, 5}, target = .{0, 0, 0}};
    while true {
        reset_temporary_storage();
        mrknlib.poll_events();
        if mrknlib.window_should_close() || mrknlib.key_state(.ESCAPE).pressed break;

        owner, start_error := mrknlib.begin_frame(.{21, 34, 58, 255});
        if owner.status == .FAILED return start_error;
        if owner.status == .SKIPPED {
            sleep_milliseconds(16);
            continue;
        }
        defer mrknlib.cancel_frame(owner);
        ok, error = mrknlib.begin_3d(camera);
        if !ok return error;
        ok, error = mrknlib.draw_mesh(cabin, facade);
        if !ok return error;
        ok, error = mrknlib.draw_triangle_3d(.{-2.25, -1, 1.75}, .{2.25, -1, 1.75},
                                            .{-2.25, -1, -1.75}, .{62, 178, 152, 255});
        if !ok return error;
        ok, error = mrknlib.draw_triangle_3d(.{2.25, -1, 1.75}, .{2.25, -1, -1.75},
                                            .{-2.25, -1, -1.75}, .{28, 130, 122, 255});
        if !ok return error;
        ok, error = mrknlib.end_3d();
        if !ok return error;

        ok, error = mrknlib.draw_sprite(facade, .{20, 20}, scale = .{4, 4});
        if !ok return error;
        ok, error = mrknlib.draw_text(font, "cabin.obj", .{96, 23}, 2);
        if !ok return error;
        ok, error = mrknlib.end_frame(owner);
        if error return error;
        if !ok sleep_milliseconds(16);
    }
    return "";
}

main :: () {
    error := show_model();
    if error {
        print("%\n", error);
        exit(1);
    }
}
