# Compression, Base64, checksums and buffers

These calls work on bytes in memory. They need no window. Cast a string
with `cast([] u8) text` to pass its bytes.

| raylib | Jai |
| --- | --- |
| `CompressData` | `compressed := compress_data(data);` |
| `DecompressData` | `data, error := decompress_data(compressed);` |
| `EncodeDataBase64` | `text := encode_base64(data);` |
| `DecodeDataBase64` | `data, error := decode_base64(text);` |
| `ComputeCRC32` | `crc32(data)` returns `u32` |
| `ComputeMD5` | `md5(data)` returns `[16] u8` |
| `ComputeSHA1` | `sha1(data)` returns `[20] u8` |
| `ComputeSHA256` | `sha256(data)` returns `[32] u8` |
| `MemAlloc(size)` | `buffer := NewArray(size, u8);` |
| `MemRealloc(buffer, size)` | `buffer = .{size, realloc(buffer.data, size, buffer.count)};` |
| `MemFree(buffer)` | `array_free(buffer);` |

The first four calls allocate their result with `context.allocator`. Release
byte arrays with `array_free(data)` and Base64 text with `free(text)`, using
the same allocator. A failed call returns an error and nothing to free.

## Compression

`compress_data` returns raw DEFLATE (RFC 1951) with no zlib or gzip header,
as raylib does. Empty input gives a short valid stream. The bytes can
differ from raylib's. Either library expands the other's output. In Python,
use `zlib.decompress(stream, -15)`.

`decompress_data(data, max_size)` expands one complete stream. It returns an
error for truncated or damaged data and for bytes after the stream. raylib
has no error result.

The result can hold at most `max_size` bytes. The default is 64 MiB, the same
as raylib. A larger stream returns an error, never a shortened result. Pass
a small limit for data from a network or another user. DEFLATE has no
checksum, so some damage goes unnoticed. Store a `crc32` or `sha256` of the
original if that matters.

## Base64

`encode_base64` uses the standard alphabet with padding from RFC 4648. The
string's count excludes a terminator. raylib adds one and counts it.

`decode_base64` needs complete padding. It rejects line breaks, spaces, the
URL alphabet and padding before the end. raylib decodes unknown characters
as zero bits.

## Checksums

The three digests hold their bytes in the standard order, the order in which
hex text shows them. raylib returns 32-bit words that point to storage
replaced by the next call. mrknlib returns values.

raylib's MD5 words have the same bytes in memory on Windows x64. Its SHA
words are big-endian numbers. Rebuild them this way if you need them.

```jai
digest := sha256(data);
words: [8] u32;
for byte, index: digest words[index / 4] = (words[index / 4] << 8) | byte;
```

CRC-32 finds accidental damage only. MD5 and SHA-1 are broken for security.
Use them only where a format requires them. No plain digest is suitable
for storing passwords.

## Buffers

`Basic` covers raylib's three memory calls. `NewArray` sets the bytes to
zero, like `MemAlloc`. Plain `alloc` does not. `realloc` needs the old size.
It keeps the bytes that fit and leaves any new ones unset. Use one allocator
for all three steps.

[Codec scenario](../../verification/scenarios/codecs.md)
