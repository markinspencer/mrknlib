# Compression, Base64 and checksums

These calls work on bytes in memory. They need no window. Use
`cast([] u8) text` to pass a text.

```jai
#import "Basic";
#import "mrknlib";

main :: () {
    level := "grass grass grass water water grass grass grass";
    compressed := compress_data(cast([] u8) level);
    defer array_free(compressed);
    print("% bytes instead of %\n", compressed.count, level.count);

    data, error := decompress_data(compressed);
    if error { print("%\n", error); return; }
    defer array_free(data);
    print("%\n", cast(string) data);
    print("Checksum %\n", compute_crc32(data));
}
```

| Call | What it returns |
| --- | --- |
| `compress_data(data)` | The compressed bytes. |
| `data, error := decompress_data(compressed, max_size)` | The original bytes. |
| `encode_data_base64(data)` | The bytes as Base64 text. |
| `data, error := decode_data_base64(text)` | The bytes of a Base64 text. |
| `compute_crc32(data)` | A checksum as `u32`. |
| `compute_md5(data)`, `compute_sha1(data)`, `compute_sha256(data)` | A checksum of 16, 20 or 32 bytes. |

Free the results of the first four calls: bytes with `array_free`, the text with
`free`. A call that failed gives you nothing to free. The checksums are plain
values.

- `decompress_data` stops with an error when the result would be larger than
  `max_size`. You can leave it out. It is 64 MiB then, as in raylib. Choose a small
  limit for data that comes from another player.
- Damaged data gives an error in most cases, but not in all. Save a checksum of
  the original with it if that matters.
- `decode_data_base64` accepts no spaces and no line breaks.
- CRC-32, MD5 and SHA-1 only find accidents. They do not protect against somebody
  who changes data on purpose. None of the checksums is made for passwords.

## Differences from raylib

- raylib gives you the MD5, SHA-1 and SHA-256 checksums as whole numbers. Here
  they are bytes in the order in which other programs show them.
- raylib decompresses data that mrknlib compressed, and the other way round. The
  compressed bytes themselves can differ.
- A Base64 text has no zero byte at its end. raylib counts one.
- raylib returns no errors. It turns wrong Base64 characters into zeros.
- `MemAlloc`, `MemRealloc` and `MemFree` have no copy here. Use Jai's `NewArray`,
  `realloc` and `array_free`.

See the [checks](../../verification/scenarios/codecs.md) for the expected results.
