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

`audio_threads.jai` takes about a minute, because it closes the output 1000 times and SDL needs almost
50 ms for each. Build it with `-o` as well, because the timing differs.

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
| Tones of 8,000 to 20,000 Hz in a file with 192,000 Hz, at pitch 4 and 8 | Silence, because the output cannot hold them |
| Pitch and rate of the output that change while a sound plays | The tone at the position that follows from all changes |
| The end of a sound with a filter | The last sample is heard, and then the sound ends |
| A whole sound through the filter, in blocks of any size | Its sum, within 0.2 percent |
| Streams with 8, 16 and 32 bits, one and two channels | Every sample of each block, across the two buffers |
| A short block, and no block | Silence up to the end of the buffer. The stream keeps playing. |
| A stream whose buffers run out, at pitch 0.5 to 3 | The number of played frames belongs to the sample that you hear. After the last one it counts all of them. |
| A paused stream that is stopped | Both buffers are free, and `resume_audio_stream` does nothing |
| Buffer sizes of 3000, 100, 0 and -5 frames | 3000, then the 1024 that the output asks for at once, then twice `44100 / 30 * 8`, which is 11,760 |
| Callbacks in every format, replaced and removed | Each sample once. No call before the start, during a pause or after removal. |
| Processors on a stream, on a sound and on the mix | They run in the order in which they were attached, before volume and pan |
| A sound that starts right after a change of the master volume | The new volume from its first sample |
| A sound that stops between two of its processors | Silence, and nothing of a half processed block |
| A processor that is detached and attached again while a later one runs | It changes each block once |
| `update_sound` with aliases that play | An alias plays the old samples to their end and the new ones from its next start |
| A copy of a sound with another length or other channels, and a stream passed as a sound | `update_sound` goes by the sound that was loaded, or gives an error |
| Outputs with 1, 2 and 6 channels | The average, both sides, or the two front speakers |
| A sound with six channels | Each speaker goes to its side |
| Wrong numbers, released sounds and streams, no open output | An error, and nothing changes |

## Threads under load

SDL calls the mix as fast as it can. Each group runs 2000 rounds, for example attach, play, detach,
and then frees the memory of the callback right away. Memory comes in pages that Windows takes back
at once, so any late access ends the program. If a round takes 60 seconds, the fixture reports a wait
without an end.

| Check | Expected |
| --- | --- |
| Processors on the mix and on a stream, callbacks, `unload_audio_stream` | The callback has ended when the call returns, and never runs again. In every second round it is running when the call starts. |
| A slow callback at pitch 1000, while its voice stops or is removed, while the mixer halts and while another callback is set | The one running call ends, and no other call begins |
| Sounds, streams and new samples that come and go while another thread mixes | No access to freed memory, and no page stays behind |
| Opening and closing the output 1000 times while callbacks run | Less than 2 MB more memory at the end |
| Calls for one stream while the callback of another one is held | They return at once |
| Calls that wait, made inside a callback, also for an empty stream or sound | An error that names the callback |
| Closing while a processor is always too slow | At most two more calls of it |

The fixture also prints one error on purpose, for `close_audio_device` in a callback.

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
at 44,100 Hz, together with the C originals. A stream with computed samples took the place of music.
The [music checks](music.md) compare the examples that play files.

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

