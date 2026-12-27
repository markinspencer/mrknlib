#import "Basic";
#import "String";
Win :: #import "Windows";
mrknlib :: #import "mrknlib";
capture :: #import,dir "capture";
#load "renderer_check.jai";

Instance :: mrknlib.Mesh_Instance;
Color :: mrknlib.Color;
RGB :: [3] u8;
QUAD :: mrknlib.Mesh_Vertex.[
    .{.{-1, -1, 0}, .{0, 1}}, .{.{1, -1, 0}, .{1, 1}},
    .{.{ 1,  1, 0}, .{1, 0}}, .{.{-1, 1, 0}, .{0, 0}}
];

check :: (ok: bool, action: string) {
    if ok return;
    print("FAIL %\n", action);
    mrknlib.close_window();
    exit(1);
}

expected :: (column: s64, row: s64, eye: s64) -> RGB {
    x := column - 128;
    y := 127 - row;
    if y == 79 && -24 <= x + 2*eye && x + 2*eye < 24 return .[251, 146, 60];
    if y == -81 && -24 <= x + eye/2 && x + eye/2 < 24 return .[56, 120, 248];
    if -108 <= y && y < -100 && -4 <= x + eye/2 && x + eye/2 < 4 return .[252, 216, 72];
    if 56 <= y && y < 72 && -72 <= x + 2*eye && x + 2*eye < -56 return .[252, 216, 72];
    if -64 <= y && y < -32 {
        height := -2*y - 1;
        if (-16-eye)*height < 32*(2*x+1) && 32*(2*x+1) < (16-eye)*height return .[96, 224, 128];
    }

    x += eye;
    if (x < -127 || x >= 127) && 24 <= y && y < 40 return .[251, 146, 60];
    if (x < -128 || x >= 128) && -8 <= y && y < 8 return .[252, 216, 72];
    if (x < -129 || x >= 129) && -40 <= y && y < -24 return .[224, 88, 160];
    if (y == -128 || y == 127) && 24 <= x && x < 40 return .[56, 120, 248];
    if -32 <= y && y < 32 && -96 <= x && x < -32 && (x < -34 || y < 30) return .[88, 96, 112];
    if -24 <= y && y < 24 {
        if 40 <= x && x < 64 return .[45, 212, 191];
        if 64 <= x && x < 76 return .[169, 96, 224];
    }
    return .[17, 24, 39];
}

left   :: (x: s64, y: s64) -> RGB { return expected(x, y, -8); }
center :: (x: s64, y: s64) -> RGB { return expected(x, y, 0); }
right  :: (x: s64, y: s64) -> RGB { return expected(x, y, 8); }
rolled :: (x: s64, y: s64) -> RGB { return expected(255-y, x, 0); }

View :: struct {
    name: string;
    eye: float32;
    up: mrknlib.Vector3;
    pixel: (x: s64, y: s64) -> RGB;
    culled_draws: s64;
}

panel :: (x: float32, y: float32, tint: Color, depth: float32 = 128, half: float32 = 8) -> Instance {
    return .{.{x_axis = .{half, 0, 0}, y_axis = .{0, half, 0}, offset = .{x, y, -depth}}, tint};
}

