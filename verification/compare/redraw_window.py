import ctypes
from array import array
from ctypes import wintypes
from hashlib import sha256
import json
from queue import Empty, Queue
import sys
import threading
import time


SIZE, MARGIN = 100, 10
RESERVED = (1280 + 64, 720 + 128)
COLORS = (0x202020, 0x222222)
REFRESHES_TO_APPEAR = 10
DISPLAY_CHANGED = 0x007E
TOPMOST_TOOL_WITHOUT_FOCUS = 0x08000088
POPUP = 0x80000000
SHOW_WITHOUT_FOCUS = 4
WINDOW_ABOVE = 3
CLOAKED = 14
HIGHEST_PRIORITY = 2
PER_MONITOR_AWARE = -4
PRIMARY = 1

user32 = ctypes.WinDLL("user32", use_last_error=True)
gdi32 = ctypes.WinDLL("gdi32", use_last_error=True)
kernel32 = ctypes.WinDLL("kernel32", use_last_error=True)
dwmapi = ctypes.WinDLL("dwmapi")

Procedure = ctypes.WINFUNCTYPE(ctypes.c_ssize_t, wintypes.HWND, wintypes.UINT, wintypes.WPARAM, wintypes.LPARAM)
HANDLES = (
    (kernel32.GetModuleHandleW, wintypes.HMODULE, [wintypes.LPCWSTR]),
    (kernel32.GetCurrentThread, wintypes.HANDLE, []),
    (kernel32.SetThreadPriority, wintypes.BOOL, [wintypes.HANDLE, ctypes.c_int]),
    (user32.DefWindowProcW, ctypes.c_ssize_t, [wintypes.HWND, wintypes.UINT, wintypes.WPARAM, wintypes.LPARAM]),
    (user32.CreateWindowExW, wintypes.HWND, [wintypes.DWORD, wintypes.LPCWSTR, wintypes.LPCWSTR, wintypes.DWORD, *[ctypes.c_int] * 4,
                                             wintypes.HWND, wintypes.HMENU, wintypes.HINSTANCE, wintypes.LPVOID]),
    (user32.ShowWindow, wintypes.BOOL, [wintypes.HWND, ctypes.c_int]),
    (user32.IsWindowVisible, wintypes.BOOL, [wintypes.HWND]),
    (user32.IsIconic, wintypes.BOOL, [wintypes.HWND]),
    (user32.GetWindow, wintypes.HWND, [wintypes.HWND, wintypes.UINT]),
    (user32.GetWindowRect, wintypes.BOOL, [wintypes.HWND, ctypes.POINTER(wintypes.RECT)]),
    (user32.GetForegroundWindow, wintypes.HWND, []),
    (user32.GetWindowThreadProcessId, wintypes.DWORD, [wintypes.HWND, ctypes.POINTER(wintypes.DWORD)]),
    (user32.GetDC, wintypes.HDC, [wintypes.HWND]),
    (user32.ReleaseDC, ctypes.c_int, [wintypes.HWND, wintypes.HDC]),
    (user32.FillRect, ctypes.c_int, [wintypes.HDC, ctypes.POINTER(wintypes.RECT), wintypes.HBRUSH]),
    (user32.MonitorFromPoint, wintypes.HMONITOR, [wintypes.POINT, wintypes.DWORD]),
    (user32.GetMonitorInfoW, wintypes.BOOL, [wintypes.HMONITOR, wintypes.LPVOID]),
    (user32.EnumDisplaySettingsW, wintypes.BOOL, [wintypes.LPCWSTR, wintypes.DWORD, wintypes.LPVOID]),
    (user32.SetProcessDpiAwarenessContext, wintypes.BOOL, [ctypes.c_void_p]),
    (user32.PeekMessageW, wintypes.BOOL, [ctypes.POINTER(wintypes.MSG), wintypes.HWND, wintypes.UINT, wintypes.UINT, wintypes.UINT]),
    (user32.DispatchMessageW, ctypes.c_ssize_t, [ctypes.POINTER(wintypes.MSG)]),
    (gdi32.CreateSolidBrush, wintypes.HBRUSH, [wintypes.COLORREF]),
    (gdi32.GetPixel, wintypes.COLORREF, [wintypes.HDC, ctypes.c_int, ctypes.c_int]),
    (gdi32.GdiFlush, wintypes.BOOL, []),
    (dwmapi.DwmFlush, ctypes.c_long, []),
    (dwmapi.DwmGetWindowAttribute, ctypes.c_long, [wintypes.HWND, wintypes.DWORD, wintypes.LPVOID, wintypes.DWORD]),
)
for function, result, arguments in HANDLES:
    function.restype, function.argtypes = result, arguments


