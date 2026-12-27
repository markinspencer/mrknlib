encode_jpeg :: (image: Image) -> [] u8, error: string {
    if image.width > MOST_JPEG_EDGE || image.height > MOST_JPEG_EDGE {
        return .[], "A JPEG image can have at most 65535 pixels on each edge.";
    }
    channels := ifx image.format == .UNCOMPRESSED_GRAYSCALE then 1 else 3;
    output: Output;
    write_headers(*output, image, channels);

    previous_dc: [3] s32;
    blocks: [3][64] float32 = ---;
    for block_y: 0..(image.height - 1) / 8 for block_x: 0..(image.width - 1) / 8 {
        read_blocks(image, block_x * 8, block_y * 8, *blocks);
        for 0..channels-1 {
            transform(*blocks[it]);
            write_block(*output, *blocks[it], *TABLES[table_of(it)], *previous_dc[it]);
        }
    }
    write_bits(*output, 0x7f, 7);
    append(*output, 0xff, 0xd9);
    if output.is_out_of_memory {
        free(output.bytes.data);
        return .[], OUT_OF_MEMORY;
    }
    return array_view(output.bytes, 0, output.count), "";
}

#scope_file

#import "Basic";
Math :: #import "Math";

MOST_JPEG_EDGE :: 65535;
QUALITY :: 90;
FIRST_OUTPUT_SIZE :: 4096;
END_OF_BLOCK :: 0x00;
SIXTEEN_ZEROS :: 0xf0;

Bit_Code :: struct {
    bits: u32;
    length: s64;
}

Code_Table :: struct {
    lengths: [16] u8;
    symbols: [] u8;
}

Tables :: struct {
    steps: [64] u8;
    dc: [256] Bit_Code;
    ac: [256] Bit_Code;
}

Output :: struct {
    bytes: [] u8;
    count: s64;
    is_out_of_memory: bool;
    pending: u64;
    pending_bits: s64;
}

ZIGZAG :: s64.[
    0, 1, 8, 16, 9, 2, 3, 10, 17, 24, 32, 25, 18, 11, 4, 5,
    12, 19, 26, 33, 40, 48, 41, 34, 27, 20, 13, 6, 7, 14, 21, 28,
    35, 42, 49, 56, 57, 50, 43, 36, 29, 22, 15, 23, 30, 37, 44, 51,
    58, 59, 52, 45, 38, 31, 39, 46, 53, 60, 61, 54, 47, 55, 62, 63,
];

LUMINANCE_STEPS :: s64.[
    16, 11, 10, 16, 24, 40, 51, 61,
    12, 12, 14, 19, 26, 58, 60, 55,
    14, 13, 16, 24, 40, 57, 69, 56,
    14, 17, 22, 29, 51, 87, 80, 62,
    18, 22, 37, 56, 68, 109, 103, 77,
    24, 35, 55, 64, 81, 104, 113, 92,
    49, 64, 78, 87, 103, 121, 120, 101,
    72, 92, 95, 98, 112, 100, 103, 99,
];

CHROMINANCE_STEPS :: s64.[
    17, 18, 24, 47, 99, 99, 99, 99,
    18, 21, 26, 66, 99, 99, 99, 99,
    24, 26, 56, 99, 99, 99, 99, 99,
    47, 66, 99, 99, 99, 99, 99, 99,
    99, 99, 99, 99, 99, 99, 99, 99,
    99, 99, 99, 99, 99, 99, 99, 99,
    99, 99, 99, 99, 99, 99, 99, 99,
    99, 99, 99, 99, 99, 99, 99, 99,
];

DC_SYMBOLS :: u8.[0, 1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 11];
LUMINANCE_DC :: Code_Table.{.[0, 1, 5, 1, 1, 1, 1, 1, 1, 0, 0, 0, 0, 0, 0, 0], DC_SYMBOLS};
CHROMINANCE_DC :: Code_Table.{.[0, 3, 1, 1, 1, 1, 1, 1, 1, 1, 1, 0, 0, 0, 0, 0], DC_SYMBOLS};