main :: () {
    args := get_command_line_arguments();
    defer free(args.data);
    check(args.count == 2, "usage: frustum.exe OUTPUT_DIRECTORY");
    title := sprint("mrknlib frustum %", Win.GetCurrentProcessId());
    defer free(title);
    check(Win.SetEnvironmentVariableA("SDL_WINDOW_ACTIVATE_WHEN_SHOWN", "0") != 0, "disable window activation");
    mrknlib.set_config_flags(.WINDOW_RESIZABLE);
    ok, error := mrknlib.init_window(256, 256, title);
    check(ok && !error, error);
    check(mrknlib.set_clip_planes(64, 256), "set clip planes");
    print("ready %\n", title);
    mesh, mesh_error := mrknlib.create_mesh(QUAD, u32.[0, 1, 2, 0, 2, 3]);
    check(mesh.id && !mesh_error, mesh_error);
    white, texture_error := mrknlib.load_texture_from_image(.{data = u8.[255, 255, 255, 255], width = 1, height = 1});
    check(white.id && !texture_error, texture_error);

    pink := Color.{224, 88, 160, 255};
    gold := Color.{252, 216, 72, 255};
    orange := Color.{251, 146, 60, 255};
    blue := Color.{56, 120, 248, 255};
    outside := Instance.[
        panel(-137, -32, pink), panel(137, -32, pink),
        panel(-32, -137, pink), panel(-32, 137, pink),
        panel(0, 0, pink, 63), panel(0, 0, pink, 257), panel(0, 0, pink, -128)
    ];
    touches := Instance.[
        panel(-136, 0, gold), panel(136, 0, gold),
        panel(0, -136, gold), panel(0, 136, gold),
        panel(-32, 32, gold, 64, 4), panel(0, -208, gold, 256)
    ];
    slivers := Instance.[
        panel(-135, 32, orange), panel(135, 32, orange),
        panel(32, -135, blue), panel(32, 135, blue),
        .{.{x_axis = .{12, 0, 0}, y_axis = .{0, 0, 32}, offset = .{0, 40, -33}}, orange},
        .{.{x_axis = .{48, 0, 0}, y_axis = .{0, 0, -64}, offset = .{0, -160, -316}}, blue}
    ];
    crossing := Instance.[
        .{.{x_axis = .{16, 0, 0}, y_axis = .{0, 0, -96}, offset = .{0, -32, -32}}, .{96, 224, 128, 255}},
        .{.{x_axis = .{-8, 0, 0}, offset = .{0, 0, -128}}, pink},
        .{.{x_axis = .{}, offset = .{0, 0, -128}}, pink}
    ];

    split: [2049] Instance;
    for 0..1022 {
        x := cast(float32) (2*(it % 32) - 95);
        y := cast(float32) (2*(it / 32) - 31);
        split[2*it] = panel(x, y, .{88, 96, 112, 255}, half = 1);
        split[2*it+1] = outside[6];
    }
    split[2046] = .{.{x_axis = .{12, 0, 0}, y_axis = .{0, 24, 0}, offset = .{64, 0, -128}}, .{169, 96, 224, 255}};
    split[2047] = outside[6];
    split[2048] = .{.{x_axis = .{0, 24, 0}, y_axis = .{-12, 0, 0}, offset = .{52, 0, -128}}, .{45, 212, 191, 255}};
    groups: [][] Instance = .[outside, touches, slivers, crossing, split];
    path := View.[
        .{"left",  -8, .{0, 1, 0}, left,   6},
        .{"center", 0, .{0, 1, 0}, center, 5},
        .{"right",  8, .{0, 1, 0}, right,  6},
        .{"rolled", 0, .{1, 0, 0}, rolled, 5}
    ];

    for cull: bool.[false, true] {
        for view: path {
            mrknlib.poll_input_events();
            owner, start_error := mrknlib.begin_frame(.{17, 24, 39, 255});
            check(owner.status == .READY && !start_error, start_error);
            ok, error = mrknlib.begin_mode_3d(.{position = .{view.eye, 0, 0}, target = .{view.eye, 0, -1},
                                           up = view.up, fovy = 90});
            check(ok && !error, error);
            for copies: groups {
                if cull ok, error = mrknlib.draw_mesh_instances_in_view(mesh, white, copies);
                else ok, error = mrknlib.draw_mesh_instances(mesh, white, copies);
                check(ok && !error, error);
            }
            ok, error = mrknlib.end_mode_3d();
            check(ok && !error, error);
            _, error, ok = mrknlib.end_frame(owner);
            check(ok && !error, error);

            info := mrknlib.renderer_info();
            draws := mrknlib.frame_stats().native_draws;
            mode := ifx cull then "on" else "off";
            print("% % % draws %\n", mrknlib.renderer_description(info), mode, view.name, draws);
            check_renderer(DRAWING_RENDERER, info);
            check(draws == (ifx cull then view.culled_draws else 7), "native draw count");
            file := tprint("%/%-%.bmp", args[1], mode, view.name);
            check(capture.check_image(title, file, 256, 256, view.pixel), file);
            reset_temporary_storage();
        }
    }
    check(mrknlib.release_mesh(mesh) && mrknlib.unload_texture(white), "release resources");
    mrknlib.close_window();
    check(!mrknlib.renderer_info().active && mrknlib.window_should_close(), "window and renderer close");
    print("PASS % frustum\n", renderer_protocol_backend(DRAWING_RENDERER));
}
