# Verify sounds, streams and callbacks on Windows

Follow the [Jacket and MSVC setup](../../README.md#build-the-standalone-consumer) and
[SDL3 setup](../../README.md#set-up-window-and-graphics-tools). Run the four fixtures from the
project root in PowerShell. They open no window and play nothing aloud.

- [mixer.jai](../fixtures/mixer.jai) mixes sounds and streams in memory. It needs no output.
- [audio_control.jai](../fixtures/audio_control.jai) uses the public calls with SDL's silent
  output. A processor holds the mix after each block of 512 frames, so every sample has a known place.
- [audio_threads.jai](../fixtures/audio_threads.jai) attaches, detaches, unloads and closes while
  callbacks run.
- [audio_raylib.jai](../fixtures/audio_raylib.jai) plays the same sounds here and in the raylib 6.2 that
  comes with Jacket. raylib opens the real output with the master volume 0.

```powershell
foreach ($backend in 'vulkan', 'd3d12') {
    foreach ($name in 'mixer', 'audio_control', 'audio_threads', 'audio_raylib') {
        jaic "verification/fixtures/$name.jai" -import_dir modules -exe "build/$name-$backend.exe" - "mrkn_backend=$backend"
        if ($LASTEXITCODE) { throw "The $name fixture build failed for $backend" }
        & "./build/$name-$backend.exe"
        if ($LASTEXITCODE) { throw "The $name check failed for $backend" }
    }
}
```

Each fixture prints one line per group of checks. The last lines are `PASS mixer`,
`PASS audio control`, `PASS audio threads` and `PASS audio like raylib`, with exit code `0`. A
mismatch prints `FAIL` and exits with code `1`. `audio_control.jai` writes a recording into a new folder
below `TEMP` and removes it. SDL's disk driver announces it with two lines that start with `ERROR`.
Build `audio_threads.jai` with `-o` as well, because the timing differs.

The [guide](../../modules/mrknlib/audio-streams.md) defines each call. The
[playback checks](playback.md) cover a program with a window.

## The mix, sample by sample

The expected values come from formulas. Samples without a filter must match within 0.0000002, samples
that went through the filter within 0.002.

| Check | Expected |
| --- | --- |
| Two sounds at once, blocks of any size | Each sample once and in order. The sum of both. |
| Stop, play again, play while it plays | Silence, then the first sample |
| Pause and resume | 256 frames that fade out, silence, 256 frames that fade in. No sample is missing, and another sound plays on. |
| Pan from -1 to 1 and beyond, with a volume and the master volume | The side you move to keeps its level. The other has the gain `x * (3 - x*x) / 1.375`, where `x` goes from 0 to 0.5. |
| A sum beyond 1 | Exactly 1 or -1, after the processors and the master volume |
| Pitches and rates with 0.37 to 2 frames of the sound for each frame of the output | The tone of the formula, and the number of frames that follows from the rates |
| Pitch and rate of the output that change while a sound plays | The tone at the position that follows from all changes |
| The end of a sound with a filter | The last sample is heard, and then the sound ends |
| A whole sound through the filter, in blocks of any size | Its sum, within 0.2 percent |
| Streams with 8, 16 and 32 bits, one and two channels | Every sample of each block, across the two buffers |
| A short block, and no block | Silence up to the end of the buffer. The stream keeps playing. |
| Buffer sizes of 3000, 100, 0 and -5 frames | 3000, then the 1024 that the output asks for at once, then twice `44100 / 30 * 8`, which is 11,760 |
| Callbacks in every format, replaced and removed | Each sample once. No call before the start, during a pause or after removal. |
| Processors on a stream, on a sound and on the mix | They run in the order in which they were attached, before volume and pan |
| `update_sound` with aliases that play | An alias plays the old samples to their end and the new ones from its next start |
| Outputs with 1, 2 and 6 channels | The average, both sides, or the two front speakers |
| A sound with six channels | Each speaker goes to its side |
| Wrong numbers, released sounds and streams, no open output | An error, and nothing changes |

## Threads under load

SDL calls the mix as fast as it can. Each group runs 2000 rounds, for example attach, play, detach,
and then frees the memory of the callback right away. Memory comes in pages that Windows takes back
at once, so any late access ends the program.

| Check | Expected |
| --- | --- |
| Processors on the mix and on a stream, callbacks, `unload_audio_stream` | No call after the return. The check fails if fewer than 100 calls of a group meet a running callback. |
| Sounds, streams and new samples that come and go while another thread mixes | No access to freed memory, and no page stays behind |
| Opening and closing the output 1000 times while callbacks run | Less than 2 MB more memory at the end |
| Calls for one stream while the callback of another one is held | They return at once |
| Calls that wait, made inside a callback | An error with the reason |
| Closing while a callback is always too slow | Less than a second |

On 2026-12-29 between 500 and 2000 calls of each group met a running callback, and closing took at
most 54 ms. The fixture also prints one error on purpose, for `close_audio_device` in a callback.

## Compare with raylib

`audio_raylib.jai` records what both libraries mix, before the master volume. Centered sounds are 0.6875
times as loud in raylib, so the comparison takes that out. It compares samples if the sound has the rate
of the output, and the height of a tone if a filter is involved.

| Check | Largest difference allowed | On 2026-12-29 |
| --- | ---: | ---: |
| A sound with five positions, at volume 1 and 0.3 | 0.000002 | Below 0.0000005 |
| A processor that halves the left side | 0.000002 | Below 0.0000005 |
| Streams with 16 and 32 bits | 0.000002 | Below 0.0000005 |
| A stream with 8 bits, one step of these samples | 0.0078 | 0.0070 |
| A callback that counts | 0.000002 | Below 0.0000005 |
| The height of a tone at pitch 0.5, 1, 1.5 and 2 | 1 percent | 0.2 percent |

On the same day six examples of raylib were translated line by line and mixed in steps of 512 frames
at 44,100 Hz, together with the C originals. A stream with computed samples took the place of music,
which mrknlib cannot play yet.

| Example | Difference, after the 0.6875 and raylib's delay of one frame |
| --- | --- |
| `audio_sound_multi` | None in 204,799 frames |
| `audio_stream_callback` | 0.00000003 |
| `audio_raw_stream` | 0.0000002. When the pan changes, raylib's near side gets louder. |
| `audio_stream_effects` | One frame at each switch of an effect, because of raylib's delay. A pause fades here. |
| `audio_mixed_processor` | The processor hears centered sounds 1.45 times as loud. With equal levels, 25 single frames differ. |
| `audio_sound_loading` | None for the WAV file. The file with 22,050 Hz differs by the filters. |

The filters differ because raylib's is simpler. For 44,100 to 48,000 Hz:

| | Here | raylib |
| --- | ---: | ---: |
| A tone of 10,000 Hz | 0 dB | -1.5 dB |
| A tone of 15,000 Hz | 0 dB | -3.4 dB |
| False tones | Below -65 dB | -22 dB |
| Delay | None | 2.3 frames |

## Speed

Measured on 2026-12-29 on one core for 10 ms of sound at 48,000 Hz. The time is for one of 1000
sounds that play at once. It was the same for 100 sounds.

| Sound | `-o` | Default build | raylib 6.2 |
| --- | ---: | ---: | ---: |
| 48,000 Hz, stereo, pitch 1 | 0.54 us | 4.7 us | 4.0 us |
| 48,000 Hz, mono, pitch 1 | 0.57 us | 7.3 us | 3.9 us |
| 44,100 Hz, stereo, pitch 1 | 22 us | 110 us | 3.9 us |
| 48,000 Hz, stereo, pitch 1.5 | 28 us | 143 us | 8.5 us |
| 48,000 Hz, mono, pitch 1.5 | 20 us | 123 us | 8.5 us |

raylib converts a file with 44,100 Hz while it loads, so it does not pay for that later.