LUMINANCE_AC :: Code_Table.{.[0, 2, 1, 3, 3, 2, 4, 3, 5, 5, 4, 4, 0, 0, 1, 125], .[
    0x01, 0x02, 0x03, 0x00, 0x04, 0x11, 0x05, 0x12, 0x21, 0x31, 0x41, 0x06, 0x13, 0x51, 0x61, 0x07,
    0x22, 0x71, 0x14, 0x32, 0x81, 0x91, 0xa1, 0x08, 0x23, 0x42, 0xb1, 0xc1, 0x15, 0x52, 0xd1, 0xf0,
    0x24, 0x33, 0x62, 0x72, 0x82, 0x09, 0x0a, 0x16, 0x17, 0x18, 0x19, 0x1a, 0x25, 0x26, 0x27, 0x28,
    0x29, 0x2a, 0x34, 0x35, 0x36, 0x37, 0x38, 0x39, 0x3a, 0x43, 0x44, 0x45, 0x46, 0x47, 0x48, 0x49,
    0x4a, 0x53, 0x54, 0x55, 0x56, 0x57, 0x58, 0x59, 0x5a, 0x63, 0x64, 0x65, 0x66, 0x67, 0x68, 0x69,
    0x6a, 0x73, 0x74, 0x75, 0x76, 0x77, 0x78, 0x79, 0x7a, 0x83, 0x84, 0x85, 0x86, 0x87, 0x88, 0x89,
    0x8a, 0x92, 0x93, 0x94, 0x95, 0x96, 0x97, 0x98, 0x99, 0x9a, 0xa2, 0xa3, 0xa4, 0xa5, 0xa6, 0xa7,
    0xa8, 0xa9, 0xaa, 0xb2, 0xb3, 0xb4, 0xb5, 0xb6, 0xb7, 0xb8, 0xb9, 0xba, 0xc2, 0xc3, 0xc4, 0xc5,
    0xc6, 0xc7, 0xc8, 0xc9, 0xca, 0xd2, 0xd3, 0xd4, 0xd5, 0xd6, 0xd7, 0xd8, 0xd9, 0xda, 0xe1, 0xe2,
    0xe3, 0xe4, 0xe5, 0xe6, 0xe7, 0xe8, 0xe9, 0xea, 0xf1, 0xf2, 0xf3, 0xf4, 0xf5, 0xf6, 0xf7, 0xf8,
    0xf9, 0xfa,
]};

CHROMINANCE_AC :: Code_Table.{.[0, 2, 1, 2, 4, 4, 3, 4, 7, 5, 4, 4, 0, 1, 2, 119], .[
    0x00, 0x01, 0x02, 0x03, 0x11, 0x04, 0x05, 0x21, 0x31, 0x06, 0x12, 0x41, 0x51, 0x07, 0x61, 0x71,
    0x13, 0x22, 0x32, 0x81, 0x08, 0x14, 0x42, 0x91, 0xa1, 0xb1, 0xc1, 0x09, 0x23, 0x33, 0x52, 0xf0,
    0x15, 0x62, 0x72, 0xd1, 0x0a, 0x16, 0x24, 0x34, 0xe1, 0x25, 0xf1, 0x17, 0x18, 0x19, 0x1a, 0x26,
    0x27, 0x28, 0x29, 0x2a, 0x35, 0x36, 0x37, 0x38, 0x39, 0x3a, 0x43, 0x44, 0x45, 0x46, 0x47, 0x48,
    0x49, 0x4a, 0x53, 0x54, 0x55, 0x56, 0x57, 0x58, 0x59, 0x5a, 0x63, 0x64, 0x65, 0x66, 0x67, 0x68,
    0x69, 0x6a, 0x73, 0x74, 0x75, 0x76, 0x77, 0x78, 0x79, 0x7a, 0x82, 0x83, 0x84, 0x85, 0x86, 0x87,
    0x88, 0x89, 0x8a, 0x92, 0x93, 0x94, 0x95, 0x96, 0x97, 0x98, 0x99, 0x9a, 0xa2, 0xa3, 0xa4, 0xa5,
    0xa6, 0xa7, 0xa8, 0xa9, 0xaa, 0xb2, 0xb3, 0xb4, 0xb5, 0xb6, 0xb7, 0xb8, 0xb9, 0xba, 0xc2, 0xc3,
    0xc4, 0xc5, 0xc6, 0xc7, 0xc8, 0xc9, 0xca, 0xd2, 0xd3, 0xd4, 0xd5, 0xd6, 0xd7, 0xd8, 0xd9, 0xda,
    0xe2, 0xe3, 0xe4, 0xe5, 0xe6, 0xe7, 0xe8, 0xe9, 0xea, 0xf2, 0xf3, 0xf4, 0xf5, 0xf6, 0xf7, 0xf8,
    0xf9, 0xfa,
]};

