#import "Basic";
Raylib :: #import "Extensions/Raylib";
mrknlib :: #import "mrknlib";

MEBIBYTE :: 1024 * 1024;
PYTHON_LINES :: "45d5bb6d1c301405d17cab7009bcfcb320070604f51f0a0267e8e865075aed1deed7bfefbf7ff2f9fa3df59e764fbf67dc33ef59f7ec7bce3d295c9c00052950c10a58d00217bc8a57fdbbf02a5ec5ab7815afe255bc8ad7f01a5ef383e235bc86d7f01a5ec36b781dafe375bcee7f0eafe375bc8ed7f13adec01b78036fe00dbf0abc8137f006dec09b78136fe24dbc8937fd6ef126dec49b780b6fe12dbc85b7f016de722c780b6fe16dbc8db7f136dec6db781b6fbb3ebc8d77f00edec13b7807efe01dbc83779cf3dbb3832e2eba38e9e2a68ba32eaeba38ebe2ae8bc32ecaff53517eb1bc5a5e2eaf9717cc2be6256333319ad457a1b2ddc4706239319dd84e8c27d613f389fda4bdc0954d283614238a15c58c624731a458524c29fdbd1dcad614738a3dc5a0625131a9d8548c2a5695f19e2565c38a65c5b4625b31ae5857cc2bf61503cb7c2f9eb28dc5c8626531b3d8590c2d9616538bad65bdc754d9dc626f31b8585c4c2e3617a38bd5c5ecb2df3bad6c7931bdd85e8c2fd617f38bfdc500638139ef27e0fd0694cf0f";

Text_Pair :: struct {
    plain: string;
    encoded: string;
}

Digests :: struct {
    input: string;
    crc32: u32;
    md5: string;
    sha1: string;
    sha256: string;
}

BASE64_VECTORS :: Text_Pair.[
    .{"", ""},
    .{"f", "Zg=="},
    .{"fo", "Zm8="},
    .{"foo", "Zm9v"},
    .{"foob", "Zm9vYg=="},
    .{"fooba", "Zm9vYmE="},
    .{"foobar", "Zm9vYmFy"},
    .{"\x00\xff\x00", "AP8A"},
    .{"\xfb\xff", "+/8="},
];

INVALID_BASE64 :: string.[
    "AP8", "AP8AA", "=AAA", "AA=A", "A===", "====", "Zg==Zg==",
    "AP8\n", "AP8 ", "AP-_", "AP8\x00", "AP\xc3\xa9",
];

DIGEST_VECTORS :: Digests.[
    .{"", 0, "d41d8cd98f00b204e9800998ecf8427e", "da39a3ee5e6b4b0d3255bfef95601890afd80709",
        "e3b0c44298fc1c149afbf4c8996fb92427ae41e4649b934ca495991b7852b855"},
    .{"abc", 0x352441c2, "900150983cd24fb0d6963f7d28e17f72", "a9993e364706816aba3e25717850c26c9cd0d89d",
        "ba7816bf8f01cfea414140de5dae2223b00361a396177a9cb410ff61f20015ad"},
    .{"abcdbcdecdefdefgefghfghighijhijkijkljklmklmnlmnomnopnopq", 0x171a3f5f, "8215ef0796a20bcaaae116d3876c664a",
        "84983e441c3bd26ebaae4aa1f95129e5e54670f1",
        "248d6a61d20638b8e5c026930c3e6039a33ce45964ff2167f6ecedd419db06c1"},
    .{"12345678901234567890123456789012345678901234567890123456789012345678901234567890", 0x7ca94a72,
        "57edf4a22be3c955ac49da2e2107b67a", "50abf5706a150990a08b2c5ea40fa0e585554732",
        "f371bc4a311f2b009eef952dd83ca80e2b60026c8e935592d0f9c308453c813e"},
];

largest_request: s64;
live_allocations: s64;

require :: (condition: bool, format: string, args: ..Any) {
    if condition return;
    print("FAIL %\n", tprint(format, ..args));
    exit(1);
}

