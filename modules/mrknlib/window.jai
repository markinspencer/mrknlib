ConfigFlags :: platform.ConfigFlags;

set_config_flags :: (flags: ConfigFlags) {
    requested_flags |= flags;
}

init_window :: (width: int, height: int, title: string) -> bool, string {
    ok, error := create_window(width, height, title, .LIBRARY);
    if !ok logging.report_error("%", error);
    return ok, error;
}

init_window_for_host_events :: (width: int, height: int, title: string) -> bool, string {
    ok, error := create_window(width, height, title, .HOST_IDLE);
    if !ok logging.report_error("%", error);
    return ok, error;
}

window_should_close :: () -> bool {
    return window.handle == null || window.close_requested;
}

is_window_ready :: () -> bool {
    return window.handle != null;
}

is_window_fullscreen :: () -> bool {
    return cast(bool) (covering_modes() & .FULLSCREEN_MODE);
}

is_window_hidden :: () -> bool {
    return window_has(.HIDDEN);
}

is_window_minimized :: () -> bool {
    return window_has(.MINIMIZED);
}

is_window_maximized :: () -> bool {
    return window_has(.MAXIMIZED);
}

is_window_focused :: () -> bool {
    return window.handle != null && Win.GetForegroundWindow() == get_window_handle();
}

is_window_resized :: () -> bool {
    return window.resized;
}

is_window_state :: (flag: ConfigFlags) -> bool {
    states := window_states();
    if states & .BORDERLESS_WINDOWED_MODE states |= .WINDOW_UNDECORATED;
    return (states & flag) == flag;
}

set_window_state :: (flags: ConfigFlags) -> bool, string {
    if window.handle == null return false, NO_WINDOW;
    states := window_states();
    if flags & START_FLAGS & ~states return false, ONLY_AT_START;
    if flags & .WINDOW_MAXIMIZED && !((states | flags) & .WINDOW_RESIZABLE) return false, FIXED_SIZE;
    if flags & ~states & .VSYNC_HINT ask_renderer(states | .VSYNC_HINT);
    keep_flags(flags & LASTING_FLAGS, true);
    return change_states(flags & (~states | COVERING_MODES), true);
}

clear_window_state :: (flags: ConfigFlags) -> bool, string {
    if window.handle == null {
        requested_flags &= ~flags;
        return true, "";
    }
    states := window_states();
    if flags & START_FLAGS & states return false, ONLY_AT_START;
    if flags & states & .VSYNC_HINT {
        if ask_renderer(states & ~.VSYNC_HINT) & .VSYNC_HINT return false, ALWAYS_WAITS;
    }
    keep_flags(flags & LASTING_FLAGS, false);
    if flags & .WINDOW_MAXIMIZED window.returns_maximized = false;
    return change_states(flags & (states | COVERING_MODES), false);
}

toggle_fullscreen :: () -> bool, string {
    return cover_monitor(covering_modes() ^ .FULLSCREEN_MODE);
}

toggle_borderless_windowed :: () -> bool, string {
    return cover_monitor(~visible_mode() & .BORDERLESS_WINDOWED_MODE);
}

maximize_window :: () -> bool, string {
    if window.handle == null return false, NO_WINDOW;
    if !window_has(.RESIZABLE) return false, FIXED_SIZE;
    if covering_modes() {
        window.returns_maximized = true;
        return true, "";
    }
    return sdl_result(SDL_MaximizeWindow(window.handle), "maximize the window");
}

minimize_window :: () -> bool, string {
    if window.handle == null return false, NO_WINDOW;
    return sdl_result(SDL_MinimizeWindow(window.handle), "minimize the window");
}

restore_window :: () -> bool, string {
    if window.handle == null return false, NO_WINDOW;
    if window_has(.MINIMIZED) && !window_has(.HIDDEN) && covering_modes() {
        Win.ShowWindow(get_window_handle(), Win.SW_RESTORE);
        return true, "";
    }
    window.returns_maximized = false;
    return sdl_result(SDL_RestoreWindow(window.handle), "restore the window");
}

set_window_title :: (title: string) -> bool, string {
    if window.handle == null return false, NO_WINDOW;
    for byte: title if byte == 0 return false, NULL_IN_TITLE;

    c_title := to_c_string(title);
    defer free(c_title);
    return sdl_result(SDL_SetWindowTitle(window.handle, c_title), "change the window title");
}

