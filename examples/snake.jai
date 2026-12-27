#import "Basic";
#import "mrknlib";

SNAKE_LENGTH :: 256;
SQUARE_SIZE :: 31;
SCREEN_WIDTH :: 800;
SCREEN_HEIGHT :: 450;

Snake :: struct { position: Vector2; size: Vector2; speed: Vector2; color: Color; }
Food :: struct { position: Vector2; size: Vector2; active: bool; color: Color; }

frames_counter: s32;
game_over: bool;
pause: bool;
fruit: Food;
snake: [SNAKE_LENGTH] Snake;
snake_position: [SNAKE_LENGTH] Vector2;
allow_move: bool;
offset: Vector2;
counter_tail: s32;

main :: () {
    init_window(SCREEN_WIDTH, SCREEN_HEIGHT, "classic game: snake");
    defer close_window();
    init_game();
    set_target_fps(60);
    while !window_should_close() {
        reset_temporary_storage();
        update_game();
        draw_game();
    }
}

init_game :: () {
    frames_counter = 0;
    game_over = false;
    pause = false;
    counter_tail = 1;
    allow_move = false;
    offset.x = SCREEN_WIDTH % SQUARE_SIZE;
    offset.y = SCREEN_HEIGHT % SQUARE_SIZE;
    for * segment, i: snake {
        segment.position = .{offset.x / 2, offset.y / 2};
        segment.size = .{SQUARE_SIZE, SQUARE_SIZE};
        segment.speed = .{SQUARE_SIZE, 0};
        segment.color = ifx i == 0 then DARKBLUE else BLUE;
    }
    fruit.size = .{SQUARE_SIZE, SQUARE_SIZE};
    fruit.color = SKYBLUE;
    fruit.active = false;
}

update_game :: () {
    if game_over {
        if is_key_pressed(.ENTER) init_game();
        return;
    }
    if is_key_pressed(.P) pause = !pause;
    if pause return;
    if is_key_pressed(.RIGHT) && snake[0].speed.x == 0 && allow_move {
        snake[0].speed = .{SQUARE_SIZE, 0};
        allow_move = false;
    }
    if is_key_pressed(.LEFT) && snake[0].speed.x == 0 && allow_move {
        snake[0].speed = .{-SQUARE_SIZE, 0};
        allow_move = false;
    }
    if is_key_pressed(.UP) && snake[0].speed.y == 0 && allow_move {
        snake[0].speed = .{0, -SQUARE_SIZE};
        allow_move = false;
    }
    if is_key_pressed(.DOWN) && snake[0].speed.y == 0 && allow_move {
        snake[0].speed = .{0, SQUARE_SIZE};
        allow_move = false;
    }
    for i: 0..counter_tail - 1 snake_position[i] = snake[i].position;
    if frames_counter % 5 == 0 {
        for i: 0..counter_tail - 1 {
            if i == 0 {
                snake[0].position.x += snake[0].speed.x;
                snake[0].position.y += snake[0].speed.y;
                allow_move = true;
            } else snake[i].position = snake_position[i - 1];
        }
    }
    head := snake[0].position;
    if head.x > SCREEN_WIDTH - offset.x || head.y > SCREEN_HEIGHT - offset.y game_over = true;
    if head.x < 0 || head.y < 0 game_over = true;
    for i: 1..counter_tail - 1 if head.x == snake[i].position.x && head.y == snake[i].position.y game_over = true;
    if !fruit.active {
        fruit.active = true;
        fruit.position = random_cell();
        while on_snake(fruit.position) fruit.position = random_cell();
    }
    head_area := Rectangle.{head.x, head.y, snake[0].size.x, snake[0].size.y};
    fruit_area := Rectangle.{fruit.position.x, fruit.position.y, fruit.size.x, fruit.size.y};
    if check_collision_recs(head_area, fruit_area) {
        if counter_tail < SNAKE_LENGTH {
            snake[counter_tail].position = snake_position[counter_tail - 1];
            counter_tail += 1;
        }
        fruit.active = false;
    }
    frames_counter += 1;
}

random_cell :: () -> Vector2 {
    x: float32 = xx (get_random_value(0, SCREEN_WIDTH / SQUARE_SIZE - 1) * SQUARE_SIZE);
    y: float32 = xx (get_random_value(0, SCREEN_HEIGHT / SQUARE_SIZE - 1) * SQUARE_SIZE);
    return .{x + offset.x / 2, y + offset.y / 2};
}

on_snake :: (position: Vector2) -> bool {
    for i: 0..counter_tail - 1 if position.x == snake[i].position.x && position.y == snake[i].position.y return true;
    return false;
}

draw_game :: () {
    begin_drawing();
    defer end_drawing();
    clear_background(RAYWHITE);
    if !game_over {
        for i: 0..SCREEN_WIDTH / SQUARE_SIZE {
            x := cast(float32) (SQUARE_SIZE * i) + offset.x / 2;
            draw_line(.{x, offset.y / 2}, .{x, SCREEN_HEIGHT - offset.y / 2}, LIGHTGRAY);
        }
        for i: 0..SCREEN_HEIGHT / SQUARE_SIZE {
            y := cast(float32) (SQUARE_SIZE * i) + offset.y / 2;
            draw_line(.{offset.x / 2, y}, .{SCREEN_WIDTH - offset.x / 2, y}, LIGHTGRAY);
        }
        for i: 0..counter_tail - 1 draw_rectangle(snake[i].position, snake[i].size, snake[i].color);
        draw_rectangle(fruit.position, fruit.size, fruit.color);
        if pause {
            left := SCREEN_WIDTH / 2 - measure_text("GAME PAUSED", 40) / 2;
            draw_text("GAME PAUSED", left, SCREEN_HEIGHT / 2 - 40, 40, GRAY);
        }
    } else {
        message :: "PRESS [ENTER] TO PLAY AGAIN";
        left := get_screen_width() / 2 - measure_text(message, 20) / 2;
        draw_text(message, left, get_screen_height() / 2 - 50, 20, GRAY);
    }
}