bytes_from_hex :: (text: string) -> [] u8 {
    bytes := NewArray(text.count / 2, u8);
    for * bytes {
        it.* = string_to_int(string.{2, text.data + it_index * 2}, base = 16, T = u8);
    }
    return bytes;
}

hex :: (bytes: [] u8) -> string {
    builder: String_Builder;
    for bytes print_to_builder(*builder, "%", formatInt(it, base = 16, minimum_digits = 2));
    return builder_to_string(*builder);
}

numbered_lines :: () -> [] u8 {
    builder: String_Builder;
    for 1..200 print_to_builder(*builder, "line %\n", it);
    return cast([] u8) builder_to_string(*builder);
}

noise :: (count: s64) -> [] u8 {
    bytes := NewArray(count, u8);
    state: u32 = 1;
    for * bytes {
        state = state * 1103515245 + 12345;
        it.* = cast,trunc(u8) (state >> 16);
    }
    return bytes;
}

same :: (a: [] u8, b: [] u8) -> bool {
    return cast(string) a == cast(string) b;
}

raylib_compress :: (data: [] u8) -> [] u8 {
    count: s32;
    compressed := Raylib.CompressData(data.data, cast(s32) data.count, *count);
    require(compressed != null && count > 0, "raylib did not compress % bytes", data.count);
    return .{count, compressed};
}

check_expands :: (source: string, compressed: [] u8, expected: [] u8) {
    data, error := mrknlib.decompress_data(compressed);
    require(!error, "% stream failed: %", source, error);
    require(same(data, expected), "% stream gave % bytes that differ from the % expected", source, data.count, expected.count);
    array_free(data);
    print("Expanded % stream, % to % bytes\n", source, compressed.count, expected.count);
}

check_compress :: (name: string, data: [] u8) {
    compressed := mrknlib.compress_data(data);
    defer array_free(compressed);
    check_expands(tprint("own %", name), compressed, data);

    count: s32;
    expanded := Raylib.DecompressData(compressed.data, cast(s32) compressed.count, *count);
    defer Raylib.MemFree(expanded);
    require(same(.{count, expanded}, data), "raylib expanded own % stream to % different bytes", name, count);

    if data {
        reference := raylib_compress(data);
        defer Raylib.MemFree(reference.data);
        check_expands(tprint("raylib %", name), reference, data);
    }
}

check_damaged :: (name: string, compressed: [] u8, max_size: s64 = MEBIBYTE) {
    before := live_allocations;
    data, error := mrknlib.decompress_data(compressed, max_size);
    require(error.count > 0 && data.count == 0 && data.data == null, "% was accepted", name);
    require(live_allocations == before, "% leaves % allocations", name, live_allocations - before);
    print("Rejected %: %\n", name, error);
}

record_requests :: (mode: Allocator_Mode, size: s64, old_size: s64, old_memory: *void, data: *void) -> *void {
    if mode == .ALLOCATE || mode == .RESIZE largest_request = max(largest_request, size);
    original := cast(*Allocator) data;
    result := original.proc(mode, size, old_size, old_memory, original.data);
    makes_memory := mode == .ALLOCATE || (mode == .RESIZE && !old_memory);
    if makes_memory && result live_allocations += 1;
    if mode == .FREE && old_memory live_allocations -= 1;
    return result;
}

check_limits :: (lines: [] u8) {
    exact, error := mrknlib.decompress_data(bytes_from_hex(PYTHON_LINES), max_size = 1692);
    require(!error && same(exact, lines), "a limit equal to the size failed: %", error);
    check_damaged("a limit one byte too small", bytes_from_hex(PYTHON_LINES), 1691);
    check_damaged("a negative limit", bytes_from_hex("0300"), -1);

    zeros := NewArray(64 * MEBIBYTE + 1, u8);
    defer array_free(zeros);
    expanding := raylib_compress(zeros);
    defer Raylib.MemFree(expanding.data);
    largest_request = 0;
    check_damaged("64 MiB of zeros past a 1 MiB limit", expanding, MEBIBYTE);
    require(largest_request > 0 && largest_request <= 2 * MEBIBYTE, "a 1 MiB limit allocated % bytes", largest_request);

    _, default_error := mrknlib.decompress_data(expanding);
    require(default_error.count > 0, "the default limit accepted more than 64 MiB");
    raised, raised_error := mrknlib.decompress_data(expanding, max_size = zeros.count);
    require(!raised_error && same(raised, zeros), "a raised limit failed: %", raised_error);
    array_free(raised);
}

