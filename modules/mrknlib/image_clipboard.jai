clipboard_image :: () -> Image, error: string {
    if platform.window.handle == null return .{}, NO_WINDOW;

    problem := "The clipboard holds no image.";
    for CLIPBOARD_IMAGE_TYPES {
        type := temp_c_string(it);
        if !SDL_HasClipboardData(type) continue;
        size: u64;
        data := cast(*u8) SDL_GetClipboardData(type, *size);
        if !data {
            problem = tprint("Could not read the clipboard image (%).", to_string(SDL_GetError()));
            continue;
        }
        defer SDL_free(data);
        image, error := decode_image(.{cast(s64) size, data});
        if !error return image, "";
        problem = tprint("Could not read the clipboard image. %", error);
    }
    return .{}, problem;
}

#scope_file

#import "Basic";
#import "Extensions/SDL3";
platform :: #import "mrknlib/platform"(Button_State);

NO_WINDOW :: "Open a window first.";
CLIPBOARD_IMAGE_TYPES :: string.["image/png", "image/bmp", "image/jpeg", "image/gif"];
