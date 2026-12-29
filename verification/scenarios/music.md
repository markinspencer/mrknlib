# Verify music on Windows

Follow the [Jacket and MSVC setup](../../README.md#build-the-standalone-consumer) and
[SDL3 setup](../../README.md#set-up-window-and-graphics-tools). Run the three fixtures from the
project root in PowerShell. They open no window and play nothing aloud.

- [music.jai](../fixtures/music.jai) uses the public calls with SDL's silent output. A processor holds
  the mix after each block of 512 frames, so every sample has a known place.
- [modules.jai](../fixtures/modules.jai) reads XM and MOD songs in memory. It needs no output.
- [modules_raylib.jai](../fixtures/modules_raylib.jai) plays songs here and in the raylib 6.2 that comes
  with Jacket. raylib opens the real output with the master volume 0. The output must run at
  48000 Hz, otherwise raylib changes the rate of MOD songs and the check fails.

```powershell
foreach ($backend in 'vulkan', 'd3d12') {
    foreach ($name in 'music', 'modules', 'modules_raylib') {
        jaic "verification/fixtures/$name.jai" -import_dir modules -exe "build/$name-$backend.exe" - "mrkn_backend=$backend"
        if ($LASTEXITCODE) { throw "The $name fixture build failed for $backend" }
        & "./build/$name-$backend.exe"
        if ($LASTEXITCODE) { throw "The $name check failed for $backend" }
    }
}
```

The last lines are `PASS music`, `PASS modules` and `PASS modules_raylib`, with exit code `0`. A mismatch
prints `FAIL` and exits with code `1`.

- `music.jai` finds bugs that depend on the optimizer when you build it with `-o` as well.
- `modules.jai` takes about 20 seconds, because it plays thousands of damaged files with bounds checks.
- `modules_raylib.jai` takes about 40 seconds, because raylib plays its songs in real time. It fails if
  raylib has not played a song after 30 seconds.

The [guide](../../modules/mrknlib/music.md) defines each call.

## The files

The recording is two seconds long, with another tone in each second. Frame `n` of a second has the value
`height * sin(pi * n / 44100) * sin(2 * pi * frequency * n / 44100)`.

| Second | Left | Right |
| --- | --- | --- |
| First | 441 Hz, height 0.5 | 700 Hz, height 0.25 |
| Second | 882 Hz, height 0.4 | 300 Hz, height 0.3 |

The library writes the WAV and QOA files itself. The others come from libsndfile 1.2.2:
[seconds.flac](../fixtures/tones/seconds.flac) with 16 bits,
[seconds.mp3](../fixtures/tones/seconds.mp3) with a constant bit rate and
[seconds.ogg](../fixtures/tones/seconds.ogg) with Vorbis.

The XM and MOD songs are text in the fixtures. [module_songs.jai](../fixtures/module_songs.jai) turns
them into the bytes of a file, so no foreign music lies in the project.

## Music, sample by sample

Each sample is compared with the formula: within 0.00003 for WAV and FLAC, 0.003 for QOA and 0.01 for MP3
and OGG. A shift by one frame changes the tones by up to 0.05.

| Check | Expected |
| --- | --- |
| Two seconds in each of the five formats, three passes | Every sample in order, without a gap between two passes |
| Pause, resume, stop, play again | A fade, silence, and the next sample |
| Jumps to the first, the last and other frames, while the music plays, during a pause and before the start | The sample at that frame, and the time at once |
| Jumps to -0.001, 2.001 and no number | An error. The music goes on. |
| Without `looping`, 1 to 6000 frames with buffers of 2000 to 9000 | The last sample, then silence. The music plays until it was heard, and then the time is 0. |
| All seven formats with an end exactly at the end of a buffer, and no more updates, at pitch 1 and 1.5 | Without `looping` the music has stopped, the time is 0, and it plays again from its first sample. With `looping` it waits at its end, and the next update goes on. |
| Jumps to `get_music_time_length` in files of 256 seconds and 0 to 12 frames, which a `float32` rounds | The end. With `looping` the first sample follows. |
| `looping` changed while the music plays | The next end counts |
| No update for a while | The samples of both buffers, then silence. The next update goes on with the next sample. |
| Volume, pan, a processor on `music.stream`, and pitch 1.5 and 2 across the loop | The formula, and the time that belongs to it |
| Loops of 1, 7, 3000 and 3001 frames | Every sample. 100 more blocks take no more memory. |
| One and six channels | The same as a sound with these samples. Nine channels are an error. |
| XM and MOD songs that go back to their middle | The same as a WAV file with these samples written out, the time of the place, and an error when seeking |
| An OGG file with a wrong checksum on its seventh page | The sound before that page. One update returns the reason, the music ends, and it can play again. |
| Text, no bytes, a missing file, an unknown extension | An error that names the reason |
| A file through the [file callback](../../modules/mrknlib/files.md), 20 musics with the bytes of one file, unloaded twice, unloaded by `close_audio_device` | Each plays from its own place. Released music returns errors. |
| Memory after all checks | None left behind |

## XM and MOD songs without raylib

| Check | Expected |
| --- | --- |
| Samples with 8 and 16 bits, one and two channels, also stereo with 16 bits, loops forwards and in both directions, also from an offset | Each frame plays one sample of the file, at the side of its panning |
| Ways through a song with jumps, breaks, loops and pauses | The rows in the right order, for three passes, and the frame to which the song returns |
| Songs that change their speed | The number of frames that follows from the ticks |
| Two readers of one file, read in blocks of 1 to 12800 frames, and after a restart | The same samples |
| Wrong headers, a cut file, a loop that never ends | An error that names the reason |
| 3000 damaged files of each format | An error or sound. None crashes or leaves memory behind. |

## Compare with raylib

`modules_raylib.jai` plays twelve songs for two passes and compares every frame with what raylib's stream
gives, before volume and pan. Together they use every effect that raylib knows, except random waveforms
and the effect 9 of MOD files, which raylib starts at the wrong place. raylib plays the rest of a row before
an XM song, so the check first looks for the frame where the song starts. The songs give the
effects that repeat their last value such a value first, because raylib still has one from measuring.

On 2026-12-29 all songs were equal in every bit:

| Songs | Frames |
| --- | ---: |
| XM with pitch, vibrato, volume, panning, notes and envelopes, and the way through the song | 702,720 |
| XM with Amiga periods, pitch and vibrato | 230,400 |
| MOD with pitch, vibrato, volume and notes, and the way through the song | 897,720 |

The check also expects raylib's lengths. They are equal for XM songs whose ticks last whole frames. A MOD song
ends one row earlier in raylib.

On the same day, with raylib's players built from their source, without the start that raylib adds:

| Songs | Equal in every bit |
| --- | --- |
| `mini1111.xm` from raylib's examples, 6,200,000 frames | All |
| 1500 random XM songs | All, after three reads outside of a sample or a pattern were taken out of raylib's code |
| 500 random XM songs with loops in both directions, against raylib with the samples written out | 499. In the other one a note slides below the lowest note, which raylib does not define. |
| 798 random MOD songs | All, after the same correction and one of the effect 9 |
| 60,600 damaged XM and MOD files | None crashed. 37 were refused because they never end. |

raylib's examples `audio_music_stream` and `audio_module_playing` were translated line by line and mixed
in steps of 512 frames at 44,100 Hz, together with the C originals.

| Example | Difference, after the 0.6875 and raylib's delay of one frame |
| --- | --- |
| `audio_music_stream`, with a restart, a pause and another volume | Below 0.00003. A pause and a stop fade over 256 frames here. Up to the pause the played time is equal in every step. |
| `audio_module_playing`, with a restart and a pause | raylib starts with the rest of a row, 1671 frames before the song. Its ticks then begin up to a frame earlier or later, which changes samples by up to 0.4. Without that start it gives the same 2,600,000 frames as this player. |

The picture of the first is equal in every pixel. In the second the edges of the circles and the time bar
differ.

## Speed

Measured on 2026-12-29 with stereo files and an output of 48,000 Hz. A call fills one buffer of 12,800
frames about four times a second. The first call after a start fills two.

| File | Longest call, `-o` | First call, `-o` | Longest call, default build | First call, default build |
| --- | ---: | ---: | ---: | ---: |
| WAV | 0.012 ms | 0.06 ms | 0.11 ms | 0.26 ms |
| FLAC | 0.19 ms | 0.40 ms | 3.3 ms | 6.2 ms |
| QOA | 0.13 ms | 0.22 ms | 1.8 ms | 3.0 ms |
| OGG | 0.33 ms | 0.70 ms | 4.8 ms | 7.0 ms |
| MP3 | 0.25 ms | 0.49 ms | 3.8 ms | 7.4 ms |
| MOD, 4 channels | 0.13 ms | 0.29 ms | 1.1 ms | 2.3 ms |
| MOD, 32 channels | 0.52 ms | 1.05 ms | 3.6 ms | 6.8 ms |
| XM, 11 channels | 0.18 ms | 0.32 ms | 1.2 ms | 1.8 ms |
| XM, 32 channels that all play | 0.94 ms | 1.90 ms | 4.9 ms | 9.7 ms |

## Size of a program

| Program on Vulkan | Before | After | With `-o`, before | With `-o`, after |
| --- | ---: | ---: | ---: | ---: |
| Only a window | 3,512,832 | 3,512,832 | 2,976,256 | 2,976,256 |
| `load_sound` and no music | 3,919,872 | 3,925,504 | 3,066,368 | 3,059,712 |
| Music | | 4,210,176 | | 3,113,472 |

A program without music holds none of the texts of the XM and MOD players, so they are left out.