set_window_icon :: (image: Image) -> bool, string {
    if !image.data.data return set_window_icons(.[]);
    return set_window_icons(.[image]);
}

set_window_icons :: (images: [] Image) -> bool, string {
    if window.handle == null return false, NO_WINDOW;
    for images {
        valid, error := is_image_valid(it);
        if !valid return false, error;
        if it.format != .UNCOMPRESSED_R8G8B8A8 return false, "A window icon needs the format UNCOMPRESSED_R8G8B8A8.";
    }
    icons: Window_Icons;
    if images {
        small_ok, big_ok: bool;
        icons.small, small_ok = create_icon(images, .SM_CXSMICON);
        icons.big, big_ok = create_icon(images, .SM_CXICON);
        if !small_ok || !big_ok {
            destroy_icons(icons);
            return false, "Windows could not make an icon from the image.";
        }
    }
    hwnd := cast(Win.HWND) get_window_handle();
    Win.SendMessageW(hwnd, Win.WM_SETICON, Win.ICON_SMALL, cast(Win.LPARAM) icons.small);
    Win.SendMessageW(hwnd, Win.WM_SETICON, Win.ICON_BIG, cast(Win.LPARAM) icons.big);
    destroy_icons(window_icons);
    window_icons = icons;
    return true, "";
}

set_window_opacity :: (opacity: float32) -> bool, string {
    if window.handle == null return false, NO_WINDOW;
    if !SDL_SetWindowOpacity(window.handle, opacity) return false, sdl_failure("change the window opacity");
    if window.flags & .WINDOW_MOUSE_PASSTHROUGH pass_mouse_through(true);
    return true, "";
}

set_window_focused :: () -> bool, string {
    if window.handle == null return false, NO_WINDOW;
    SDL_RaiseWindow(window.handle);
    if !is_window_focused() return false, "Windows did not give the focus to the window.";
    return true, "";
}

set_window_position :: (x: int, y: int) -> bool, string {
    movable, error := make_movable();
    if !movable return false, error;
    if covering_modes() {
        window.ordinary.x = to_s32(x);
        window.ordinary.y = to_s32(y);
        return true, "";
    }
    return sdl_result(SDL_SetWindowPosition(window.handle, to_s32(x), to_s32(y)), "move the window");
}

set_window_min_size :: (width: int, height: int) -> bool, string {
    if window.handle == null return false, NO_WINDOW;
    if width < 0 || height < 0 return false, NEGATIVE_LIMIT;
    max_width, max_height: s32;
    SDL_GetWindowMaximumSize(window.handle, *max_width, *max_height);
    if (max_width && width > max_width) || (max_height && height > max_height) return false, CROSSED_LIMITS;
    return sdl_result(SDL_SetWindowMinimumSize(window.handle, to_s32(width), to_s32(height)), "limit the window size");
}

set_window_max_size :: (width: int, height: int) -> bool, string {
    if window.handle == null return false, NO_WINDOW;
    if width < 0 || height < 0 return false, NEGATIVE_LIMIT;
    min_width, min_height: s32;
    SDL_GetWindowMinimumSize(window.handle, *min_width, *min_height);
    if (width && width < min_width) || (height && height < min_height) return false, CROSSED_LIMITS;
    max_width := ifx height && !width then ANY_SIZE else width;
    max_height := ifx width && !height then ANY_SIZE else height;
    return sdl_result(SDL_SetWindowMaximumSize(window.handle, to_s32(max_width), to_s32(max_height)), "limit the window size");
}

set_window_size :: (width: int, height: int) -> bool, string {
    if window.handle == null return false, NO_WINDOW;
    if width <= 0 || height <= 0 return false, SIZE_NOT_POSITIVE;

    movable, error := make_movable();
    if !movable return false, error;
    if covering_modes() {
        window.ordinary.width = to_s32(width);
        window.ordinary.height = to_s32(height);
        return true, "";
    }
    return sdl_result(SDL_SetWindowSize(window.handle, to_s32(width), to_s32(height)), "resize the window");
}

