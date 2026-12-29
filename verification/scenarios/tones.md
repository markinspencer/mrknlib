# Verify MP3 and OGG files on Windows

Follow the [Jacket and MSVC setup](../../README.md#build-the-standalone-consumer). Run the
[fixture](../fixtures/tones.jai) from the project root in PowerShell. It imports the modules
`mrknlib/mp3` and `mrknlib/vorbis` alone, so it needs no renderer, window or audio device.

```powershell
jaic verification/fixtures/tones.jai -import_dir modules -exe build/tones.exe
if ($LASTEXITCODE) { throw 'The tones fixture build failed' }
./build/tones.exe
if ($LASTEXITCODE) { throw 'The tones check failed' }
```

Expect `PASS tones` and exit code `0`. A mismatch prints `FAIL` and exits with code `1`.

## The files

Each channel of a file holds one tone that swells and fades. Frame `n` of `N` has the value
`height * sin(pi * n / N) * sin(2 * pi * frequency * n / rate)`. The fixture compares every
sample with this formula and never with the output of a decoder. The small Vorbis file of the
codebook checks comes from [vorbis_bytes.jai](../fixtures/vorbis_bytes.jai), field by field.

| File | Rate | Frames of the tone | Left | Right | Encoder |
| --- | ---: | ---: | --- | --- | --- |
| [stereo.mp3](../fixtures/tones/stereo.mp3) | 44100 Hz | 10000 | 441 Hz, height 0.5 | 441 Hz, height 0.4 | LAME, 256 kbit/s, joint stereo, with an `Info` header |
| [mono.mp3](../fixtures/tones/mono.mp3) | 22050 Hz | 5000 | 300 Hz, height 0.5 | | LAME, 64 kbit/s, without a header |
| [stereo.ogg](../fixtures/tones/stereo.ogg) | 44100 Hz | 10000 | 441 Hz, height 0.5 | 1000 Hz, height 0.25 | libvorbis 1.3.7, quality 0.4, one packet on each page |
| [mono.ogg](../fixtures/tones/mono.ogg) | 22050 Hz | 5000 | 300 Hz, height 0.5 | | libvorbis through libsndfile, quality 0.2 |

LAME makes its input 5 percent quieter at 64 kbit/s. The input of `mono.mp3` was louder by as
much, so the file holds the height in the table. That file does not name its delay. It has 11
blocks of 576 frames, and its tone starts after 1105 of them. LAME adds 576 frames and every
decoder another 529.

## Checks

| Check | Expected |
| --- | --- |
| Rate, channels and number of frames | The values in the table, and 6336 frames for `mono.mp3` |
| Every sample of the MP3 files | The formula within 0.0005 of full volume. LAME itself is off by 0.00012. |
| Every sample of the OGG files | The formula within 0.01 of full volume. The encoder leaves out more here and is off by 0.0062. |
| A jump to every seventh frame, from the end to the start | The same samples as in one pass |
| A frame before the start or behind the end | Refused |
| `stereo.mp3` between two ID3 tags, the first with an MP3 block inside | The same samples |
| Both MP3 files with an APE tag that holds a title, with and without the header of the tag, and with an ID3 tag behind it | The same samples |
| Both stereo files cut to every 13th length, starting with 0 bytes | An error, or fewer frames with the same samples |
| One bit changed in every 11th byte of `stereo.ogg`, one byte at a time | An error, or fewer frames with the same samples, because each page has a checksum |
| A wrong checksum on the seventh page of `stereo.ogg` | `frame_count` stays 10000. `read` gives the frames up to the end of the sixth page. After a jump the last frame is right. |
| `mono.ogg` behind `stereo.ogg` | Only the samples of the first |
| The first page of an Opus stream before `stereo.ogg` | The samples of `stereo.ogg` |
| That page alone | An error that names Opus |
| A small Vorbis file with a codebook that has one dimension, 2 entries and a grid or a list of values | 32 frames |
| The same file with 0 dimensions and 0 entries in that codebook | An error within 10 seconds. A reader without this check never ends or divides by zero. |
| Text, no bytes, an ID3 tag that is cut short | An error that names the reason |
| Memory after all checks | None left behind |

A shift by one frame changes the loudest tone of each file by 0.03 or more, so both tolerances find it.

## Cut and damaged files

Both readers give what is left of a cut file. For MP3 files that is the same as in raylib. The
OGG reader needs whole pages, and raylib also reads a cut one. All the sound of `mono.ogg` is in
its last page. Without its last byte that file is an error here, and raylib gives 5000 frames.

OGG files have a checksum for each page. MP3 files have none that the reader checks, so a changed
bit in one can go unnoticed.

| File | `open` | `read` |
| --- | --- | --- |
| An MP3 file that is cut | `frame_count` holds the frames of the whole blocks that are left, also if the `Info` header names more | All of these frames |
| An OGG file that is cut | `frame_count` ends with the last whole page | All of these frames |
| A cut file without a whole block or page of sound | An error | |
| A wrong checksum on a page with headers or on the first page with sound | An error | |
| A wrong checksum on one of the last two pages | `frame_count` ends before that page | All of these frames |
| A wrong checksum on another page, with another stream behind this one | `frame_count` can end before that page | All of these frames |
| A wrong checksum on another page | `frame_count` still counts to the end of the file | The frames before that page, and then 0 at each further call. A jump behind the page reads on from there. |

So `read` gives fewer frames than `frame_count` only for an OGG file with a page in the middle
that is damaged, missing or in the wrong place. A caller that waits for all frames must stop when
`read` gives 0.
