#import "Basic";
#import "mrknlib";

SCREEN_WIDTH :: 960;
SCREEN_HEIGHT :: 600;
FRAMES_PER_SECOND :: 60;
BLEND_SECONDS :: 0.5;
FASTEST :: 3;

Player :: struct {
    animations: [] ModelAnimation;
    current, next: int;
    current_frame, next_frame: float32;
    blend: float32;
    speed: float32 = 1;
}

load_guy :: () -> Model, Texture2D, string {
    model, error := load_model("assets/models/guy/guy.iqm");
    if error return model, .{}, error;
    texture:, error = load_texture("assets/models/guy/guytex.png");
    if error return model, .{}, error;
    set_texture_filter(texture, .BILINEAR);
    set_material_texture(*model.materials[0], .DIFFUSE, texture);
    model.transform = matrix_rotate_x(-90 * DEG2RAD);
    return model, texture, "";
}

control :: (player: *Player) {
    if is_key_pressed(.SPACE) && player.next == player.current {
        player.next = (player.current + 1) % player.animations.count;
        player.next_frame, player.blend = 0, 0;
    }
    if is_key_pressed(.UP)   player.speed = min(player.speed + 0.25, FASTEST);
    if is_key_pressed(.DOWN) player.speed = max(player.speed - 0.25, 0);
}

play :: (player: *Player, model: Model) -> bool, string {
    seconds := get_frame_time();
    step := seconds * FRAMES_PER_SECOND * player.speed;
    current, next := player.animations[player.current], player.animations[player.next];
    player.current_frame += step;
    if player.next == player.current {
        ok, error := update_model_animation(model, current, player.current_frame);
        return ok, error;
    }

    player.next_frame += step;
    player.blend = min(player.blend + seconds / BLEND_SECONDS, 1);
    ok, error := update_model_animation(model, current, player.current_frame, next, player.next_frame, player.blend);
    if player.blend == 1 player.current, player.current_frame = player.next, player.next_frame;
    return ok, error;
}

draw :: (player: Player, model: Model, message: string) {
    clear_background(DARKBLUE);
    begin_mode_3d(.{position = .{12, 10, 24}, target = .{0, 6, 0}});
    draw_grid(12, 1);
    draw_model(model, .{0, 0, 0}, 1);
    end_mode_3d();
    draw_text(tprint("% at speed %", player.animations[player.next].name, player.speed), 16, 16, 30, WHITE);
    draw_text("Space blends into the other animation. Up and down change the speed.", 16, 52, 20, SKYBLUE);
    draw_text(message, 16, SCREEN_HEIGHT - 32, 20, GOLD);
}

run :: () -> error: string {
    model, texture, error := load_guy();
    defer { unload_model(model); unload_texture(texture); }
    if error return error;
    animations:, error = load_model_animations("assets/models/guy/guyanim.iqm");
    if error return error;
    defer unload_model_animations(animations);

    player := Player.{animations = animations};
    while !window_should_close() {
        reset_temporary_storage();
        control(*player);
        _, message := play(*player, model);
        begin_drawing();
        draw(player, model, message);
        end_drawing();
    }
    return "";
}

main :: () {
    opened, error := init_window(SCREEN_WIDTH, SCREEN_HEIGHT, "Animation");
    if opened {
        defer close_window();
        set_target_fps(60);
        error = run();
    }
    if error {
        print("%\n", error);
        exit(1);
    }
}