TABLES := Tables.[
    #run make_tables(LUMINANCE_STEPS, LUMINANCE_DC, LUMINANCE_AC),
    #run make_tables(CHROMINANCE_STEPS, CHROMINANCE_DC, CHROMINANCE_AC),
];

COSINES := #run make_cosines();

make_tables :: (steps: [] s64, dc: Code_Table, ac: Code_Table) -> Tables {
    scale :: 200 - 2 * QUALITY;
    tables: Tables;
    for steps tables.steps[it_index] = cast(u8) ((it * scale + 50) / 100);
    tables.dc = make_codes(dc);
    tables.ac = make_codes(ac);
    return tables;
}

make_codes :: (table: Code_Table) -> [256] Bit_Code {
    codes: [256] Bit_Code;
    bits: u32;
    next := 0;
    for count, shorter_lengths: table.lengths {
        for 1..cast(s64) count {
            codes[table.symbols[next]] = .{bits, shorter_lengths + 1};
            bits += 1;
            next += 1;
        }
        bits <<= 1;
    }
    return codes;
}

make_cosines :: () -> [8][4] float32 {
    cosines: [8][4] float32;
    for frequency: 0..7 for position: 0..3 {
        scale := ifx frequency == 0 then Math.sqrt(0.125) else 0.5;
        cosines[frequency][position] = scale * Math.cos((2 * position + 1) * frequency * Math.PI / 16);
    }
    return cosines;
}

table_of :: (channel: s64) -> s64 {
    return ifx channel == 0 then 0 else 1;
}

append :: (output: *Output, values: ..u8) {
    if output.count + values.count > output.bytes.count grow(output, values.count);
    if output.is_out_of_memory return;
    memcpy(output.bytes.data + output.count, values.data, values.count);
    output.count += values.count;
}

grow :: (output: *Output, extra: s64) {
    if output.is_out_of_memory return;
    larger := allocate_bytes(max(2 * output.bytes.count, output.count + extra, FIRST_OUTPUT_SIZE));
    if !larger {
        output.is_out_of_memory = true;
        return;
    }
    memcpy(larger.data, output.bytes.data, output.count);
    free(output.bytes.data);
    output.bytes = larger;
}

write_headers :: (output: *Output, image: Image, channels: s64) {
    append(output, 0xff, 0xd8);
    start_segment(output, 0xe0, 14);
    append_text(output, "JFIF");
    append(output, 0, 1, 1, 0, 0, 1, 0, 1, 0, 0);

    last_table := table_of(channels - 1);
    for id: 0..last_table {
        start_segment(output, 0xdb, 65);
        append(output, cast(u8) id);
        for ZIGZAG append(output, TABLES[id].steps[it]);
    }

    start_segment(output, 0xc0, 6 + 3 * channels);
    append(output, 8);
    append_big16(output, image.height);
    append_big16(output, image.width);
    append(output, cast(u8) channels);
    for 0..channels-1 append(output, cast(u8) (it + 1), 0x11, cast(u8) table_of(it));

    write_code_table(output, 0x00, LUMINANCE_DC);
    write_code_table(output, 0x10, LUMINANCE_AC);
    if last_table > 0 {
        write_code_table(output, 0x01, CHROMINANCE_DC);
        write_code_table(output, 0x11, CHROMINANCE_AC);
    }

    start_segment(output, 0xda, 4 + 2 * channels);
    append(output, cast(u8) channels);
    for 0..channels-1 append(output, cast(u8) (it + 1), cast(u8) (table_of(it) * 0x11));
    append(output, 0, 63, 0);
}