set_window_monitor :: (monitor: int) -> bool, string {
    if window.handle == null return false, NO_WINDOW;
    display := monitor_display(monitor);
    if !display return false, "No monitor has this number. Count them with get_monitor_count(), the first is 0.";

    if covering_modes() {
        if window_has(.HIDDEN) && window_has(.MINIMIZED) return false, SHOW_FIRST;
        if window_has(.MINIMIZED) restore_window();
        bounds: SDL_Rect;
        moved := SDL_GetDisplayBounds(display, *bounds) && SDL_SetWindowPosition(window.handle, bounds.x, bounds.y);
        return sdl_result(moved, "move the window to the monitor");
    }
    movable, error := make_movable();
    if !movable return false, error;

    width, height := window_size();
    x, y, known := centered_place(display, width, height);
    if !known return false, sdl_failure("read the size of the monitor");
    return set_window_position(x, y);
}

get_window_position :: () -> Vector2 {
    if window.handle == null return .{};

    x, y: s32;
    SDL_GetWindowPosition(window.handle, *x, *y);
    return .{xx x, xx y};
}

get_window_scale_dpi :: () -> Vector2 {
    if window.handle == null return .{1, 1};
    scale := SDL_GetWindowDisplayScale(window.handle);
    return ifx scale > 0 then .{scale, scale} else .{1, 1};
}

get_window_handle :: () -> *void {
    return native_window();
}

get_screen_width :: () -> s32 {
    width := window_size();
    return width;
}

get_screen_height :: () -> s32 {
    _, height := window_size();
    return height;
}

get_render_width :: () -> s32 {
    width := render_size();
    return width;
}

get_render_height :: () -> s32 {
    _, height := render_size();
    return height;
}

RendererBackend :: renderer_types.RendererBackend;
SwapchainFormat :: renderer_types.SwapchainFormat;
RendererInfo :: renderer_types.RendererInfo;
renderer_description :: renderer_types.renderer_description;

renderer_info :: () -> RendererInfo {
    return backend.renderer_info();
}

close_window :: () {
    if window.handle == null {
        ownership.release_all();
        return;
    }

    release_frame_storage();
    if window.stop_renderer != null {
        error := window.stop_renderer();
        if error {
            logging.report_error("%", error);
            return;
        }
    }
    release_shaders();
    ownership.release_all();
    reader := window.reader;
    release_input();
    SDL_RemoveEventWatch(follow_window, null);
    SDL_DestroyWindow(window.handle);
    window = .{};
    destroy_icons(window_icons);
    window_icons = .{};
    forget_screenshot_folder();
    SDL_QuitSubSystem(.VIDEO);
    quit_sdl_if_idle(reader);
}

set_target_fps :: (fps: int) {
    if window.handle != null timing.limit(*window.clock, fps);
}

get_frame_time :: () -> float32 {
    return cast(float32) timing.seconds(window.clock.delta_ns);
}

get_time :: seconds_since_init;

get_fps :: () -> s32 {
    return timing.presentation_rate(*window.clock);
}

#scope_file

#import "Basic";
#import "Extensions/SDL3";

Math :: #import "Math";
Win :: #import "Windows";
renderer_types :: #import "mrknlib/renderer_types";

graphics :: #import "mrknlib/render_state"(Color, Texture2D, FrameStats);
using graphics;
ownership :: #import "mrknlib/ownership";
platform :: #import "mrknlib/platform";
using platform;
timing :: #import "mrknlib/timing";

requested_flags := ConfigFlags.VSYNC_HINT;

SIZE_NOT_POSITIVE :: "Window width and height must be positive.";
SHOW_FIRST :: "The window was hidden while it was maximized or minimized. Show it before moving or resizing it.";
NULL_IN_TITLE :: "Window title cannot contain a null byte.";
NEGATIVE_LIMIT :: "A window size limit cannot be negative. 0 removes it.";
ANY_SIZE :: 0x7fff;
CROSSED_LIMITS :: "The smallest window size cannot exceed the largest.";
FIXED_SIZE :: "Only a window with WINDOW_RESIZABLE can be maximized.";
ONLY_AT_START :: "MSAA_4X_HINT, WINDOW_TRANSPARENT and INTERLACED_HINT count for the next init_window() only. Close this window first.";
ALWAYS_WAITS :: "This graphics card always waits for the monitor. VSYNC_HINT stays on.";

