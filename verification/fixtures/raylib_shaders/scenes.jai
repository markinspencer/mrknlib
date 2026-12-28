WIDTH :: 800;
HEIGHT :: 450;
AMMO_8 :: s32.[4, 12, 6, 17, 35, 24, 30, 58, 41, 48, 93, 66, 77, 128, 97, 137, 162, 87, 190, 220, 127, 238, 255, 204];
POSTPROCESSING :: string.["grayscale", "posterization", "dream_vision", "pixelizer", "cross_hatching", "cross_stitching", "predator",
                          "scanlines", "fisheye", "sobel", "bloom", "blur"];

resources: string;
output: string;

glsl :: (name: string) -> string {
    return tprint("%/shaders/glsl330/%", resources, name);
}

show_frame :: (draw: Code) #expand {
    for 0..1 {
        begin_drawing();
        #insert draw;
        end_drawing();
    }
}

draw_world :: () {
    begin_mode_3d(.{position = .{4, 5, 6}, target = .{0, 1, 0}, up = .{0, 1, 0}, fovy = 45});
    draw_cube(.{-1.5, 1, 0}, .{2, 2, 2}, MAROON);
    draw_sphere(.{1.5, 1, 0}, 1, 16, 16, DARKBLUE);
    draw_cylinder(.{0, 0, 2.5}, 0.2, 0.7, 1.5, 12, LIME);
    end_mode_3d();
}

shapes_textures :: () {
    picture := load_picture("raysan.png");
    shader := shader_of("", glsl("grayscale.fs"));
    show_frame(#code {
        clear_background(RAYWHITE);
        draw_circle(80, 120, 35, DARKBLUE);
        begin_shader_mode(shader);
        draw_text("USING CUSTOM SHADER", 190, 40, 10, RED);
        draw_rectangle(250 - 60, 90, 120, 60, RED);
        draw_rectangle_lines(250 - 40, 320, 80, 60, ORANGE);
        end_shader_mode();
        draw_poly(.{430, 320}, 6, 80, 0, BROWN);
        begin_shader_mode(shader);
        draw_texture(picture, 600, 100, WHITE);
        end_shader_mode();
    });
}

texture_waves :: () {
    picture := load_picture("space.png");
    shader := shader_of("", glsl("wave.fs"));
    set_floats(shader, "size", .[WIDTH, HEIGHT]);
    for string.["freqX", "freqY"] set_floats(shader, it, .[25]);
    for string.["ampX", "ampY"] set_floats(shader, it, .[5]);
    for string.["speedX", "speedY"] set_floats(shader, it, .[8]);
    set_floats(shader, "seconds", .[1.25]);
    show_frame(#code {
        clear_background(RAYWHITE);
        begin_shader_mode(shader);
        draw_texture(picture, 0, 0, WHITE);
        draw_texture(picture, picture.width, 0, WHITE);
        end_shader_mode();
    });
}

multi_sample2d :: () {
    red := plain_texture(WIDTH, HEIGHT, .{255, 0, 0, 255});
    blue := plain_texture(WIDTH, HEIGHT, .{0, 0, 255, 255});
    shader := shader_of("", glsl("color_mix.fs"));
    show_frame(#code {
        clear_background(RAYWHITE);
        begin_shader_mode(shader);
        set_second_texture(shader, "texture1", blue);
        draw_texture(red, 0, 0, WHITE);
        end_shader_mode();
    });
    save("start_value");
    set_floats(shader, "divider", .[0.35]);
    show_frame(#code {
        clear_background(RAYWHITE);
        begin_shader_mode(shader);
        set_second_texture(shader, "texture1", blue);
        draw_texture(red, 0, 0, WHITE);
        end_shader_mode();
    });
}

palette_switch :: () {
    shader := shader_of("", glsl("palette_switch.fs"));
    set_triples(shader, "palette", AMMO_8);
    show_frame(#code {
        clear_background(RAYWHITE);
        begin_shader_mode(shader);
        for 0..7 draw_rectangle(0, xx (HEIGHT / 8 * it), WIDTH, HEIGHT / 8, .{xx it, xx it, xx it, 255});
        end_shader_mode();
    });
}

postprocessing :: () {
    target := load_target(WIDTH, HEIGHT);
    for POSTPROCESSING {
        shader := shader_of("", glsl(tprint("%.fs", it)));
        show_frame(#code {
            begin_texture_mode(target);
            clear_background(RAYWHITE);
            draw_world();
            end_texture_mode();
            stored := stored_from_the_top(target);
            clear_background(RAYWHITE);
            begin_shader_mode(shader);
            draw_texture(stored, 0, 0, WHITE);
            end_shader_mode();
        });
        save(it);
    }
}

