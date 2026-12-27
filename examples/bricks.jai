#import "Basic";
#import "mrknlib";
#import "Math";

SCREEN_WIDTH :: 800;
SCREEN_HEIGHT :: 600;
COLUMNS :: 10;
ROWS :: 5;
BALL_RADIUS :: 8;
BALL_SPEED :: 420;
PADDLE_SPEED :: 640;
PADDLE_WIDTH :: 110;
LIVES :: 3;
ROW_COLORS :: Color.[RED, ORANGE, GOLD, LIME, SKYBLUE];

State :: enum { READY; PLAYING; WON; LOST; }

Game :: struct {
    state: State;
    paddle := Rectangle.{(SCREEN_WIDTH - PADDLE_WIDTH) / 2, 560, PADDLE_WIDTH, 14};
    ball: Vector2;
    speed: Vector2;
    broken: [ROWS * COLUMNS] bool;
    score: s32;
    lives: s32 = LIVES;
}

brick_area :: (index: s64) -> Rectangle {
    column := cast(float32) (index % COLUMNS);
    row := cast(float32) (index / COLUMNS);
    return .{4 + column * 80, 70 + row * 30, 72, 22};
}

confirmed :: () -> bool {
    return is_key_pressed(.SPACE) || is_mouse_button_pressed(.LEFT);
}

break_brick :: (game: *Game) -> bool {
    for * game.broken {
        if it.* || !check_collision_circle_rec(game.ball, BALL_RADIUS, brick_area(it_index)) continue;
        it.* = true;
        game.score += 1;
        if game.score == game.broken.count game.state = .WON;
        return true;
    }
    return false;
}

launch_speed :: (angle: float32) -> Vector2 {
    return .{BALL_SPEED * sin(angle), -BALL_SPEED * cos(angle)};
}

move_paddle :: (game: *Game) {
    if get_mouse_delta().x != 0 game.paddle.x = get_mouse_position().x - PADDLE_WIDTH / 2;
    if is_key_down(.LEFT) game.paddle.x -= PADDLE_SPEED * get_frame_time();
    if is_key_down(.RIGHT) game.paddle.x += PADDLE_SPEED * get_frame_time();
    game.paddle.x = clamp(game.paddle.x, 0, SCREEN_WIDTH - PADDLE_WIDTH);
}

move_ball :: (game: *Game) {
    before := game.ball;
    game.ball.x += game.speed.x * get_frame_time();
    if game.ball.x < BALL_RADIUS || game.ball.x > SCREEN_WIDTH - BALL_RADIUS || break_brick(game) {
        game.ball.x = before.x;
        game.speed.x = -game.speed.x;
    }
    game.ball.y += game.speed.y * get_frame_time();
    if game.ball.y < BALL_RADIUS || break_brick(game) {
        game.ball.y = before.y;
        game.speed.y = -game.speed.y;
    }
    if game.speed.y > 0 && check_collision_circle_rec(game.ball, BALL_RADIUS, game.paddle) {
        angle := (game.ball.x - game.paddle.x) / PADDLE_WIDTH * 2 - 1;
        game.speed = launch_speed(angle);
    }
    if game.ball.y > SCREEN_HEIGHT + BALL_RADIUS {
        game.lives -= 1;
        game.state = ifx game.lives then .READY else .LOST;
    }
}

update_game :: (game: *Game) {
    if game.state == {
        case .READY;
            move_paddle(game);
            game.ball = .{game.paddle.x + PADDLE_WIDTH / 2, game.paddle.y - BALL_RADIUS - 1};
            game.speed = launch_speed(0.5);
            if confirmed() game.state = .PLAYING;
        case .PLAYING;
            move_paddle(game);
            move_ball(game);
        case;
            if confirmed() game.* = .{};
    }
}

draw_centered :: (text: string, y: s32, font_size: s32, color: Color) {
    draw_text(text, (SCREEN_WIDTH - measure_text(text, font_size)) / 2, y, font_size, color);
}

draw_game :: (game: Game) {
    begin_drawing();
    defer end_drawing();
    clear_background(BLACK);
    for broken, index: game.broken {
        if !broken draw_rectangle(brick_area(index), ROW_COLORS[index / COLUMNS]);
    }
    draw_rectangle(game.paddle, RAYWHITE);
    draw_circle(game.ball, BALL_RADIUS, WHITE);
    draw_text(tprint("Score %   Lives %", game.score, game.lives), 12, 12, 20, WHITE);
    if game.state == {
        case .READY; draw_centered("Press Space or click to start", 360, 20, WHITE);
        case .WON;   draw_centered("You won", 300, 60, GOLD);
        case .LOST;  draw_centered("You lost", 300, 60, GOLD);
    }
    if game.state == .WON || game.state == .LOST draw_centered("Press Space or click to play again", 380, 20, WHITE);
}

main :: () {
    opened, error := init_window(SCREEN_WIDTH, SCREEN_HEIGHT, "Bricks");
    if !opened {
        print("%\n", error);
        exit(1);
    }
    defer close_window();
    set_target_fps(60);

    game: Game;
    while !window_should_close() {
        reset_temporary_storage();
        update_game(*game);
        draw_game(game);
    }
}