RENDERER_FLAGS :: ConfigFlags.VSYNC_HINT | .MSAA_4X_HINT | .WINDOW_TRANSPARENT;
START_FLAGS :: ConfigFlags.MSAA_4X_HINT | .WINDOW_TRANSPARENT | .INTERLACED_HINT;
ONE_TIME_FLAGS :: ConfigFlags.WINDOW_MINIMIZED | .WINDOW_MAXIMIZED;
LASTING_FLAGS :: ~(COVERING_MODES | ONE_TIME_FLAGS);
REMEMBERED_FLAGS :: ConfigFlags.WINDOW_ALWAYS_RUN | .WINDOW_HIGHDPI | .WINDOW_MOUSE_PASSTHROUGH | .INTERLACED_HINT | RENDERER_FLAGS;

drop_unusable_flags :: () {
    if (requested_flags & .WINDOW_MAXIMIZED) && !(requested_flags & .WINDOW_RESIZABLE) {
        logging.warn("init_window() ignores WINDOW_MAXIMIZED. %", FIXED_SIZE);
        requested_flags &= ~.WINDOW_MAXIMIZED;
    }
}

window_states :: () -> ConfigFlags {
    if window.handle == null return 0;

    states := (window.flags & REMEMBERED_FLAGS) | visible_mode();
    current := SDL_GetWindowFlags(window.handle);
    if current & .RESIZABLE      states |= .WINDOW_RESIZABLE;
    if current & .BORDERLESS     states |= .WINDOW_UNDECORATED;
    if current & .ALWAYS_ON_TOP  states |= .WINDOW_TOPMOST;
    if current & .HIDDEN         states |= .WINDOW_HIDDEN;
    if current & .MINIMIZED      states |= .WINDOW_MINIMIZED;
    if current & .MAXIMIZED      states |= .WINDOW_MAXIMIZED;
    if !is_window_focused()      states |= .WINDOW_UNFOCUSED;
    return states;
}

ask_renderer :: (flags: ConfigFlags) -> given: ConfigFlags {
    width, height := drawable_size();
    window.stop_renderer = backend.shutdown;
    given := backend.use_options(window.handle, width, height, .{
        unsynchronized = !(flags & .VSYNC_HINT), four_samples = xx (flags & .MSAA_4X_HINT), transparent = xx (flags & .WINDOW_TRANSPARENT)
    });
    given_flags: ConfigFlags;
    if !given.unsynchronized given_flags |= .VSYNC_HINT;
    if given.four_samples    given_flags |= .MSAA_4X_HINT;
    if given.transparent     given_flags |= .WINDOW_TRANSPARENT;
    return given_flags;
}

start_renderer_flags :: () {
    wanted := window.flags & RENDERER_FLAGS;
    given := ask_renderer(wanted);
    without := ifx wanted & ~given then tprint("opens the window without %", wanted & ~given) else "";
    leaves_on := ifx given & ~wanted then "leaves VSYNC_HINT on" else "";
    both := ifx without && leaves_on then " and " else "";
    if wanted != given logging.warn("init_window() %1%2%3. This graphics card does not offer it.", without, both, leaves_on);
    window.flags = (window.flags & ~RENDERER_FLAGS) | given;
}

keep_flags :: (flags: ConfigFlags, on: bool) {
    if on {
        window.flags |= flags;
        requested_flags |= flags;
    } else {
        window.flags &= ~flags;
        requested_flags &= ~flags;
    }
}

change_states :: (flags: ConfigFlags, on: bool) -> bool, string {
    if flags & COVERING_MODES {
        modes := covering_modes() & ~flags;
        if on modes = ifx flags & .FULLSCREEN_MODE then covering_modes() | (flags & COVERING_MODES) else .BORDERLESS_WINDOWED_MODE;
        covered, error := cover_monitor(modes);
        if !covered return false, error;
    }
    if flags & .WINDOW_MOUSE_PASSTHROUGH pass_mouse_through(on);
    ok := true;
    if flags & .WINDOW_RESIZABLE   ok &= SDL_SetWindowResizable(window.handle, on);
    if flags & .WINDOW_UNDECORATED ok &= show_title_bar(!on);
    if flags & .WINDOW_TOPMOST     ok &= SDL_SetWindowAlwaysOnTop(window.handle, on);
    if flags & .WINDOW_HIDDEN      ok &= ifx on then SDL_HideWindow(window.handle) else show_window();
    if flags & .WINDOW_MINIMIZED   ok &= ifx on then minimize_window() else restore_window();
    if flags & .WINDOW_MAXIMIZED   ok &= ifx on then maximize_window() else restore_window();
    return sdl_result(ok, "change the window state");
}

