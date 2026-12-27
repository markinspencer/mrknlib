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
    Library.set_write_text_callback(save, *saved);
    defer Library.set_write_text_callback(null);
    image: Library.Image = .{width = 5, height = 3, format = .UNCOMPRESSED_R8G8B8, mip_levels = 3, pixels = LEVEL_BYTES};
    Library.export_image_code("ship.jai", image, "Ship_2");
    return saved.source;
}

check_compiled_image :: () {
    require(Ship_2.width == 5 && Ship_2.height == 3 && Ship_2.format == .UNCOMPRESSED_R8G8B8 && Ship_2.mip_levels == 3,
        "the compiled image is %", Ship_2);
    require(cast(string) Ship_2.pixels == cast(string) LEVEL_BYTES, "the compiled image has the pixels %", Ship_2.pixels);
    copy, error := Library.copy_image(Ship_2);
    require(!error && copy.pixels.data != Ship_2.pixels.data, "the compiled image could not be copied: %", error);
    converted, convert_error := Library.convert_image(*copy, .UNCOMPRESSED_R8G8B8A8);
    require(converted, "a copy of the compiled image could not be edited: %", convert_error);
    color := Library.read_pixel(copy, 1, 0);
    require(color == Library.Color.{0x10, 0x7f, 0x80, 255}, "pixel 1 of the compiled image is %", color);
    Library.release_image(*copy);
    print("Compiled image\n");
}

check_names :: () {
    saved: Saved;
    Library.set_write_text_callback(save, *saved);
    defer Library.set_write_text_callback(null);
    image: Library.Image = .{width = 1, height = 1, format = .UNCOMPRESSED_GRAYSCALE, pixels = .[7]};

    for name: string.["a", "_a", "PLAYER_2", "If", "u80"] {
        saved.source = "";
        ok, error := Library.export_image_code("some/path.jai", image, name);
        require(ok && !error && saved.path == "some/path.jai", "the name % failed: %", name, error);
        require(begins_with(saved.source, tprint("% ::", name)), "the name % gave the source %", name, saved.source);
    }
    for name: string.["", "2nd", "a-b", "a b", "a.b", "caf\xC3\xA9", "if", "xx", "u8", "string", "context", "main", "_"] {
        saved.source = "";
        ok, error := Library.export_image_code("path.jai", image, name);
        require(!ok && contains(error, "not a valid name") && !saved.source, "the name \"%\" was accepted", name);
    }

    ok, error := Library.export_image_code("path.jai", .{}, "empty");
    require(!ok && error && !saved.source, "an empty image was exported");
    saved.accepts = false;
    ok, error = Library.export_image_code("path.jai", image, "declined");
    require(!ok && error, "a declined write reported success");
    print("Names and failures\n");
}

main :: () {
    check_compiled_image();
    check_names();
    print("PASS image code\n");
}

#insert #run exported_source();
