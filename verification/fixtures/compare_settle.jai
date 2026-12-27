SETTLE_BYTES :: 256 * 1024 * 1024;
SETTLE_REFRESHES :: 60;
SETTLE_REFRESH_MS :: 1000.0 / 60;
SETTLE_PHASE_MS :: 5.0;
SETTLE_SPIN_MS :: 4.0;

Settled :: struct {
    window: Win.HWND;
    composed, primed, due, primers, zeroed: s64;
}

settle :: (title: string, primer: Scene, background: mrknlib.Color) -> Settled {
    settled: Settled;
    settled.window = Win.FindWindowA(null, temp_c_string(title));
    check(settled.window != null, "find the comparison window");
    check(show_uncovered(settled.window), "find a monitor that shows the whole comparison window uncovered");
    refill_zeroed_pages();
    check(DwmFlush() >= 0, "wait for desktop composition");
    settled.composed = ticks();
    settled.due = settled.composed + in_ticks(SETTLE_REFRESHES * SETTLE_REFRESH_MS + SETTLE_PHASE_MS);
    while ticks() < settled.due - in_ticks(SETTLE_SPIN_MS) {
        sample := scene_frame(primer, background, serialized = true);
        settled.primed = sample.wait.finish;
        settled.primers += 1;
    }
    settled.zeroed = zeroed_pages();
    check(uncovered(settled.window), "keep the whole comparison window uncovered before the start");
    check(ticks() < settled.due, "finish the primer frames before the start is due");
    spin_until(settled.due);
    return settled;
}

write_settled :: (settled: Settled) {
    rect: Win.RECT;
    check(Win.GetWindowRect(settled.window, *rect) != 0, "read the window position");
    print("SETTLE\t%\t%\t%\t%\t%\t%\t%\t%\t%\n", settled.composed, settled.primed, settled.due, settled.primers,
          settled.zeroed, rect.left, rect.top, rect.right, rect.bottom);
}

show_uncovered :: (window: Win.HWND) -> bool {
    areas: Work_Areas;
    Win.EnumDisplayMonitors(lpfnEnum = add_work_area, dwData = cast(Win.LPARAM) *areas);
    rect: Win.RECT;
    check(Win.GetWindowRect(window, *rect) != 0, "read the window size");
    width, height := rect.right - rect.left, rect.bottom - rect.top;
    for 0..areas.count - 1 {
        area := areas.items[it];
        if area.right - area.left < width || area.bottom - area.top < height continue;
        x := area.left + (area.right - area.left - width) / 2;
        y := area.top + (area.bottom - area.top - height) / 2;
        SWP_NOSIZE :: 0x1;
        SWP_NOACTIVATE :: 0x10;
        check(Win.SetWindowPos(window, null, x, y, 0, 0, SWP_NOSIZE | SWP_NOACTIVATE) != 0, "place the comparison window");
        mrknlib.poll_input_events();
        if uncovered(window) return true;
    }
    return false;
}

Work_Areas :: struct {
    count: s64;
    items: [16] Win.RECT;
}

add_work_area :: (monitor: Win.HMONITOR, device: Win.HDC, rect: Win.LPRECT, data: Win.LPARAM) -> Win.WINBOOL #c_call {
    areas := cast(*Work_Areas) data;
    info: Win.MONITORINFO;
    info.cbSize = size_of(Win.MONITORINFO);
    if areas.count == areas.items.count return 0;
    if Win.GetMonitorInfoA(monitor, *info) == 0 return 0;
    areas.items[areas.count] = info.rcWork;
    areas.count += 1;
    return 1;
}

uncovered :: (window: Win.HWND) -> bool {
    rect: Win.RECT;
    check(Win.GetWindowRect(window, *rect) != 0, "read the window position");
    for row: 1..9 {
        for column: 1..16 {
            point := Win.POINT.{rect.left + (rect.right - rect.left) * xx column / 17, rect.top + (rect.bottom - rect.top) * xx row / 10};
            if Win.WindowFromPoint(point) != window return false;
        }
    }
    return true;
}

refill_zeroed_pages :: () {
    data := cast(*u8) VirtualAlloc(null, SETTLE_BYTES, 0x3000, 0x4);
    check(data != null, "allocate memory pages");
    for 0..SETTLE_BYTES / 4096 - 1 data[it * 4096] = 1;
    check(VirtualFree(data, 0, 0x8000) != 0, "release memory pages");
}

zeroed_pages :: () -> s64 {
    lists: Memory_Lists;
    check(NtQuerySystemInformation(80, *lists, size_of(Memory_Lists), null) == 0, "read the memory page lists");
    return xx lists.zeroed;
}

Memory_Lists :: struct {
    zeroed, free, modified, no_write, bad: u64;
    standby, repurposed: [8] u64;
    page_file: u64;
}

in_ticks :: (milliseconds: float64) -> s64 {
    frequency: s64;
    check(Win.QueryPerformanceFrequency(*frequency) != 0, "read performance counter frequency");
    return cast(s64) (milliseconds * cast(float64) frequency / 1000);
}

spin_until :: (due: s64) {
    while ticks() < due {}
}

VirtualAlloc :: (address: *void, size: u64, kind: u32, protection: u32) -> *void #foreign kernel32;
VirtualFree :: (address: *void, size: u64, kind: u32) -> s32 #foreign kernel32;
NtQuerySystemInformation :: (kind: s32, data: *void, size: u32, needed: *u32) -> s32 #foreign ntdll;
DwmFlush :: () -> s32 #foreign dwmapi;
kernel32 :: #library,system "kernel32";
ntdll :: #library,system "ntdll";
dwmapi :: #library,system "dwmapi";