spotlight :: () {
    picture := load_picture("raysan.png");
    shader := shader_of("", glsl("spotlight.fs"));
    set_floats(shader, "screenWidth", .[WIDTH]);
    for Vector2.[.{180, 300}, .{420, 150}, .{640, 240}] {
        set_floats(shader, tprint("spots[%].pos", it_index), .[it.x, it.y]);
        set_floats(shader, tprint("spots[%].inner", it_index), .[28.0 * cast(float32) (it_index + 1)]);
        set_floats(shader, tprint("spots[%].radius", it_index), .[48.0 * cast(float32) (it_index + 1)]);
    }
    show_frame(#code {
        clear_background(DARKBLUE);
        for 0..15 draw_texture(picture, xx (50 * it), xx (28 * it), WHITE);
        begin_shader_mode(shader);
        draw_rectangle(0, 0, WIDTH, HEIGHT, WHITE);
        end_shader_mode();
    });
}

rounded_box :: (shader: Shader, box: Rectangle, fill: float32, shadow: float32, border: float32) {
    set_floats(shader, "rectangle", .[box.x, HEIGHT - box.y - box.height, box.width, box.height]);
    set_floats(shader, "color", .[0, 0.47, 0.95, fill]);
    set_floats(shader, "shadowColor", .[0, 0.32, 0.67, shadow]);
    set_floats(shader, "borderColor", .[0.4, 0.75, 1, border]);
    begin_shader_mode(shader);
    draw_rectangle(0, 0, WIDTH, HEIGHT, WHITE);
    end_shader_mode();
}

rounded_rectangle :: () {
    shader := shader_of(glsl("base.vs"), glsl("rounded_rectangle.fs"));
    set_floats(shader, "radius", .[5, 10, 15, 20]);
    set_floats(shader, "shadowRadius", .[20]);
    set_floats(shader, "shadowOffset", .[0, -5]);
    set_floats(shader, "shadowScale", .[0.95]);
    set_floats(shader, "borderThickness", .[5]);
    show_frame(#code {
        clear_background(RAYWHITE);
        rounded_box(shader, .{50, 70, 110, 60}, 1, 0, 0);
        rounded_box(shader, .{50, 200, 110, 60}, 0, 1, 0);
        rounded_box(shader, .{50, 330, 110, 60}, 0, 0, 1);
        rounded_box(shader, .{240, 80, 500, 300}, 1, 1, 1);
    });
}

raymarching :: () {
    shader := shader_of("", glsl("raymarching.fs"));
    set_floats(shader, "resolution", .[WIDTH, HEIGHT]);
    set_floats(shader, "viewEye", .[2.5, 2.5, 3]);
    set_floats(shader, "viewCenter", .[0, 0, 0.7]);
    set_floats(shader, "runTime", .[1.5]);
    show_frame(#code {
        clear_background(RAYWHITE);
        begin_shader_mode(shader);
        draw_rectangle(0, 0, WIDTH, HEIGHT, WHITE);
        end_shader_mode();
    });
}

world :: () {
    shader := shader_of("", glsl("grayscale.fs"));
    show_frame(#code {
        clear_background(RAYWHITE);
        draw_world();
    });
    save("world_plain");
    show_frame(#code {
        clear_background(RAYWHITE);
        begin_shader_mode(shader);
        draw_world();
        end_shader_mode();
    });
}

run_scenes :: () {
    args := get_command_line_arguments();
    defer free(args.data);
    if args.count < 3 {
        print("Usage: PROGRAM RESOURCES OUTPUT_DIRECTORY\n");
        exit(1);
    }
    resources, output = args[1], args[2];
    open_window(WIDTH, HEIGHT, "raylib's shader examples");
    run :: ($scene: () -> (), name: string) {
        scene();
        save(name);
    }
    if draws_3d() postprocessing();
    run(shapes_textures, "shapes_textures");
    run(texture_waves, "texture_waves");
    run(multi_sample2d, "multi_sample2d");
    run(palette_switch, "palette_switch");
    run(spotlight, "spotlight");
    run(rounded_rectangle, "rounded_rectangle");
    run(raymarching, "raymarching");
    if draws_3d() run(world, "world");
    close_window();
}

#import "Basic";
