#import "Basic";
#import "Math";
#import "mrknlib";

SCREEN_WIDTH :: 960;
SCREEN_HEIGHT :: 600;
FLOOR :: 20;
CUBE_SIZE :: 1;
CUBE_SPEED :: 9;
BALL_RADIUS :: 0.5;
GOLD_BALLS :: 4;
GOLD_PER_RED_BALL :: 3;
LONGEST_STEP :: 0.05;
CAMERA_OFFSET :: Vector3.{0, 14, 11};

Enemy :: struct {
    position: Vector3;
    speed: Vector3;
}

Game :: struct {
    lost: bool;
    score: int;
    cube := Vector3.{0, CUBE_SIZE / 2.0, 0};
    gold: [GOLD_BALLS] Vector3;
    red: [..] Enemy;
}

random_place :: (away_from: Vector3) -> Vector3 {
    EDGE :: FLOOR * 5 - 10;
    place := away_from;
    while distance(place, away_from) < 5 {
        place = .{get_random_value(-EDGE, EDGE) / 10.0, BALL_RADIUS, get_random_value(-EDGE, EDGE) / 10.0};
    }
    return place;
}

add_enemy :: (game: *Game) {
    angle := get_random_value(0, 359) * PI / 180;
    speed := 3 + game.score / 10.0;
    array_add(*game.red, .{random_place(game.cube), .{speed * cos(angle), 0, speed * sin(angle)}});
}

start_game :: (game: *Game) {
    array_free(game.red);
    game.* = .{};
    for * game.gold it.* = random_place(game.cube);
    add_enemy(game);
}

touches_cube :: (ball: Vector3, cube: Vector3) -> bool {
    HALF :: Vector3.{CUBE_SIZE / 2.0, CUBE_SIZE / 2.0, CUBE_SIZE / 2.0};
    return check_collision_box_sphere(.{cube - HALF, cube + HALF}, ball, BALL_RADIUS);
}

move_cube :: (game: *Game, seconds: float32) {
    direction: Vector3;
    if is_key_down(.LEFT)  || is_key_down(.A) direction.x -= 1;
    if is_key_down(.RIGHT) || is_key_down(.D) direction.x += 1;
    if is_key_down(.UP)    || is_key_down(.W) direction.z -= 1;
    if is_key_down(.DOWN)  || is_key_down(.S) direction.z += 1;
    game.cube += normalize(direction) * (CUBE_SPEED * seconds);
    edge: float32 = (FLOOR - CUBE_SIZE) / 2.0;
    game.cube.x = clamp(game.cube.x, -edge, edge);
    game.cube.z = clamp(game.cube.z, -edge, edge);
}

move_enemies :: (game: *Game, seconds: float32) {
    edge: float32 = FLOOR / 2.0 - BALL_RADIUS;
    for * game.red {
        it.position += it.speed * seconds;
        if abs(it.position.x) > edge && it.position.x * it.speed.x > 0 it.speed.x = -it.speed.x;
        if abs(it.position.z) > edge && it.position.z * it.speed.z > 0 it.speed.z = -it.speed.z;
        if touches_cube(it.position, game.cube) game.lost = true;
    }
}

collect_gold :: (game: *Game) {
    for * game.gold {
        if !touches_cube(it.*, game.cube) continue;
        it.* = random_place(game.cube);
        game.score += 1;
        if game.score % GOLD_PER_RED_BALL == 0 add_enemy(game);
    }
}

update_game :: (game: *Game) {
    if game.lost {
        if is_key_pressed(.SPACE) start_game(game);
        return;
    }
    seconds := min(get_frame_time(), LONGEST_STEP);
    move_cube(game, seconds);
    move_enemies(game, seconds);
    collect_gold(game);
}

draw_world :: (game: Game) {
    camera := Camera3D.{position = game.cube + CAMERA_OFFSET, target = game.cube};
    begin_mode_3d(camera);
    defer end_mode_3d();
    draw_plane(.{0, -0.02, 0}, .{FLOOR, FLOOR}, DARKGREEN);
    draw_grid(FLOOR, 1);
    draw_cube(game.cube, CUBE_SIZE, CUBE_SIZE, CUBE_SIZE, SKYBLUE);
    draw_cube_wires(game.cube, CUBE_SIZE, CUBE_SIZE, CUBE_SIZE, DARKBLUE);
    for game.gold draw_sphere(it, BALL_RADIUS, GOLD);
    for game.red draw_sphere(it.position, BALL_RADIUS, RED);
}

draw_game :: (game: Game) {
    begin_drawing();
    defer end_drawing();
    clear_background(DARKBLUE);
    draw_world(game);
    draw_text(tprint("Score %", game.score), 16, 16, 30, WHITE);
    draw_text("Collect gold, avoid red. Arrow keys or WASD move the cube.", 16, SCREEN_HEIGHT - 32, 20, WHITE);
    if game.lost {
        text := "A red ball caught you. Press Space to play again.";
        draw_text(text, (SCREEN_WIDTH - measure_text(text, 30)) / 2, 150, 30, WHITE);
    }
}

main :: () {
    opened, error := init_window(SCREEN_WIDTH, SCREEN_HEIGHT, "Cubes and balls");
    if !opened {
        print("%\n", error);
        exit(1);
    }
    defer close_window();
    set_target_fps(60);

    game: Game;
    defer array_free(game.red);
    start_game(*game);
    while !window_should_close() {
        reset_temporary_storage();
        update_game(*game);
        draw_game(game);
    }
}