write_code_table :: (output: *Output, id: u8, table: Code_Table) {
    start_segment(output, 0xc4, 1 + table.lengths.count + table.symbols.count);
    append(output, id);
    append(output, ..table.lengths);
    append(output, ..table.symbols);
}

start_segment :: (output: *Output, marker: u8, size: s64) {
    append(output, 0xff, marker);
    append_big16(output, size + 2);
}

append_big16 :: (output: *Output, value: s64) {
    append(output, cast,trunc(u8) (value >> 8), cast,trunc(u8) value);
}

append_text :: (output: *Output, text: string) {
    append(output, ..cast([] u8) text);
}

read_blocks :: (image: Image, left: s32, top: s32, blocks: *[3][64] float32) {
    is_gray := image.format == .UNCOMPRESSED_GRAYSCALE;
    for row: 0..7 for column: 0..7 {
        x := min(left + column, image.width - 1);
        y := min(top + row, image.height - 1);
        pixel := cast(s64) y * image.width + x;
        at := row * 8 + column;
        if is_gray {
            blocks.*[0][at] = cast(float32) image.pixels[pixel] - 128;
            continue;
        }
        red   := cast(float32) image.pixels[pixel * 3];
        green := cast(float32) image.pixels[pixel * 3 + 1];
        blue  := cast(float32) image.pixels[pixel * 3 + 2];
        blocks.*[0][at] = 0.299 * red + 0.587 * green + 0.114 * blue - 128;
        blocks.*[1][at] = -0.168736 * red - 0.331264 * green + 0.5 * blue;
        blocks.*[2][at] = 0.5 * red - 0.418688 * green - 0.081312 * blue;
    }
}

transform :: (block: *[64] float32) {
    for 0..7 transform_line(block.data + it * 8, 1);
    for 0..7 transform_line(block.data + it, 8);
}

transform_line :: (line: *float32, step: s64) {
    sums, differences: [4] float32 = ---;
    for 0..3 {
        near, far := line[it * step], line[(7 - it) * step];
        sums[it] = near + far;
        differences[it] = near - far;
    }
    for frequency: 0..7 {
        halves := ifx frequency & 1 then differences.data else sums.data;
        cosines := COSINES[frequency].data;
        line[frequency * step] = halves[0] * cosines[0] + halves[1] * cosines[1] + halves[2] * cosines[2] + halves[3] * cosines[3];
    }
}

write_block :: (output: *Output, block: *[64] float32, tables: *Tables, previous_dc: *s32) {
    dc := quantize(block.*[0], tables.steps[0]);
    write_value(output, *tables.dc, 0, dc - previous_dc.*);
    previous_dc.* = dc;

    zeros := 0;
    for 1..63 {
        at := ZIGZAG[it];
        value := quantize(block.*[at], tables.steps[at]);
        if !value {
            zeros += 1;
            continue;
        }
        while zeros > 15 {
            write_code(output, tables.ac[SIXTEEN_ZEROS]);
            zeros -= 16;
        }
        write_value(output, *tables.ac, zeros, value);
        zeros = 0;
    }
    if zeros write_code(output, tables.ac[END_OF_BLOCK]);
}

quantize :: (value: float32, step: u8) -> s32 {
    return cast(s32) Math.floor(value / step + 0.5);
}

write_value :: (output: *Output, codes: *[256] Bit_Code, zeros: s64, value: s32) {
    size := 0;
    rest := Math.abs(value);
    while rest {
        size += 1;
        rest >>= 1;
    }
    write_code(output, codes.*[zeros * 16 + size]);
    ones_complement := ifx value < 0 then value + (1 << size) - 1 else value;
    write_bits(output, cast(u32) ones_complement, size);
}

write_code :: (output: *Output, code: Bit_Code) {
    write_bits(output, code.bits, code.length);
}

write_bits :: (output: *Output, bits: u32, count: s64) {
    output.pending = (output.pending << count) | bits;
    output.pending_bits += count;
    while output.pending_bits >= 8 {
        output.pending_bits -= 8;
        byte := cast,trunc(u8) (output.pending >> output.pending_bits);
        append(output, byte);
        if byte == 0xff append(output, 0);
    }
}
