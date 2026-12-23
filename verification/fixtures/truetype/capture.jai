capture_frame :: (title: string, path: string, marker: u8) -> bool {
    name, ok, _ := Wide.utf8_to_wide(title);
    if !ok return false;
    defer free(name);
    window := Win.FindWindowW(null, name);
    process: u32;
    if !window || Win.GetWindowThreadProcessId(window, *process) != Win.GetCurrentThreadId() ||
       process != Win.GetCurrentProcessId() return false;
    client: Win.RECT;
    if !Win.GetClientRect(window, *client) || client.right != WIDTH || client.bottom != HEIGHT return false;

    dc := Win.CreateCompatibleDC(null);
    if !dc return false;
    defer Win.DeleteDC(dc);
    info: Win.BITMAPINFO;
    info.bmiHeader = .{
        biSize = size_of(Win.BITMAPINFOHEADER),
        biWidth = WIDTH, biHeight = -HEIGHT,
        biPlanes = 1, biBitCount = 32, biCompression = Win.BI_RGB,
        biSizeImage = WIDTH * HEIGHT * 4,
    };
    pixels: *void;
    texture := Win.CreateDIBSection(dc, *info, .DIB_RGB_COLORS, *pixels, null, 0);
    if !texture return false;
    defer Win.DeleteObject(texture);
    previous := Win.SelectObject(dc, texture);
    if !previous return false;
    defer Win.SelectObject(dc, previous);

    flags := cast(Win.PRINT_WINDOW_FLAGS) (Win.PW_CLIENTONLY | Win.PW_RENDERFULLCONTENT);
    last := cast(*Win.RGBQUAD) pixels + WIDTH * HEIGHT - 1;
    deadline := Win.GetTickCount64() + 5000;
    while Win.GetTickCount64() < deadline {
        last.* = .{};
        if !Win.PrintWindow(window, dc, flags) || !Win.GdiFlush() return false;
        if last.rgbRed == marker && last.rgbGreen == 27 && last.rgbBlue == 59 {
            return save_capture(path, *info.bmiHeader, pixels);
        }
        sleep_milliseconds(16);
    }
    return false;
}

save_capture :: (path: string, info: *Win.BITMAPINFOHEADER, pixels: *void) -> bool {
    offset :: size_of(Win.BITMAPFILEHEADER) + size_of(Win.BITMAPINFOHEADER);
    header := Win.BITMAPFILEHEADER.{bfType = 0x4d42, bfOffBits = offset, bfSize = offset + info.biSizeImage};
    file, ok := file_open(path, for_writing = true);
    if !ok return false;
    defer file_close(*file);
    return file_write(*file, *header, size_of(Win.BITMAPFILEHEADER)) &&
           file_write(*file, info, info.biSize) && file_write(*file, pixels, info.biSizeImage);
}
