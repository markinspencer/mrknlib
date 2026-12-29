#insert #run exported_font();

exported_font :: () -> string {
    image := picture_of_letters();
    font := Library.load_font_from_image(image, Library.MAGENTA, #char "A");
    source: string;
    keep :: (path: string, text: string, user_data: *void) -> bool {
        source := cast(*string) user_data;
        source.* = copy_string(text);
        return true;
    }
    Library.set_save_file_text_callback(keep, *source);
    Library.export_font_as_code(font, "art/letters 2.jai");
    return source;
}
