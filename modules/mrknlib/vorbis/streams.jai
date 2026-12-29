#scope_module

Stream :: struct {
    data: [] u8;
    serial: u32;
    false_pages: s64;
}

choose_stream :: (data: [] u8) -> Stream, error: string {
    page, valid := read_page(data, 0);
    if !valid return .{}, "The data does not start with an OGG page.";
    other := "";
    while valid && page.kind & .FIRST {
        codec := codec_of(page);
        if codec == "Vorbis" return .{data = data, serial = page.serial}, "";
        if codec other = codec;
        page, valid = read_page(data, page.end);
    }
    if other return .{}, tprint("The OGG data holds % and not Vorbis.", other);
    return .{}, "The OGG data holds no Vorbis sound.";
}

#scope_file

codec_of :: (page: Page) -> string {
    Codec :: struct {
        mark: string;
        name: string;
    }
    CODECS :: Codec.[
        .{"\x01vorbis", "Vorbis"}, .{"OpusHead", "Opus"}, .{"Speex   ", "Speex"},
        .{"\x7fFLAC", "FLAC"}, .{"\x80theora", "Theora"}
    ];
    size := cast(s64) ifx page.sizes then page.sizes[0] else 0;
    for CODECS if size >= it.mark.count && string.{it.mark.count, page.body} == it.mark return it.name;
    return "";
}

#import "Basic";