class WindowClass(ctypes.Structure):
    _fields_ = [("style", wintypes.UINT), ("procedure", Procedure), ("class_extra", ctypes.c_int), ("window_extra", ctypes.c_int),
                ("instance", wintypes.HINSTANCE), ("icon", wintypes.HANDLE), ("cursor", wintypes.HANDLE),
                ("background", wintypes.HANDLE), ("menu", wintypes.LPCWSTR), ("name", wintypes.LPCWSTR)]


class MonitorInfo(ctypes.Structure):
    _fields_ = [("size", wintypes.DWORD), ("area", wintypes.RECT), ("work", wintypes.RECT), ("flags", wintypes.DWORD),
                ("name", wintypes.WCHAR * 32)]


class DisplayMode(ctypes.Structure):
    _fields_ = [("name", wintypes.WCHAR * 32), ("versions", wintypes.WORD * 2), ("size", wintypes.WORD), ("extra", wintypes.WORD),
                ("fields", wintypes.DWORD), ("position", ctypes.c_long * 2), ("orientation", wintypes.DWORD),
                ("fixed_output", wintypes.DWORD), ("printing", ctypes.c_short * 5), ("form", wintypes.WCHAR * 32),
                ("pixels_per_inch", wintypes.WORD), ("bits_per_pixel", wintypes.DWORD), ("width", wintypes.DWORD),
                ("height", wintypes.DWORD), ("flags", wintypes.DWORD), ("refresh_hz", wintypes.DWORD), ("unused", wintypes.DWORD * 8)]


class Lost(Exception):
    pass


def need(condition, reason):
    if not condition:
        raise Lost(reason)


def sides(rect):
    return [rect.left, rect.top, rect.right, rect.bottom]


def overlap(first, second):
    return first[0] < second[2] and second[0] < first[2] and first[1] < second[3] and second[1] < first[3]


def bounds(window):
    rect = wintypes.RECT()
    return sides(rect) if user32.GetWindowRect(window, ctypes.byref(rect)) else None


def owner(window):
    process = wintypes.DWORD()
    user32.GetWindowThreadProcessId(window, ctypes.byref(process))
    return process.value


def shown_bounds(window):
    cloaked = wintypes.DWORD()
    dwmapi.DwmGetWindowAttribute(window, CLOAKED, ctypes.byref(cloaked), ctypes.sizeof(cloaked))
    return bounds(window) if user32.IsWindowVisible(window) and not user32.IsIconic(window) and not cloaked.value else None


def display(monitor):
    info, mode = MonitorInfo(size=ctypes.sizeof(MonitorInfo)), DisplayMode(size=ctypes.sizeof(DisplayMode))
    need(user32.GetMonitorInfoW(monitor, ctypes.byref(info)) and
         user32.EnumDisplaySettingsW(info.name, 0xFFFFFFFF, ctypes.byref(mode)), "cannot read the display settings")
    return {"name": info.name, "area": sides(info.area), "work_area": sides(info.work), "width": mode.width, "height": mode.height,
            "refresh_hz": mode.refresh_hz, "orientation": mode.orientation, "bits_per_pixel": mode.bits_per_pixel}


def corners(work):
    left, top, right, bottom = work
    for x, y in ((left + MARGIN, bottom - MARGIN - SIZE), (right - MARGIN - SIZE, bottom - MARGIN - SIZE),
                 (right - MARGIN - SIZE, top + MARGIN), (left + MARGIN, top + MARGIN)):
        yield [x, y, x + SIZE, y + SIZE]