check_changed_bits :: (compressed: [] u8) {
    refused := 0;
    for index: 0..compressed.count - 1 for bit: 0..7 {
        compressed[index] ^= cast(u8) (1 << bit);
        before := live_allocations;
        data, error := mrknlib.decompress_data(compressed, MEBIBYTE);
        if error refused += 1;
        require(!error || !data.data, "bit % of byte % changed gives data and the error \"%\"", bit, index, error);
        array_free(data);
        require(live_allocations == before, "bit % of byte % changed leaves % allocations", bit, index, live_allocations - before);
        compressed[index] ^= cast(u8) (1 << bit);
    }
    print("Changed bits, % of % refused\n", refused, compressed.count * 8);
}

check_compression :: () {
    lines := numbered_lines();
    zeros := u8.[0x00, 0x01, 0x00, 0xff, 0x00, 0x00];
    check_expands("Python empty", bytes_from_hex("0300"), .[]);
    check_expands("Python fixed", bytes_from_hex("636064f8cfc00000"), zeros);
    check_expands("Python stored", bytes_from_hex("010600f9ff000100ff0000"), zeros);
    check_expands("Python flushed", bytes_from_hex("62606400000000fffffbcfc00000"), zeros);
    check_expands("Python dynamic", bytes_from_hex(PYTHON_LINES), lines);

    check_compress("empty", .[]);
    check_compress("zeros", zeros);
    check_compress("lines", lines);
    check_compress("noise", noise(200_000));
    flat := mrknlib.compress_data(NewArray(100_000, u8));
    require(flat.count < 1000, "100000 zero bytes compressed to %", flat.count);

    for * [] u8.[.[], zeros, lines] print("DEFLATE %\n", hex(mrknlib.compress_data(it.*)));

    whole := bytes_from_hex(PYTHON_LINES);
    for 0..whole.count - 1 {
        before := live_allocations;
        data, error := mrknlib.decompress_data(.{it, whole.data});
        require(error.count > 0 && data.count == 0, "the first % of % bytes were accepted", it, whole.count);
        require(live_allocations == before, "the first % of % bytes leave % allocations", it, whole.count, live_allocations - before);
    }
    check_changed_bits(whole);
    check_damaged("no bytes", .[]);
    check_damaged("a reserved block type", bytes_from_hex("07"));
    check_damaged("a stored length mismatch", bytes_from_hex("0105000000"));
    check_damaged("a distance before the start", bytes_from_hex("030200"));
    check_damaged("a byte after the stream", bytes_from_hex("030000"));
    check_limits(lines);
}

check_base64 :: () {
    for BASE64_VECTORS {
        encoded := mrknlib.encode_data_base64(cast([] u8) it.plain);
        require(encoded == it.encoded, "Base64 of % is \"%\", expected \"%\"", hex(cast([] u8) it.plain), encoded, it.encoded);
        decoded, error := mrknlib.decode_data_base64(it.encoded);
        require(!error && cast(string) decoded == it.plain, "\"%\" decoded to %: %", it.encoded, hex(decoded), error);
        free(encoded);
        array_free(decoded);
    }

    data := noise(1000);
    for 1..data.count {
        input := ([] u8).{it, data.data};
        size: s32;
        reference := Raylib.EncodeDataBase64(input.data, cast(s32) input.count, *size);
        encoded := mrknlib.encode_data_base64(input);
        require(encoded == string.{size - 1, reference}, "Base64 of % bytes differs from raylib", it);
        decoded, error := mrknlib.decode_data_base64(.{size - 1, reference});
        require(!error && same(decoded, input), "% raylib Base64 bytes did not decode: %", it, error);
        Raylib.MemFree(reference);
        free(encoded);
        array_free(decoded);
    }
    print("Base64 agrees with raylib for 1 to 1000 bytes\n");

    for INVALID_BASE64 {
        before := live_allocations;
        decoded, error := mrknlib.decode_data_base64(it);
        after := live_allocations;
        require(error.count > 0 && decoded.count == 0 && decoded.data == null, "Base64 text % was accepted", hex(cast([] u8) it));
        require(after == before, "Base64 text % leaves % allocations", hex(cast([] u8) it), after - before);
        print("Rejected Base64 % of %: %\n", it_index + 1, INVALID_BASE64.count, error);
    }
}

