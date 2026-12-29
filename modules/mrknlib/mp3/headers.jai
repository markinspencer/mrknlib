#scope_module

Header :: u32;
HEADER_SIZE :: 4;

Channel_Mode :: enum {
    STEREO;
    JOINT;
    DUAL;
    MONO;
}

header_at :: inline (bytes: *u8) -> Header {
    return byte_swap((cast(*Header) bytes).*);
}

is_valid :: (header: Header) -> bool {
    SYNC :: 0xfff0_0000;
    MPEG_2_5_LAYER_3 :: 0xffe2_0000;
    starts_well := (header & 0xfff0_0000) == SYNC || (header & 0xfffe_0000) == MPEG_2_5_LAYER_3;
    return starts_well && (header & 0x0006_0000) && (header & 0xf000) != 0xf000 && (header & 0x0c00) != 0x0c00;
}

continues :: (first: Header, next: Header) -> bool {
    SAME_IN_ALL_FRAMES :: 0x00fe_0c00;
    return is_valid(next) && !((first ^ next) & SAME_IN_ALL_FRAMES) && has_free_size(first) == has_free_size(next);
}

is_mpeg_1 :: inline (header: Header) -> bool {
    return (header & 0x0008_0000) != 0;
}

is_mpeg_2_5 :: inline (header: Header) -> bool {
    return !(header & 0x0010_0000);
}

layer_of :: inline (header: Header) -> s64 {
    return 4 - ((header >> 17) & 3);
}

has_checksum :: inline (header: Header) -> bool {
    return !(header & 0x0001_0000);
}

head_size_of :: (header: Header) -> s64 {
    CHECKSUM_SIZE :: 2;
    return HEADER_SIZE + ifx has_checksum(header) then CHECKSUM_SIZE else 0;
}

has_free_size :: inline (header: Header) -> bool {
    return !(header & 0xf000);
}

rate_index_of :: inline (header: Header) -> s64 {
    return (header >> 10) & 3;
}

mode_of :: inline (header: Header) -> Channel_Mode {
    return cast(Channel_Mode) ((header >> 6) & 3);
}

mode_extension_of :: inline (header: Header) -> s64 {
    return (header >> 4) & 3;
}

has_middle_and_side :: inline (header: Header) -> bool {
    return mode_of(header) == .JOINT && (header & 0x20);
}

has_intensity :: inline (header: Header) -> bool {
    return mode_of(header) == .JOINT && (header & 0x10);
}

channels_of :: inline (header: Header) -> s64 {
    return ifx mode_of(header) == .MONO then 1 else 2;
}

frames_of :: (header: Header) -> s64 {
    layer := layer_of(header);
    if layer == 1 return 384;
    return ifx layer == 3 && !is_mpeg_1(header) then 576 else 1152;
}

sample_rate_of :: (header: Header) -> s64 {
    RATES :: s64.[44100, 48000, 32000];
    rate := RATES[rate_index_of(header)];
    if is_mpeg_1(header) return rate;
    return ifx is_mpeg_2_5(header) then rate / 4 else rate / 2;
}

kilobits_of :: (header: Header) -> s64 {
    MPEG_2 :: [15] s64.[
        .[0, 32, 48, 56, 64, 80, 96, 112, 128, 144, 160, 176, 192, 224, 256],
        .[0, 8, 16, 24, 32, 40, 48, 56, 64, 80, 96, 112, 128, 144, 160],
        .[0, 8, 16, 24, 32, 40, 48, 56, 64, 80, 96, 112, 128, 144, 160],
    ];
    MPEG_1 :: [15] s64.[
        .[0, 32, 64, 96, 128, 160, 192, 224, 256, 288, 320, 352, 384, 416, 448],
        .[0, 32, 48, 56, 64, 80, 96, 112, 128, 160, 192, 224, 256, 320, 384],
        .[0, 32, 40, 48, 56, 64, 80, 96, 112, 128, 160, 192, 224, 256, 320],
    ];
    layer, code := layer_of(header) - 1, (header >> 12) & 15;
    return ifx is_mpeg_1(header) then MPEG_1[layer][code] else MPEG_2[layer][code];
}

padding_of :: (header: Header) -> s64 {
    if !(header & 0x0200) return 0;
    return ifx layer_of(header) == 1 then 4 else 1;
}

size_of_frame :: (header: Header, free_size: s64) -> s64 {
    if has_free_size(header) return free_size + padding_of(header);
    size := frames_of(header) * kilobits_of(header) * 125 / sample_rate_of(header);
    if layer_of(header) == 1 size &= ~3;
    return size + padding_of(header);
}

#scope_file

#import "Bit_Operations";