def free_corner(shown):
    left, top, right, bottom = shown["area"]
    middle_x, middle_y = (left + right) // 2, (top + bottom) // 2
    width, height = RESERVED
    benchmark = [middle_x - width // 2, middle_y - height // 2, middle_x + width // 2, middle_y + height // 2]
    found = next((corner for corner in corners(shown["work_area"]) if not overlap(corner, benchmark)), None)
    need(found, f"the display {shown['width']}x{shown['height']} has no free corner beside the benchmark window")
    return found


class Rectangle:
    def __init__(self):
        self.monitor = user32.MonitorFromPoint(wintypes.POINT(0, 0), PRIMARY)
        self.display = display(self.monitor)
        self.place = free_corner(self.display)
        self.area = wintypes.RECT(0, 0, SIZE, SIZE)
        self.brushes = [gdi32.CreateSolidBrush(color) for color in COLORS]
        need(all(self.brushes), "cannot create a brush")
        self.display_changed = False
        self.drawn = 0
        self.procedure = Procedure(self.receive)
        instance = kernel32.GetModuleHandleW(None)
        kind = WindowClass(procedure=self.procedure, instance=instance, name="mrknlib_redraw")
        need(user32.RegisterClassW(ctypes.byref(kind)), "cannot register the window class")
        self.window = user32.CreateWindowExW(TOPMOST_TOOL_WITHOUT_FOCUS, kind.name, "mrknlib redraw", POPUP, *self.place[:2], SIZE, SIZE,
                                             None, None, instance, None)
        need(self.window, "cannot create the window")
        user32.ShowWindow(self.window, SHOW_WITHOUT_FOCUS)

    def receive(self, window, message, first, second):
        self.display_changed |= message == DISPLAY_CHANGED
        return user32.DefWindowProcW(window, message, first, second)

    def pump(self):
        message = wintypes.MSG()
        while user32.PeekMessageW(ctypes.byref(message), None, 0, 0, 1):
            user32.DispatchMessageW(ctypes.byref(message))
        need(not self.display_changed, "the display settings changed")

    def draw(self):
        need(dwmapi.DwmFlush() == 0, "DwmFlush failed")
        context = user32.GetDC(self.window)
        need(context, "GetDC failed")
        filled = user32.FillRect(context, ctypes.byref(self.area), self.brushes[(self.drawn + 1) % 2])
        flushed = gdi32.GdiFlush()
        released = user32.ReleaseDC(self.window, context)
        need(filled and flushed and released, "drawing the rectangle failed")
        self.drawn += 1

    def inspect(self):
        self.pump()
        need(display(self.monitor) == self.display, "the display settings changed")
        need(shown_bounds(self.window) == self.place, "the rectangle was hidden or moved")
        above = self.window
        while above := user32.GetWindow(above, WINDOW_ABOVE):
            cover = shown_bounds(above)
            need(not cover or not overlap(cover, self.place), f"a window of process {owner(above)} covers the rectangle")

    def inspect_benchmark(self, benchmark):
        middle = [(benchmark[0] + benchmark[2]) // 2, (benchmark[1] + benchmark[3]) // 2]
        need(overlap([*middle, middle[0] + 1, middle[1] + 1], self.display["area"]), "the benchmark window is on another display")
        need(not overlap(benchmark, self.place), "the benchmark window overlaps the rectangle")

    def seen(self):
        for _ in range(REFRESHES_TO_APPEAR):
            need(dwmapi.DwmFlush() == 0, "DwmFlush failed")
            screen = user32.GetDC(None)
            color = gdi32.GetPixel(screen, self.place[0] + SIZE // 2, self.place[1] + SIZE // 2)
            user32.ReleaseDC(None, screen)
            if color == COLORS[self.drawn % 2]:
                return
        raise Lost(f"the screen shows color {color:06x} in place of the rectangle")

    def prove_visible(self):
        for _ in COLORS:
            self.draw()
            self.seen()
        self.inspect()

    def follow(self, process, commands):
        ticks, benchmark = array("q"), None
        while commands.empty():
            window = user32.GetForegroundWindow()
            place = bounds(window) if window and owner(window) == process else None
            if not place:
                self.pump()
                time.sleep(0.005)
                continue
            benchmark = place
            self.inspect()
            self.inspect_benchmark(benchmark)
            self.draw()
            ticks.append(time.perf_counter_ns())
        self.inspect()
        self.seen()
        return ticks, benchmark


def next_command(rectangle, commands):
    while True:
        rectangle.pump()
        try:
            return commands.get(timeout=0.05)
        except Empty:
            pass


def read_commands(commands):
    for line in sys.stdin:
        commands.put(json.loads(line))
    commands.put(None)


def say(event, **fields):
    print(json.dumps({"event": event, **fields}), flush=True)


def serve(log, commands):
    rectangle = Rectangle()
    rectangle.prove_visible()
    say("ready", rectangle=rectangle.place, colors=COLORS, display=rectangle.display)
    total, digest, followed = 0, sha256(), {}
    while command := next_command(rectangle, commands):
        if command["command"] == "follow":
            ticks, benchmark = rectangle.follow(command["process"], commands)
            log.write(ticks)
            log.flush()
            digest.update(ticks)
            total += len(ticks)
            followed = {"process": command["process"], "ticks": len(ticks), "benchmark_window": benchmark}
        elif command["command"] == "release":
            say("released", **followed)
        else:
            return {"ticks": total, "sha256": digest.hexdigest()}
    raise Lost("the runner ended without stopping the helper")


def main(path):
    commands = Queue()
    threading.Thread(target=read_commands, args=(commands,), daemon=True).start()
    try:
        need(user32.SetProcessDpiAwarenessContext(ctypes.c_void_p(PER_MONITOR_AWARE)) and
             kernel32.SetThreadPriority(kernel32.GetCurrentThread(), HIGHEST_PRIORITY), "cannot prepare the drawing thread")
        with open(path, "xb") as log:
            stopped = serve(log, commands)
        say("stopped", **stopped)
    except (Lost, OSError) as error:
        say("failed", reason=str(error))
        return 1
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1]))
