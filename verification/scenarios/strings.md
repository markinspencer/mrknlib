# Verify characters and strings on Windows

Follow the [Jacket and MSVC setup](../../README.md#build-the-standalone-consumer).
Run the [fixture](../fixtures/strings.jai) from the project root in PowerShell.
It imports `mrknlib` without opening a window and writes no files.

```powershell
jaic verification/fixtures/strings.jai -import_dir modules -exe build/strings.exe
if ($LASTEXITCODE) { throw 'String fixture build failed' }
.\build\strings.exe
if ($LASTEXITCODE) { throw 'String check failed' }
```

Expect `PASS characters and strings` and exit code `0`. A mismatch prints
`FAIL` and exits with code `1`. Repeat the build with
`- mrkn_backend=vulkan` and with `- mrkn_backend=d3d12`.

## Check UTF-8

The bytes come from the table in [RFC 3629](https://www.rfc-editor.org/rfc/rfc3629#section-3).

| Text or number | Expected |
| --- | --- |
| `Aé🙂` | Three codepoints. Forward steps of 1, 2 and 4 bytes, backward steps of 4, 2 and 1 |
| `a`, a zero byte, `é` | Three codepoints, the second one is 0 with size 1 |
| The first and last number of each length, such as `0x7F`, `0x80`, `0x7FF` and `0x800` | The bytes of the RFC, and the same number back |
| -1, `0xD800`, `0xDFFF`, `0x110000` | An empty text |
| Lone, missing and overlong bytes, surrogates, values above `0x10FFFF` | `?` with size 1 for every byte, in both directions |
| `a`, `C3`, `é`, `E2 82`, `z` | `a`, `?`, `é`, `?`, `?`, `z` in both directions |
| Position 2 of `🙂` | `?` with size 1 in both directions |
| A position before or behind the text | 0 and 0 |

## Check the strings

| Case | Expected |
| --- | --- |
| Search `x` and `z` in `éx` | 2 and -1 |
| Replace `aa` in `aaaa` by `b` | `bb` |
| Replace with an empty search, or between markers when one is missing | An empty text |
| Lines of `one\r\n\nthree\n` | `one\r`, empty, `three`, empty. The third one lies in the given text. |
| Split `,a,,b` and join it again | Four pieces, then the same text |
| `player_score`, `Player_score`, `red apple`, `HTTPRequest` | The names in the [guide](../../modules/mrknlib/strings.md#upper-and-lower-case) |
| `2147483648` and `-2147483649` as whole numbers | The largest and the smallest `s32` |
| `0.25`, `.5`, `5.` and `1.5.5` | 0.25, 0.5, 5 and 1.5 |
| Texts of 6,000 bytes and 2,001 pieces | Complete results |

An allocator counts the open blocks. Each list and each text that the
[guide](../../modules/mrknlib/strings.md#who-frees-what) calls yours is one block, and
freeing it once leaves none. The other calls leave no block.

## Compare with raylib

The fixture needs no raylib. After a change to the behavior, compare with raylib's own
code as well. Compile `src/rtext.c` of [raylib 6.2](https://github.com/raysan5/raylib/releases/tag/6.2)
with MSVC twice, once as it is and once with `MAX_TEXT_BUFFER_LENGTH` and
`MAX_TEXTSPLIT_COUNT` set to 65536. Give both sides the same random texts: empty, ASCII,
valid and damaged UTF-8, lengths around 1,024 and up to 4,000 bytes, empty markers and
positions outside of the text.

The build with the larger limits must match in every string call. The first one may differ
only for texts at its limits. In the calls for characters every text without damage must
match. Expect no other differences than the ones in the
[guide](../../modules/mrknlib/strings.md#differences-from-raylib).

Save the revision, Jacket version, output and exit codes in the
[run folder](../README.md#add-a-product-scenario). Remove only the files this
run created in `build/`.
