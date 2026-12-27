# Verify compression, Base64 and checksums on Windows

Follow the [Jacket and MSVC setup](../../README.md#build-the-standalone-consumer).
Run the [fixture](../fixtures/codecs.jai) from the project root in
PowerShell. It imports `mrknlib` and the raylib 6.2 library bundled with
Jacket without opening a window. The [reader](../fixtures/codecs.py) needs
Python on the path.

```powershell
jaic verification/fixtures/codecs.jai -import_dir modules -exe build/codecs.exe
if ($LASTEXITCODE) { throw 'Codec fixture build failed' }
$output = .\build\codecs.exe
$result = $LASTEXITCODE
$output
if ($result) { throw 'Codec check failed' }
$output | python verification/fixtures/codecs.py
if ($LASTEXITCODE) { throw 'Python could not expand the streams' }
```

Expect `PASS codecs` from the program and `PASS DEFLATE streams` from
Python. Both exit with code `0` on success. A mismatch prints `FAIL` and
exits with code `1`.

## Check DEFLATE in both directions

Python's zlib made these raw streams. The numbered sample is the text
`line 1` to `line 200` with a newline after each, 1692 bytes in all.

| Stream | Input | Block type |
| --- | --- | --- |
| `0300` | Empty | Fixed |
| `636064f8cfc00000` | `00 01 00 FF 00 00` | Fixed |
| `010600f9ff000100ff0000` | `00 01 00 FF 00 00` | Stored |
| `62606400000000fffffbcfc00000` | `00 01 00 FF 00 00` | Fixed with a flush after 3 bytes |
| `PYTHON_LINES` in the fixture, 399 bytes | Numbered lines | Dynamic |

To make the streams again, run this in Python with each input as `sample`.
Use level 0 for the stored row. For the flushed row, compress 3 bytes, call
`flush(zlib.Z_FULL_FLUSH)` and compress the rest. Another zlib version can
give different bytes for the same input.

```python
import zlib
encoder = zlib.compressobj(9, zlib.DEFLATED, -15)
print((encoder.compress(sample) + encoder.flush()).hex())
```

raylib also compresses the six bytes, the numbered lines and 200,000 bytes of
noise for `decompress_data`. In the other direction, raylib expands the
output of `compress_data` for those inputs and for empty input. Python expands
the three streams that the fixture prints after `DEFLATE`. It also checks
that each stream ends with its last byte. Compressing 100,000 zero bytes must
give fewer than 1000 bytes.

## Check damaged streams and limits

| Input | Result |
| --- | --- |
| Each shorter prefix of the 399-byte numbered stream | Error |
| Each bit of that stream flipped | Error, or data within the limit of 1 MiB. Observed 918 errors for 3192 bits. |
| No bytes | Error |
| `07`, a reserved block type | Error |
| `0105000000`, a stored length without its complement | Error |
| `030200`, a distance before the start | Error |
| `030000`, a byte after the stream | Error |
| Numbered lines with a limit of 1692 | 1692 bytes |
| Numbered lines with a limit of 1691 | Error |
| Empty stream with a limit of -1 | Error |
| 64 MiB + 1 of zeros with a limit of 1 MiB | Error with no allocation above 2 MiB |
| The same stream with the default limit | Error |
| The same stream with a limit of 64 MiB + 1 | All zeros |

Every error must come with an empty result and leave no memory behind. Python's zlib also refuses `07`,
`0105000000` and `030200`, and reports the byte after `030000` as unused.

## Check Base64

The fixture checks the seven vectors from RFC 4648 section 10 in both
directions, `00 FF 00` as `AP8A`, and `FB FF` as `+/8=`. It also compares with
raylib for each length from 1 to 1000 bytes.

Decoding must reject `AP8`, `AP8AA`, `=AAA`, `AA=A`, `A===`, `====`,
`Zg==Zg==`, `AP-_`, and `AP8` followed by a newline, a space or a zero byte.
It must also reject `AP` followed by the two bytes of `é`. No rejection may
leave memory behind.

## Check checksums

| Input | CRC-32 | MD5 | SHA-1 | SHA-256 |
| --- | --- | --- | --- | --- |
| Empty | `00000000` | `d41d8cd9…` | `da39a3ee…` | `e3b0c442…` |
| `abc` | `352441c2` | `90015098…` | `a9993e36…` | `ba7816bf…` |
| `abcdbcde…nopq`, 56 bytes | `171a3f5f` | `8215ef07…` | `84983e44…` | `248d6a61…` |
| `1234567890` eight times | `7ca94a72` | `57edf4a2…` | `50abf570…` | `f371bc4a…` |

The fixture holds the full values. Python's `hashlib` and `zlib` give the
same ones. CRC-32 of `123456789` must be `cbf43926`. All four also match
raylib for each length from 1 to 200 bytes, which covers one to four blocks
and every padding case. raylib returns whole numbers. That check takes their
bytes lowest first for MD5 and highest first for SHA-1 and SHA-256.

## Check buffers

A 4096-byte `NewArray` must hold zeros after a buffer of the same size was
filled with `FF` and freed. Its bytes must survive growth to 1 MiB with
`realloc`. The first 100 must survive the next shrink to 100 bytes.

Save the revision, Jacket version, output, and exit codes in the
[run folder](../README.md#add-a-product-scenario). After the program exits,
remove only the files this run created in `build/`.
