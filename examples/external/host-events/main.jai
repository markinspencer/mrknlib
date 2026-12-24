#import "Basic";
m :: #import "mrknlib";
SDL :: #import "Extensions/SDL3";

DRAWS_PER_POLL :: 2;
MAX_MARKS :: 12;

Scene :: struct {
    marks: s64;
    size: float32 = 48;
    x: float32;
}

update :: (scene: *Scene) {
    m.sdl_events.begin_poll();
    event: SDL.SDL_Event;
    while SDL.SDL_PollEvent(*event) {
        m.sdl_events.forward_event(*event);
        if event.type == SDL.SDL_EVENT_MOUSE_WHEEL {
            scene.size = clamp(scene.size + event.wheel.y * 8, 16, 144);
        }
    }
    m.sdl_events.end_poll();

    scene.marks = (scene.marks + m.key_state(.SPACE).press_count) % (MAX_MARKS + 1);
}

draw :: (scene: *Scene) -> m.Loop_Frame_Status, string {
    status, diagnostic := m.draw_frame(m.DARKBLUE, #code {
        width, _ := m.window_size();
        scene.x += cast(float32) (120 * m.frame_time());
        if scene.x >= cast(float32) width scene.x = -scene.size;

        ok, error := m.draw_rectangle(scene.x, 160, scene.size, scene.size, m.SKYBLUE);
        if !ok return .FAILED, error;
        for 0..scene.marks - 1 {
            ok, error = m.draw_rectangle(cast(float32) (16 + it * 48), 16, 32, 32, m.GOLD);
            if !ok return .FAILED, error;
        }
    });
    return status, diagnostic;
}

run :: () -> string {
    SDL.SDL_SetMainReady();
    if !SDL.SDL_Init(.GAMEPAD) return tprint("Gamepad startup failed (%).", to_string(SDL.SDL_GetError()));
    defer SDL.SDL_Quit();

    ok, error := m.open_window_for_host_events("Host events", 640, 360);
    if !ok return error;
    defer m.close_window();

    m.set_target_fps(60);
    scene: Scene;
    while true {
        reset_temporary_storage();
        update(*scene);
        if m.key_state(.ESCAPE).pressed return "";

        for 1..DRAWS_PER_POLL {
            status, diagnostic := draw(*scene);
            if status == .FAILED return diagnostic;
            if status == .CLOSED return "";
            if status == .SKIPPED {
                SDL.SDL_WaitEventTimeout(null, 16);
                break;
            }
        }
    }
    return "";
}

main :: () {
    error := run();
    if error {
        print("%\n", error);
        exit(1);
    }
}
