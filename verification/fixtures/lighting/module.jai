save_frame :: (title: string, path: string, width: s32, height: s32, marker: u8) -> bool {
    hwnd := Win.FindWindowA(null, temp_c_string(title));
    process: u32;
    if !hwnd || Win.GetWindowThreadProcessId(hwnd, *process) != Win.GetCurrentThreadId() ||
       process != Win.GetCurrentProcessId() || !Win.IsWindowVisible(hwnd) || Win.IsIconic(hwnd) return false;

    client: Win.RECT;
    if !Win.GetClientRect(hwnd, *client) || client.right != width || client.bottom != height return false;
    info: Win.BITMAPINFO = .{bmiHeader = .{
        biSize = size_of(Win.BITMAPINFOHEADER), biWidth = width, biHeight = -height, biPlanes = 1,
        biBitCount = 32, biCompression = Win.BI_RGB, biSizeImage = xx (4 * width * height)
    }};

    dc := Win.CreateCompatibleDC(null);
    if !dc return false;
    defer Win.DeleteDC(dc);
    bits: *void;
    bitmap := Win.CreateDIBSection(dc, *info, .DIB_RGB_COLORS, *bits, null, 0);
    if !bitmap return false;
    defer Win.DeleteObject(bitmap);
    previous := Win.SelectObject(dc, bitmap);
    if !previous return false;
    defer Win.SelectObject(dc, previous);

    pixels := cast(*Win.RGBQUAD) bits;
    flags := cast(Win.PRINT_WINDOW_FLAGS) (Win.PW_CLIENTONLY | Win.PW_RENDERFULLCONTENT);
    index := (height-3) * width + width-3;
    deadline := Win.GetTickCount64() + 5000;
    while true {
        memset(bits, 0, info.bmiHeader.biSizeImage);
        if !Win.PrintWindow(hwnd, dc, flags) || !Win.GdiFlush() return false;
        pixel := pixels[index];
        if pixel.rgbRed == marker && pixel.rgbGreen == 93 && pixel.rgbBlue == 221 break;
        if Win.GetTickCount64() >= deadline return false;
        sleep_milliseconds(16);
    }

    file, ok := file_open(path, for_writing = true);
    if !ok return false;
    defer file_close(*file);
    offset :: size_of(Win.BITMAPFILEHEADER) + size_of(Win.BITMAPINFOHEADER);
    header := Win.BITMAPFILEHEADER.{bfType = 0x4d42, bfOffBits = offset, bfSize = offset + info.bmiHeader.biSizeImage};
    return file_write(*file, *header, size_of(header)) &&
           file_write(*file, *info.bmiHeader, size_of(info.bmiHeader)) &&
           file_write(*file, bits, info.bmiHeader.biSizeImage);
}

#scope_file

#import "Basic";
#import "File";
Win :: #import "Windows";
