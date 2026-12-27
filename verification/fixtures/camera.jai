#import "Basic";
#import "String";
math :: #import "Math";
Win :: #import "Windows";
SDL :: #import "Extensions/SDL3";
mrknlib :: #import "mrknlib";
capture :: #import,dir "capture";
#load "renderer_check.jai";

Vector2 :: mrknlib.Vector2;
Camera2D :: mrknlib.Camera2D;
TOLERANCE :: 0.0001;
MARKERS :: Vector2.[.{-80, -40}, .{0, 0}, .{100, 60}];
COLORS :: mrknlib.Color.[.{56, 189, 248, 255}, .{251, 146, 60, 255}, .{74, 222, 128, 255}];

View :: struct {
    name: string;
    camera: Camera2D;
    size: Vector2;
    world_min, world_max: Vector2;
    centers: [3] Vector2;
    rgb_at: #type (x: s64, y: s64) -> [3] u8;
}

check :: (ok: bool, action: string) {
    if ok return;
    print("FAIL %\n", action);
    mrknlib.close_window();
    exit(1);
}

check_point :: (action: string, actual: Vector2, expected: Vector2) {
    if math.abs(actual.x - expected.x) <= TOLERANCE && math.abs(actual.y - expected.y) <= TOLERANCE return;
    check(false, tprint("% expected %, got %", action, expected, actual));
}

from_middle :: (view: Camera2D, size: Vector2) -> Camera2D {
    camera := view;
    camera.offset = .{size.x / 2, size.y / 2};
    return camera;
}

check_round_trip :: (camera: Camera2D, screen: Vector2, expected: Vector2) {
    world := mrknlib.get_screen_to_world_2d(screen, camera);
    check_point("world", world, expected);
    restored := mrknlib.get_world_to_screen_2d(world, camera);
    check_point("screen", restored, screen);
    print("screen % world % back %\n", screen, world, restored);
}

check_zero :: (action: string, point: Vector2) {
    check(point.x == 0 && point.y == 0, tprint("% expected zero, got %", action, point));
}

check_rejected :: (name: string, view: Camera2D, point: Vector2 = .{10, 20}) {
    camera := from_middle(view, .{400, 240});
    check_zero(tprint("get_world_to_screen_2d for %", name), mrknlib.get_world_to_screen_2d(point, camera));
    check_zero(tprint("get_screen_to_world_2d for %", name), mrknlib.get_screen_to_world_2d(point, camera));
    print("Rejected % in both directions\n", name);
}

check_limits :: () {
    size := Vector2.{400, 240};
    for value: float32.[math.FLOAT32_NAN, math.FLOAT32_INFINITY] check_rejected(tprint("zoom %", value), .{zoom = value});
    check_rejected("infinite target", .{target = .{math.FLOAT32_INFINITY, 0}});
    check_rejected("NaN point", .{}, .{10, math.FLOAT32_NAN});
    check_zero("inverse of zoom 0", mrknlib.get_screen_to_world_2d(.{10, 20}, from_middle(.{zoom = 0}, size)));
    check_zero("projection overflow", mrknlib.get_world_to_screen_2d(.{math.FLOAT32_MAX, 1}, from_middle(.{zoom = 2}, size)));
    check_zero("inverse overflow", mrknlib.get_screen_to_world_2d(.{1, math.FLOAT32_MAX}, from_middle(.{zoom = 0.5}, size)));
    check_round_trip(from_middle(.{target = .{18, 4}, zoom = 0.5}, .{401, 241}), .{-9, 250}, .{-401, 263});
    check_round_trip(from_middle(.{target = .{1.0e24, -1.0e24}, zoom = 2}, size), .{200, 120}, .{1.0e24, -1.0e24});
}

initial :: (x: s64, y: s64) -> [3] u8 {
    if x >= 110 && x < 130 && y >= 70 && y < 90 return .[56, 189, 248];
    if x >= 190 && x < 210 && y >= 110 && y < 130 return .[251, 146, 60];
    if x >= 290 && x < 310 && y >= 170 && y < 190 return .[74, 222, 128];
    return .[17, 24, 39];
}

panned :: (x: s64, y: s64) -> [3] u8 {
    if x >= 92 && x < 112 && y >= 66 && y < 86 return .[56, 189, 248];
    if x >= 172 && x < 192 && y >= 106 && y < 126 return .[251, 146, 60];
    if x >= 272 && x < 292 && y >= 166 && y < 186 return .[74, 222, 128];
    return .[17, 24, 39];
}

zoomed :: (x: s64, y: s64) -> [3] u8 {
    if x < 24 && y >= 12 && y < 52 return .[56, 189, 248];
    if x >= 144 && x < 184 && y >= 92 && y < 132 return .[251, 146, 60];
    if x >= 344 && x < 384 && y >= 212 return .[74, 222, 128];
    return .[17, 24, 39];
}

resized :: (x: s64, y: s64) -> [3] u8 {
    if x >= 44 && x < 84 && y >= 52 && y < 92 return .[56, 189, 248];
    if x >= 204 && x < 244 && y >= 132 && y < 172 return .[251, 146, 60];
    if x >= 404 && x < 444 && y >= 252 && y < 292 return .[74, 222, 128];
    return .[17, 24, 39];
}

