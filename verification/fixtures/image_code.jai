#import "Basic";
#import "String";
Library :: #import "mrknlib";

LEVEL_BYTES :: u8.[
    0x00, 0x01, 0x0f, 0x10, 0x7f, 0x80, 0xff, 0xf0, 9, 10, 11, 12, 13, 14, 15, 16, 17, 18, 19, 20, 21, 22, 23, 24, 25,
    26, 27, 28, 29, 30, 31, 32, 33, 34, 35, 36, 37, 38, 39, 40, 41, 42, 43, 44, 45, 46, 47, 48, 49, 50, 51, 52, 53, 54,
];

require :: (condition: bool, format: string, args: ..Any) {
    if condition return;
    print("FAIL %\n", tprint(format, ..args));
    exit(1);
}

Saved :: struct {
    path: string;
    source: string;
    accepts := true;
}

save :: (path: string, text: string, user_data: *void) -> bool {
    saved := cast(*Saved) user_data;
    if !saved.accepts return false;
    saved.path = copy_string(path);
    saved.source = copy_string(text);
    return true;
}

exported_source :: () -> string {
    saved: Saved;
    Library.set_save_file_text_callback(save, *saved);
    defer Library.set_save_file_text_callback(null);
    image: Library.Image = .{width = 5, height = 3, format = .UNCOMPRESSED_R8G8B8, mipmaps = 3, data = LEVEL_BYTES};
    Library.export_image_as_code(image, "art/ship 2.jai");
    return saved.source;
}

check_compiled_image :: () {
    require(SHIP_2_IMAGE.width == 5 && SHIP_2_IMAGE.height == 3 && SHIP_2_IMAGE.format == .UNCOMPRESSED_R8G8B8 && SHIP_2_IMAGE.mipmaps == 3,
        "the compiled image is %", SHIP_2_IMAGE);
    require(cast(string) SHIP_2_IMAGE.data == cast(string) LEVEL_BYTES, "the compiled image has the pixels %", SHIP_2_IMAGE.data);
    copy, error := Library.image_copy(SHIP_2_IMAGE);
    require(!error && copy.data.data != SHIP_2_IMAGE.data.data, "the compiled image could not be copied: %", error);
    converted, convert_error := Library.image_format(*copy, .UNCOMPRESSED_R8G8B8A8);
    require(converted, "a copy of the compiled image could not be edited: %", convert_error);
    color := Library.get_image_color(copy, 1, 0);
    require(color == Library.Color.{0x10, 0x7f, 0x80, 255}, "pixel 1 of the compiled image is %", color);
    Library.unload_image(copy);
    print("Compiled image\n");
}

check_names :: () {
    saved: Saved;
    Library.set_save_file_text_callback(save, *saved);
    defer Library.set_save_file_text_callback(null);
    image: Library.Image = .{width = 1, height = 1, format = .UNCOMPRESSED_GRAYSCALE, data = .[7]};

    names := string.["ship.jai", "SHIP_IMAGE", "some/path.v2.jai", "PATH_V2_IMAGE", "2nd-try.jai", "_2ND_TRY_IMAGE",
                     "if.jai", "IF_IMAGE", "caf\xC3\xA9.jai", "CAF___IMAGE"];
    for 0..names.count / 2 - 1 {
        file_name, name := names[it * 2], names[it * 2 + 1];
        saved.source = "";
        ok, error := Library.export_image_as_code(image, file_name);
        require(ok && !error && saved.path == file_name, "% failed: %", file_name, error);
        require(begins_with(saved.source, tprint("% ::", name)), "% gave the source %", file_name, saved.source);
    }

    saved.source = "";
    ok, error := Library.export_image_as_code(.{}, "path.jai");
    require(!ok && error && !saved.source, "an empty image was exported");
    saved.accepts = false;
    ok, error = Library.export_image_as_code(image, "path.jai");
    require(!ok && error, "a declined write reported success");
    print("Names and failures\n");
}

main :: () {
    check_compiled_image();
    check_names();
    print("PASS image code\n");
}

#insert #run exported_source();