show_title_bar :: (on: bool) -> bool {
    hwnd := native_window();
    placement := Win.WINDOWPLACEMENT.{length = size_of(Win.WINDOWPLACEMENT)};
    outer, frame: Win.RECT;
    if !Win.GetWindowPlacement(hwnd, *placement) || !Win.GetWindowRect(hwnd, *outer) return refused_by_windows();
    if !SDL_SetWindowBordered(window.handle, on) return false;

    maximized := cast(bool) Win.IsZoomed(hwnd);
    if !maximized && !Win.IsIconic(hwnd) return true;

    Win.SetLastError(xx 0);
    style := cast,trunc(u32) Win.GetWindowLongW(hwnd, .GWL_STYLE);
    if !style && Win.GetLastError() return refused_by_windows();
    dpi := Win.GetDpiForWindow(hwnd);
    if !dpi return SDL_SetError("Windows gives no scale for the window");
    if !Win.AdjustWindowRectExForDpi(*frame, style, .FALSE, 0, dpi) return refused_by_windows();
    direction := cast(s32) ifx on then 1 else -1;
    using placement.rcNormalPosition;
    left   += frame.left * direction;
    top    += frame.top * direction;
    right  += frame.right * direction;
    bottom += frame.bottom * direction;
    placement.showCmd = xx ifx Win.IsWindowVisible(hwnd) then Win.SW_SHOW else Win.SW_HIDE;
    if !Win.SetWindowPlacement(hwnd, *placement) return refused_by_windows();
    return !maximized || fit_picture_into(outer);
}

refused_by_windows :: () -> bool {
    return SDL_SetError("Windows error %u", Win.GetLastError());
}

fit_picture_into :: (outer: Win.RECT) -> bool {
    flags: u32 = Win.SWP_FRAMECHANGED | Win.SWP_NOZORDER | Win.SWP_NOOWNERZORDER | Win.SWP_NOACTIVATE;
    if Win.SetWindowPos(native_window(), null, outer.left, outer.top, outer.right - outer.left, outer.bottom - outer.top, flags) return true;
    return refused_by_windows();
}

show_window :: () -> bool {
    if !(window.flags & .WINDOW_UNFOCUSED) return SDL_ShowWindow(window.handle);
    SDL_SetHint(SDL_HINT_WINDOW_ACTIVATE_WHEN_SHOWN, "0");
    defer SDL_ResetHint(SDL_HINT_WINDOW_ACTIVATE_WHEN_SHOWN);
    return SDL_ShowWindow(window.handle);
}

pass_mouse_through :: (on: bool) {
    hwnd := cast(Win.HWND) get_window_handle();
    opaque := SDL_GetWindowOpacity(window.handle) == 1;
    style := Win.GetWindowLongW(hwnd, .GWL_EXSTYLE);
    if on {
        Win.SetWindowLongW(hwnd, .GWL_EXSTYLE, style | Win.WS_EX_TRANSPARENT | Win.WS_EX_LAYERED);
        if opaque Win.SetLayeredWindowAttributes(hwnd, 0, 255, Win.LWA_ALPHA);
    } else {
        style &= ~Win.WS_EX_TRANSPARENT;
        if opaque style &= ~Win.WS_EX_LAYERED;
        Win.SetWindowLongW(hwnd, .GWL_EXSTYLE, style);
    }
}

make_movable :: () -> bool, string {
    if window.handle == null return false, NO_WINDOW;
    if window_has(.HIDDEN) && window_has(.MINIMIZED | .MAXIMIZED) {
        return false, SHOW_FIRST;
    }
    if window_has(.MINIMIZED) restore_window();
    if covering_modes() window.returns_maximized = false;
    else if window_has(.MAXIMIZED) SDL_RestoreWindow(window.handle);
    return true, "";
}

