#load "dummy_input.jai";

Offer :: struct {
    type: string;
    bytes: [] u8;
}

offers: [] Offer;
RED_AND_CLEAR :: u8.[250, 10, 20, 255, 30, 240, 40, 0];
BLUE :: u8.[5, 6, 200, 7, 8, 210];

supply :: (user_data: *void, type: *u8, size: *u64) -> *void #c_call {
    push_context #Context.{} {
        for offers if it.type == to_string(type) {
            size.* = xx it.bytes.count;
            return it.bytes.data;
        }
        return null;
    }
}

offer :: (choices: [] Offer) {
    offers = choices;
    types: [8] *u8;
    for choices types[it_index] = temp_c_string(it.type);
    check(SDL.SDL_SetClipboardData(supply, null, null, types.data, xx choices.count), "offer clipboard data");
}

expect_pixels :: (label: string, format: m.PixelFormat, pixels: [] u8) {
    image, error := m.get_clipboard_image();
    defer m.unload_image(image);
    check(!error && image.width == 2 && image.height == 1 && image.format == format, "%: % by % % (%)", label,
        image.width, image.height, image.format, error);
    check(cast(string) image.data == cast(string) pixels, "%: %, expected %", label, image.data, pixels);
}

expect_no_image :: (label: string, reason: string) {
    image, error := m.get_clipboard_image();
    check(!image.data.data && error == reason, "%: % bytes and '%', expected '%'", label, image.data.count, error, reason);
}

encoded :: (pixels: [] u8, format: m.PixelFormat, file_type: string) -> [] u8 {
    image, error := m.image_copy(.{data = pixels, width = 2, height = 1, format = format});
    check(!error, "make a fixture image: %", error);
    defer m.unload_image(image);
    bytes, encode_error := m.export_image_to_memory(image, file_type);
    check(!encode_error, "encode a fixture image: %", encode_error);
    return bytes;
}

session :: () {
    NO_WINDOW :: "Call init_window() first.";
    NOTHING :: "The clipboard holds no image.";
    before := live_allocations();
    expect_no_image("without a window", NO_WINDOW);
    open_fixture_window();
    expect_no_image("empty clipboard", NOTHING);
    m.set_clipboard_text("only text");
    expect_no_image("clipboard with text", NOTHING);

    png := encoded(RED_AND_CLEAR, .UNCOMPRESSED_R8G8B8A8, "png");
    bmp := encoded(BLUE, .UNCOMPRESSED_R8G8B8, "bmp");
    offer(.[.{"image/png", png}]);
    expect_pixels("PNG", .UNCOMPRESSED_R8G8B8A8, RED_AND_CLEAR);
    expect_pixels("PNG read twice", .UNCOMPRESSED_R8G8B8A8, RED_AND_CLEAR);
    offer(.[.{"text/html", cast([] u8) "<img>"}, .{"image/bmp", bmp}]);
    expect_pixels("BMP beside text", .UNCOMPRESSED_R8G8B8, BLUE);
    offer(.[.{"image/bmp", bmp}, .{"image/png", png}]);
    expect_pixels("PNG beside BMP", .UNCOMPRESSED_R8G8B8A8, RED_AND_CLEAR);

    cut: [] u8 = .{png.count - 1, png.data};
    offer(.[.{"image/png", cut}, .{"image/bmp", bmp}]);
    expect_pixels("damaged PNG beside BMP", .UNCOMPRESSED_R8G8B8, BLUE);
    offer(.[.{"image/png", cut}]);
    image, error := m.get_clipboard_image();
    check(!image.data.data && error, "a damaged PNG gave % bytes", image.data.count);
    offer(.[.{"image/webp", png}]);
    expect_no_image("another image type", NOTHING);

    m.close_window();
    array_free(png);
    array_free(bmp);
    expect_no_image("after the window closed", NO_WINDOW);
    left := live_allocations() - before;
    check(left == 0, "% allocations left after close", left);
}

main :: () {
    run_in_both_modes(session);
    print("PASS clipboard image\n");
}
