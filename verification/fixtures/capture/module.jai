check_clear :: (title: string, file: string, expected: [3] u8) -> bool {
    return check_image(title, file, 0, 0, null, expected);
}

check_image :: (title: string, file: string, width: s32, height: s32,
                rgb_at: (x: s64, y: s64) -> [3] u8, solid: [3] u8 = .[0, 0, 0]) -> bool {
    hwnd := fixture_window(title);
    if !hwnd return failure("find visible fixture window");

    client: Win.RECT;
    if !Win.GetClientRect(hwnd, *client) || client.right <= 0 || client.bottom <= 0 {
        return failure("read client dimensions");
    }
    if rgb_at && (client.right != width || client.bottom != height) {
        return failure(tprint("% expected %x%, got %x%", file, width, height, client.right, client.bottom));
    }
    count := cast(s64) client.right * client.bottom;
    if count > (0xffffffff - BMP_OFFSET) / size_of(Win.RGBQUAD) return failure("client too large for BMP");

    info: Win.BITMAPINFO;
    info.bmiHeader = .{
        biSize = size_of(Win.BITMAPINFOHEADER),
        biWidth = client.right, biHeight = -client.bottom,
        biPlanes = 1, biBitCount = 32, biCompression = Win.BI_RGB,
        biSizeImage = cast(u32) (count * size_of(Win.RGBQUAD))
    };

    dc := Win.CreateCompatibleDC(null);
    if !dc return failure("create memory DC");
    defer Win.DeleteDC(dc);
    bits: *void;
    bitmap := Win.CreateDIBSection(dc, *info, .DIB_RGB_COLORS, *bits, null, 0);
    if !bitmap return failure("create client bitmap");
    defer Win.DeleteObject(bitmap);
    previous := Win.SelectObject(dc, bitmap);
    if !previous return failure("select client bitmap");
    defer Win.SelectObject(dc, previous);

    pixels: [] Win.RGBQUAD = .{ count, cast(*Win.RGBQUAD) bits };
    flags := cast(Win.PRINT_WINDOW_FLAGS) (Win.PW_CLIENTONLY | Win.PW_RENDERFULLCONTENT);
    deadline := Win.GetTickCount64() + 5000;
    mismatch: s64;
    expected := solid;
    while true {
        memset(bits, solid[0] ^ 0xff, info.bmiHeader.biSizeImage);
        if !Win.PrintWindow(hwnd, dc, flags) || !Win.GdiFlush() return failure("print client area");

        mismatch = count;
        for pixels {
            if rgb_at expected = rgb_at(it_index % width, it_index / width);
            if it.rgbRed != expected[0] || it.rgbGreen != expected[1] || it.rgbBlue != expected[2] {
                mismatch = it_index;
                break;
            }
        }
        if mismatch == count || Win.GetTickCount64() >= deadline break;
        sleep_milliseconds(16);
    }

    if !save_bmp(file, *info.bmiHeader, bits) return failure(tprint("write %", file));
    if mismatch != count {
        pixel := pixels[mismatch];
        print("FAIL % pixel (%, %) RGB (%, %, %) expected %\n", file, mismatch % client.right,
            mismatch / client.right, pixel.rgbRed, pixel.rgbGreen, pixel.rgbBlue, expected);
        return false;
    }
    if rgb_at print("% %x% all % pixels matched\n", file, width, height, count);
    else print("% %x% all pixels RGB %\n", file, client.right, client.bottom, expected);
    return true;
}

#scope_file

#import "Basic";
#import "File";
#import "Windows_Utf8";
Win :: #import "Windows";

fixture_window :: (title: string) -> Win.HWND {
    name, ok, bytes := utf8_to_wide(title);
    if !ok || !name return null;
    defer free(name);

    hwnd := Win.FindWindowW(null, name);
    owner: u32;
    if !hwnd || Win.GetWindowThreadProcessId(hwnd, *owner) != Win.GetCurrentThreadId() ||
        owner != Win.GetCurrentProcessId() || !Win.IsWindowVisible(hwnd) || Win.IsIconic(hwnd) return null;

    actual := cast(*u16) alloc(bytes + 4);
    defer free(actual);
    if Win.GetWindowTextW(hwnd, actual, bytes / 2 + 2) != bytes / 2 || memcmp(actual, name, bytes) != 0 return null;
    return hwnd;
}

BMP_OFFSET :: size_of(Win.BITMAPFILEHEADER) + size_of(Win.BITMAPINFOHEADER);

save_bmp :: (path: string, info: *Win.BITMAPINFOHEADER, bits: *void) -> bool {
    file, ok := file_open(path, for_writing = true);
    if !ok return false;
    defer file_close(*file);

    header: Win.BITMAPFILEHEADER = .{ bfType = 0x4d42, bfOffBits = BMP_OFFSET, bfSize = BMP_OFFSET + info.biSizeImage };
    return file_write(*file, *header, size_of(Win.BITMAPFILEHEADER)) &&
        file_write(*file, info, info.biSize) && file_write(*file, bits, info.biSizeImage);
}

failure :: (action: string) -> bool {
    print("FAIL capture %\n", action);
    return false;
}