Window_Icons :: struct {
    small, big: Win.HICON;
}

window_icons: Window_Icons;

create_icon :: (images: [] Image, metric: Win.SYSTEM_METRICS_INDEX) -> Win.HICON, bool {
    side := Win.GetSystemMetrics(metric);
    closest := images[0];
    for images if size_distance(it, side) < size_distance(closest, side) closest = it;

    width, height := cast(s64) closest.width, cast(s64) closest.height;
    colors := alloc(width * height * 4);
    defer free(colors);
    for 0..width * height - 1 {
        from, to := closest.data.data + it * 4, cast(*u8) colors + it * 4;
        to[0], to[1], to[2], to[3] = from[2], from[1], from[0], from[3];
    }
    mask_size := (width + 15) / 16 * 2 * height;
    mask := alloc(mask_size);
    defer free(mask);
    memset(mask, 0xff, mask_size);
    icon := Win.CreateIcon(null, closest.width, closest.height, 1, 32, mask, colors);
    return icon, icon != null;
}

size_distance :: (image: Image, side: s32) -> s64 {
    return Math.abs(cast(s64) image.width * image.height - cast(s64) side * side);
}

destroy_icons :: (icons: Window_Icons) {
    if icons.small Win.DestroyIcon(icons.small);
    if icons.big Win.DestroyIcon(icons.big);
}

COVERING_MODES :: ConfigFlags.FULLSCREEN_MODE | .BORDERLESS_WINDOWED_MODE;

covering_modes :: () -> ConfigFlags {
    if !window_has(.FULLSCREEN | .HIDDEN) return 0;
    return window.flags & COVERING_MODES;
}

visible_mode :: () -> ConfigFlags {
    modes := covering_modes();
    return ifx modes & .FULLSCREEN_MODE then .FULLSCREEN_MODE else modes;
}

cover_monitor :: (modes: ConfigFlags) -> bool, string {
    if window.handle == null return false, NO_WINDOW;

    covered := covering_modes();
    if modes == covered return true, "";
    if window_has(.MINIMIZED) restore_window();
    if !covered prepare_return();
    place := window.ordinary;
    if !modes SDL_RestoreWindow(window.handle);
    if !covered || !modes {
        if !SDL_SetWindowFullscreen(window.handle, cast(bool) modes) return false, sdl_failure("change the fullscreen mode");
    }
    keep_flags(COVERING_MODES, false);
    keep_flags(modes, true);
    if modes return true, "";

    placed := SDL_SetWindowSize(window.handle, place.width, place.height) && SDL_SetWindowPosition(window.handle, place.x, place.y);
    if window.returns_maximized && window_has(.RESIZABLE) placed &= SDL_MaximizeWindow(window.handle);
    return sdl_result(placed, "return the window to its place");
}

prepare_return :: () {
    window.returns_maximized = is_window_maximized();
    if !window.returns_maximized return;

    if window.ordinary_monitor == window_monitor() return;
    using window.ordinary;
    center_x, center_y, known := centered_place(SDL_GetDisplayForWindow(window.handle), width, height);
    if known x, y = center_x, center_y;
}

remember_place :: () {
    window.ordinary = window_area();
    window.ordinary_monitor = window_monitor();
}

window_monitor :: () -> Win.HMONITOR {
    return Win.MonitorFromWindow(native_window(), .MONITOR_DEFAULTTONEAREST);
}

centered_place :: (display: SDL_DisplayID, width: s32, height: s32) -> x: s32, y: s32, known: bool {
    free_area: SDL_Rect;
    if !SDL_GetDisplayUsableBounds(display, *free_area) return 0, 0, false;
    if width >= free_area.w || height >= free_area.h return free_area.x, free_area.y, true;
    return free_area.x + (free_area.w - width) / 2, free_area.y + (free_area.h - height) / 2, true;
}

follow_window :: (data: *void, event: *SDL_Event) -> bool #c_call {
    if event.type != SDL_EVENT_WINDOW_MOVED && event.type != SDL_EVENT_WINDOW_RESIZED return true;
    push_context,defer_pop;
    if event.window.windowID != window.id return true;
    if event.type == SDL_EVENT_WINDOW_MOVED && window_has(.MAXIMIZED) return_picture_to_its_monitor(event.window.data1, event.window.data2);
    remember_size();
    if !window_has(.FULLSCREEN | .MAXIMIZED | .MINIMIZED) remember_place();
    fit_drawing_to_window();
    return true;
}

