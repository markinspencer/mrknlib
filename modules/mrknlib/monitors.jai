get_monitor_count :: () -> s32 {
    displays := monitors();
    defer SDL_free(displays.data);
    return cast(s32) displays.count;
}

get_current_monitor :: () -> s32 {
    displays := monitors();
    defer SDL_free(displays.data);
    if !displays return 0;

    current := SDL_GetDisplayForWindow(window.handle);
    for displays if it == current return cast(s32) it_index;
    return 0;
}

get_monitor_position :: (monitor: s32) -> Vector2 {
    bounds := monitor_bounds(monitor);
    return .{xx bounds.x, xx bounds.y};
}

get_monitor_width :: (monitor: s32) -> s32 {
    bounds := monitor_bounds(monitor);
    return bounds.w;
}

get_monitor_height :: (monitor: s32) -> s32 {
    bounds := monitor_bounds(monitor);
    return bounds.h;
}

get_monitor_physical_width :: (monitor: s32) -> s32 {
    return device_measure(monitor, Win.HORZSIZE);
}

get_monitor_physical_height :: (monitor: s32) -> s32 {
    return device_measure(monitor, Win.VERTSIZE);
}

get_monitor_refresh_rate :: (monitor: s32) -> s32 {
    display := monitor_display(monitor);
    if !display return 0;

    mode := SDL_GetDesktopDisplayMode(display);
    if mode == null return 0;
    return cast(s32) (mode.refresh_rate + 0.5);
}

get_monitor_name :: (monitor: s32) -> string {
    display := monitor_display(monitor);
    if !display return "";

    name := SDL_GetDisplayName(display);
    if name == null return "";
    return copy_temporary_string(to_string(name));
}

#scope_module

monitor_display :: (monitor: s32) -> SDL_DisplayID {
    displays := monitors();
    defer SDL_free(displays.data);
    if monitor < 0 || monitor >= displays.count return 0;
    return displays[monitor];
}

#scope_file

#import "Basic";
#import "Extensions/SDL3";
#import "Math";
Win :: #import "Windows";
platform :: #import "mrknlib/platform";
using platform;

monitors :: () -> [] SDL_DisplayID {
    if window.handle == null return .[];

    count: s32;
    displays := SDL_GetDisplays(*count);
    if displays == null return .[];
    return .{count, displays};
}

monitor_bounds :: (monitor: s32) -> SDL_Rect {
    bounds: SDL_Rect;
    display := monitor_display(monitor);
    if display SDL_GetDisplayBounds(display, *bounds);
    return bounds;
}

device_measure :: (monitor: s32, measure: s32) -> s32 {
    display := monitor_display(monitor);
    if !display return 0;

    handle := SDL_GetPointerProperty(SDL_GetDisplayProperties(display), SDL_PROP_DISPLAY_WINDOWS_HMONITOR_POINTER, null);
    info := Win.MONITORINFOEXW.{cbSize = size_of(Win.MONITORINFOEXW)};
    if !Win.GetMonitorInfoW(handle, cast(Win.LPMONITORINFO) *info) return 0;

    device := Win.CreateDCW(null, info.szDevice.data);
    if device == null return 0;
    defer Win.DeleteDC(device);
    return Win.GetDeviceCaps(device, measure);
}