big_endian_words :: (digest: [] u8, $N: s64) -> [N] u32 {
    words: [N] u32;
    for byte, index: digest words[index / 4] = (words[index / 4] << 8) | byte;
    return words;
}

check_checksums :: () {
    require(mrknlib.compute_crc32(cast([] u8) "123456789") == 0xcbf43926, "CRC-32 check value differs");
    for DIGEST_VECTORS {
        input := cast([] u8) it.input;
        crc, md5, sha1, sha256 := mrknlib.compute_crc32(input), mrknlib.compute_md5(input), mrknlib.compute_sha1(input), mrknlib.compute_sha256(input);
        require(crc == it.crc32, "CRC-32 of % bytes is %", input.count, formatInt(crc, base = 16));
        require(hex(md5) == it.md5, "MD5 of % bytes is %", input.count, hex(md5));
        require(hex(sha1) == it.sha1, "SHA-1 of % bytes is %", input.count, hex(sha1));
        require(hex(sha256) == it.sha256, "SHA-256 of % bytes is %", input.count, hex(sha256));
    }
    print("Checksums match % published inputs\n", DIGEST_VECTORS.count);

    data := noise(200);
    for 1..data.count {
        input := ([] u8).{it, data.data};
        count := cast(s32) it;
        require(mrknlib.compute_crc32(input) == Raylib.ComputeCRC32(input.data, count), "CRC-32 of % bytes differs from raylib", it);

        md5 := mrknlib.compute_md5(input);
        sha1 := big_endian_words(mrknlib.compute_sha1(input), 5);
        sha256 := big_endian_words(mrknlib.compute_sha256(input), 8);
        require(memcmp(md5.data, Raylib.ComputeMD5(input.data, count), 16) == 0, "MD5 of % bytes differs from raylib", it);
        require(memcmp(sha1.data, Raylib.ComputeSHA1(input.data, count), 20) == 0, "SHA-1 of % bytes differs from raylib", it);
        require(memcmp(sha256.data, Raylib.ComputeSHA256(input.data, count), 32) == 0, "SHA-256 of % bytes differs from raylib", it);
    }
    print("Checksums agree with raylib for 1 to 200 bytes\n");
}

check_buffers :: () {
    used := NewArray(4096, u8);
    memset(used.data, 0xff, used.count);
    array_free(used);
    buffer := NewArray(4096, u8);
    for buffer require(it == 0, "new buffer byte % is %", it_index, it);

    for * buffer it.* = cast,trunc(u8) (it_index * 7);
    buffer = .{MEBIBYTE, realloc(buffer.data, MEBIBYTE, buffer.count)};
    for 0..4095 require(buffer[it] == cast,trunc(u8) (it * 7), "growing changed byte %", it);
    buffer = .{100, realloc(buffer.data, 100, buffer.count)};
    for buffer require(it == cast,trunc(u8) (it_index * 7), "shrinking changed byte %", it_index);
    array_free(buffer);
    print("Buffers start at zero and keep their bytes through a resize\n");
}

main :: () {
    Raylib.SetTraceLogLevel(7);
    original := context.allocator;
    context.allocator = .{record_requests, *original};
    check_compression();
    check_base64();
    check_checksums();
    check_buffers();
    print("PASS codecs\n");
}