return_picture_to_its_monitor :: (x: s32, y: s32) {
    if Win.MonitorFromPoint(.{x, y}, .MONITOR_DEFAULTTONEAREST) == window_monitor() return;
    outer: Win.RECT;
    Win.GetWindowRect(native_window(), *outer);
    fit_picture_into(outer);
}

window_area :: () -> Window_Area {
    area: Window_Area;
    SDL_GetWindowPosition(window.handle, *area.x, *area.y);
    SDL_GetWindowSize(window.handle, *area.width, *area.height);
    return area;
}

render_size :: () -> s32, s32 {
    if frame.output_id return cast(s32) frame.width, cast(s32) frame.height;
    width, height := window_pixels();
    return width, height;
}

create_window :: (width: s64, height: s64, title: string, reader: Event_Reader) -> bool, string {
    if window.handle != null return false, "Close the current window before opening another.";
    if width <= 0 || height <= 0 return false, SIZE_NOT_POSITIVE;
    for byte: title if byte == 0 return false, NULL_IN_TITLE;

    SDL_SetMainReady();
    if reader == .LIBRARY && SDL_WasInit(.VIDEO) {
        return false, "Close the existing SDL video session before opening a window.";
    }
    video_initialized := SDL_InitSubSystem(.VIDEO);
    defer if window.handle == null {
        if video_initialized SDL_QuitSubSystem(.VIDEO);
        quit_sdl_if_idle(reader);
    }
    if !video_initialized {
        return false, tprint("Could not initialize SDL video (%).", to_string(SDL_GetError()));
    }

    drop_unusable_flags();
    flags := SDL_WindowFlags.HIGH_PIXEL_DENSITY | .HIDDEN;
    if requested_flags & .WINDOW_RESIZABLE   flags |= .RESIZABLE;
    if requested_flags & .WINDOW_UNDECORATED flags |= .BORDERLESS;
    if requested_flags & .WINDOW_TOPMOST     flags |= .ALWAYS_ON_TOP;
    if requested_flags & .WINDOW_TRANSPARENT flags |= .TRANSPARENT;
    #if !D3D12 flags |= .VULKAN;
    if flags & .TRANSPARENT SDL_SetHint(SDL_HINT_WINDOWS_ERASE_BACKGROUND_MODE, "always");
    defer if flags & .TRANSPARENT SDL_ResetHint(SDL_HINT_WINDOWS_ERASE_BACKGROUND_MODE);
    handle := SDL_CreateWindow(temp_c_string(title), to_s32(width), to_s32(height), flags);
    if handle == null {
        #if D3D12 operation :: "Could not create a Direct3D 12 window";
        else operation :: "Could not create a Vulkan window";

        return false, tprint("% (%).", operation, to_string(SDL_GetError()));
    }

    window.handle = handle;
    let_fonts_use_textures();
    window.id = SDL_GetWindowID(handle);
    window.reader = reader;
    remember_size();
    remember_place();
    SDL_AddEventWatch(follow_window, null);
    start_states := requested_flags & (COVERING_MODES | ONE_TIME_FLAGS | .WINDOW_MOUSE_PASSTHROUGH);
    window.flags = requested_flags & ~COVERING_MODES;
    requested_flags &= ~ONE_TIME_FLAGS;
    opened, error := change_states(start_states, true);
    if opened && !(requested_flags & .WINDOW_HIDDEN) opened, error = sdl_result(show_window(), "show the window");
    if !opened {
        SDL_RemoveEventWatch(follow_window, null);
        SDL_DestroyWindow(handle);
        window = .{};
        return false, error;
    }
    start_renderer_flags();
    window.clock.ready_ns = timing.now_ns();
    frame.clip_planes = .{};
    notice_window_size();
    remember_screenshot_folder();
    input.text_enabled = SDL_StartTextInput(handle);
    get_time();
    start_gamepads();
    return true, "";
}

quit_sdl_if_idle :: (reader: Event_Reader) {
    if reader == .LIBRARY && !SDL_WasInit(0) SDL_Quit();
}