allow_live_event :: (userdata: *void, event: *SDL.SDL_Event) -> bool #c_call {
    return event.type != SDL.SDL_EVENT_MOUSE_MOTION && event.type != SDL.SDL_EVENT_MOUSE_BUTTON_DOWN &&
           event.type != SDL.SDL_EVENT_MOUSE_BUTTON_UP;
}

check_view :: (view: View, id: u32, title: string, directory: string) {
    mrknlib.poll_input_events();
    w, h := mrknlib.get_screen_width(), mrknlib.get_screen_height();
    size := Vector2.{cast(float32) w, cast(float32) h};
    print("% logical %x%\n", view.name, w, h);
    check_point("viewport", size, view.size);
    camera := from_middle(view.camera, size);
    check_round_trip(camera, .{0, 0}, view.world_min);
    check_round_trip(camera, .{size.x, 0}, .{view.world_max.x, view.world_min.y});
    check_round_trip(camera, .{0, size.y}, .{view.world_min.x, view.world_max.y});
    check_round_trip(camera, size, view.world_max);
    check_round_trip(camera, .{size.x / 2, size.y / 2}, camera.target);

    owner, error := mrknlib.begin_frame(.{17, 24, 39, 255});
    check(owner.status == .READY && !error, tprint("begin_frame %", error));
    for marker: MARKERS {
        low := mrknlib.get_world_to_screen_2d(.{marker.x - 10, marker.y - 10}, camera);
        high := mrknlib.get_world_to_screen_2d(.{marker.x + 10, marker.y + 10}, camera);
        mrknlib.draw_rectangle(.{low.x, low.y, high.x - low.x, high.y - low.y}, COLORS[it_index]);
    }
    ok: bool;
    _, error, ok = mrknlib.end_frame(owner);
    check(ok && !error, tprint("end_frame %", error));
    check_renderer(DRAWING_RENDERER, mrknlib.renderer_info());
    file := tprint("%/%.bmp", directory, view.name);
    check(capture.check_image(title, file, w, h, view.rgb_at), view.name);

    for center: view.centers {
        motion: SDL.SDL_Event;
        motion.type = SDL.SDL_EVENT_MOUSE_MOTION;
        motion.motion.windowID = id;
        motion.motion.x = center.x;
        motion.motion.y = center.y;
        check(SDL.SDL_PeepEvents(*motion, 1, .ADDEVENT, 0, 0) == 1, "queue marker motion");
        mrknlib.poll_input_events();
        pointer := mrknlib.get_mouse_position();
        check_point("pointer", pointer, center);
        check_round_trip(camera, pointer, MARKERS[it_index]);
    }
}

main :: () {
    args := get_command_line_arguments();
    defer free(args.data);
    check(args.count == 2, "usage: camera-check.exe OUTPUT_DIRECTORY");
    check_limits();
    title := sprint("mrknlib camera check %", Win.GetCurrentProcessId());
    defer free(title);
    check(Win.SetEnvironmentVariableA("SDL_WINDOW_ACTIVATE_WHEN_SHOWN", "0") != 0, "disable window activation");
    mrknlib.set_config_flags(.WINDOW_RESIZABLE);
    ok, error := mrknlib.init_window(400, 240, title);
    check(ok && !error, tprint("init_window %", error));
    count: s32;
    windows := SDL.SDL_GetWindows(*count);
    check(windows != null && count == 1, "one fixture window");
    window := windows[0];
    SDL.SDL_free(windows);
    id := SDL.SDL_GetWindowID(window);
    check(id != 0, "fixture window ID");
    print("ready SDL % scale %\n", SDL.SDL_GetVersion(), SDL.SDL_GetWindowDisplayScale(window));
    SDL.SDL_SetEventFilter(allow_live_event, null);

    check_view(.{"initial", .{}, .{400, 240}, .{-200, -120}, .{200, 120},
                .[.{120, 80}, .{200, 120}, .{300, 180}], initial}, id, title, args[1]);
    check_view(.{"panned", .{target = .{18, 4}, zoom = 1}, .{400, 240}, .{-182, -116}, .{218, 124},
                .[.{102, 76}, .{182, 116}, .{282, 176}], panned}, id, title, args[1]);
    check_view(.{"zoomed", .{target = .{18, 4}, zoom = 2}, .{400, 240}, .{-82, -56}, .{118, 64},
                .[.{4, 32}, .{164, 112}, .{364, 232}], zoomed}, id, title, args[1]);
    check(SDL.SDL_SetWindowSize(window, 520, 320) && SDL.SDL_SyncWindow(window), "resize");
    check_view(.{"resized", .{target = .{18, 4}, zoom = 2}, .{520, 320}, .{-112, -76}, .{148, 84},
                .[.{64, 72}, .{224, 152}, .{424, 272}], resized}, id, title, args[1]);

    SDL.SDL_SetEventFilter(null, null);
    mrknlib.close_window();
    check(!mrknlib.renderer_info().active && mrknlib.window_should_close(), "window and renderer close");
    print("PASS % camera\n", renderer_protocol_backend(DRAWING_RENDERER));
}
