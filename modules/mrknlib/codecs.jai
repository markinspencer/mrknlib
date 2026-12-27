compress_data :: (data: [] u8) -> [] u8 {
    return Deflate.deflate(data, .RAW, .{level = 8});
}

decompress_data :: (data: [] u8, max_size: s64 = 64 * 1024 * 1024) -> [] u8, error: string {
    if max_size < 0 return .[], "The decompressed size limit must be zero or more.";
    result, failure := Deflate.inflate(data, .RAW, .{max_output = max_size});
    if failure.kind != .NONE return .[], tprint("Could not decompress the data: %.", failure.message);
    return result, "";
}

encode_data_base64 :: (data: [] u8) -> string {
    return Base64.base64_encode(cast(string) data);
}

decode_data_base64 :: (text: string) -> [] u8, error: string {
    if text.count % 4 return .[], "Base64 text needs a length that is a multiple of 4, including padding.";
    symbols := text;
    for 1..2 {
        if symbols && symbols[symbols.count - 1] == #char "=" symbols.count -= 1;
    }
    for symbols {
        misplaced := it == #char "=" || it == #char "\n";
        if misplaced return .[], tprint("Unexpected character at byte % of the Base64 text.", it_index);
    }
    decoded, ok := Base64.base64_decode(symbols);
    if !ok return .[], "The text contains a character outside the Base64 alphabet.";
    return cast([] u8) decoded, "";
}

compute_crc32 :: (data: [] u8) -> u32 {
    return Digest.crc32(data);
}

compute_md5 :: (data: [] u8) -> [16] u8 {
    return Digest.digest(.MD5, data).bytes;
}

compute_sha1 :: (data: [] u8) -> [20] u8 {
    return Digest.digest(.SHA1, data).bytes;
}

compute_sha256 :: (data: [] u8) -> [32] u8 {
    return Digest.digest(.SHA256, data).bytes;
}

#scope_file

#import "Basic";
Base64 :: #import "Base64";
Deflate :: #import "Extensions/Deflate";
Digest :: #import "Extensions/Digest";