For the stereo filter, build `resampler.jai` and `mixer.jai` with `-o` as well as the default settings.
The [channel check](waves.md#changing-the-rate-of-a-stream) compares each side with the same samples in mono.
The default build and the ends of a sound use the scalar filter.

For [#146](https://github.com/markinspencer/mrknlib/issues/146), mix a 441 Hz tone in stereo at 44,100 Hz
output in blocks of 512 frames. Play one sound and its aliases. Divide the amplitude of 0.4 by
the number of voices and set the right sample to half the left with the opposite sign. Time the mixer alone.
Skip four blocks and take the median of the next 32. Check the peak, the stereo levels and the number of
crossings through zero. Alternate the builds for eight runs each.

These are the median block times and ranges in milliseconds on 2026-12-29 with `-o` and raylib 6.2 in release mode.
One block lasts 11.61 ms. The earlier build was `59a7f1af`. The [guide](../../modules/mrknlib/audio-streams.md#how-many-sounds-can-play)
also lists the medians of five runs without `-o`.

| Stereo sounds | Earlier | Now | raylib |
| --- | ---: | ---: | ---: |
| 64 at 44,100 Hz | 0.034 (0.034 to 0.035) | 0.035 (0.034 to 0.036) | 0.240 (0.238 to 0.244) |
| 64 at 22,050 Hz | 1.458 (1.447 to 1.497) | 0.368 (0.364 to 0.397) | 0.240 (0.239 to 0.244) |
| 64 at 40,000 Hz | 1.529 (1.503 to 1.603) | 0.797 (0.781 to 0.889) | 0.242 (0.238 to 0.246) |
| 64 at 48,000 Hz | 1.760 (1.730 to 1.980) | 1.066 (0.945 to 1.145) | 0.240 (0.238 to 0.243) |
| 64 at 44,100 Hz, pitch 1.5 | 1.923 (1.908 to 2.881) | 0.801 (0.782 to 0.823) | 0.584 (0.578 to 0.615) |
| 400 at 44,100 Hz, pitch 1.5 | 12.161 (12.128 to 12.292) | 5.149 (5.129 to 5.477) | 3.665 (3.634 to 3.689) |

At pitch 1.5 with 400 sounds, all eight medians stayed below half a block. Individual blocks took
up to 11.29 ms, with 95 percent at or below 5.99 ms.

Compare the samples of every block with the earlier build, including the four warm-up blocks.
In 368,640 samples from the five rates and pitches with both 64 and 400 voices, the largest difference
was 0.00000453. A separate comparison of 2,079,104 stereo samples of noise through the resampler
gave a largest difference of 0.000000537 with `-o` and zero in the default build.

The half-rate case lands on a sample or halfway between two samples. Other rates often need different
weights on the two sides. raylib converts the file when it loads and uses a simpler filter for pitch.

### Before the stereo filter optimization

Measured on 2026-12-29 on one core for 10 ms of sound at 48,000 Hz. The time is for one of 1000
sounds that play at once and share their samples.

| Sound | `-o` | Default build | raylib 6.2 |
| --- | ---: | ---: | ---: |
| 48,000 Hz, stereo, pitch 1 | 0.67 us | 4.6 us | 4.0 us |
| 48,000 Hz, mono, pitch 1 | 0.76 us | 6.9 us | 3.9 us |
| 44,100 Hz, stereo, pitch 1 | 22 us | 119 us | 3.9 us |
| 48,000 Hz, stereo, pitch 1.5 | 28 us | 157 us | 8.5 us |
| 48,000 Hz, mono, pitch 1.5 | 21 us | 124 us | 8.5 us |

raylib converts a file with 44,100 Hz while it loads, so it does not pay for that later.

More than 1000 sounds at pitch 1 no longer fit into the cache of the processor, and each one takes
longer. So the most sounds come from a second measurement. It adds sounds until a block of 512
frames at 44,100 Hz takes the 11.6 ms that the block lasts.

| Stereo sounds | `-o` | Default build | raylib 6.2 |
| --- | ---: | ---: | ---: |
| 44,100 Hz, pitch 1 | 12,400 to 13,600 | 2,300 to 2,400 | 2,900 |
| 40,000 Hz, pitch 1 | 490 | 97 to 99 | |
| 48,000 Hz, pitch 1 | 420 | 85 to 89 | |
| 44,100 Hz, pitch 1.5 | 390 | 75 | 1,270 |

An independent measurement with SDL's silent output, which adds the public calls and the thread of the
output, gave about 11,000, 480 and 380 sounds with `-o`.
