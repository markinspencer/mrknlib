# Verify waves on Windows

Follow the [Jacket and MSVC setup](../../README.md#build-the-standalone-consumer) and
[SDL3 setup](../../README.md#set-up-window-and-graphics-tools). Run the three fixtures from the
project root in PowerShell. They open no window and play nothing aloud.

- [waves.jai](../fixtures/waves.jai) loads, damages, changes and exports waves in memory. Its
  small files are in [wave_bytes.jai](../fixtures/wave_bytes.jai).
- [sound_samples.jai](../fixtures/sound_samples.jai) records what a sound plays with SDL's
  `disk` driver. The file goes into a new folder below `TEMP`, which the fixture removes.
- [resampler.jai](../fixtures/resampler.jai) checks the module that changes the rate. It needs
  no renderer, so one build is enough.

```powershell
foreach ($backend in 'vulkan', 'd3d12') {
    foreach ($name in 'waves', 'sound_samples') {
        jaic "verification/fixtures/$name.jai" -import_dir modules -exe "build/$name-$backend.exe" - "mrkn_backend=$backend"
        if ($LASTEXITCODE) { throw "The $name fixture build failed for $backend" }
        & "./build/$name-$backend.exe"
        if ($LASTEXITCODE) { throw "The $name check failed for $backend" }
    }
}
jaic verification/fixtures/resampler.jai -import_dir modules -exe build/resampler.exe
if ($LASTEXITCODE) { throw 'The resampler fixture build failed' }
./build/resampler.exe
if ($LASTEXITCODE) { throw 'The resampler check failed' }
```

Expect `PASS waves` and `PASS sound samples` for each renderer, then `PASS resampler`, and
exit code `0`. A mismatch prints `FAIL` and exits with code `1`. The disk driver of SDL
announces itself with two lines that start with `ERROR`.

The [guide](../../modules/mrknlib/waves.md) defines each call. The
[audio checks](audio.md#check-the-decoded-samples) cover the encodings of WAV files, and
[damaged sound files](font-sound-files.md) covers `load_sound`.

## Waves

| Check | Expected |
| --- | --- |
| A WAV file with 4 samples and a QOA file with 20 | The samples that follow from the definition of the format |
| A FLAC file with 100 frames of two curves, named `wav` | The values of the curves, exactly |
| Each of these files cut at every length | An error, and no memory left behind |
| Every bit after the header of the FLAC file changed | An error, because each block has a checksum |
| A FLAC file and a QOA file that name too many or too few frames | An error, also from `open` of the reader alone |
| Zeros, an ID3v1 tag, an APE tag with or without its header, or both tags behind these files | The same number of frames |
| A cut tag, a tag with a wrong length, tags in the wrong order, or other bytes behind them | An error |
| The FLAC file without its length, cut at every length | 32, 64 or 96 frames where a block ends, otherwise an error |
| That file with a changed last checksum | An error |
| [Two tones](tones.md) as an MP3 file and as an OGG file named `wav` | The formula of the tones, within 0.0005 and 0.01 of full volume |
| That OGG file without its last 300 bytes | 8768 frames, the ones in its whole pages |
| That OGG file with one changed bit in the middle | An error, and no memory left behind |
| Text, no bytes and the first four bytes of an MP3 file | An error that names the reason |
| Every seventh frame of a QOA file with two blocks and of the FLAC file, from the end to the start | The same samples as in one pass |
| Crop, copy and wrong ranges | The chosen frames. The source and a refused wave stay as they were. |
| 8, 16 and 32 bits, one and two channels | Values that both sizes can hold survive. Two channels become their average. |
| A tone of 1000, 3000 or 10000 Hz between 8000, 44100 and 48000 Hz | The same tone within 0.001 in the middle half |
| A tone of 5000 Hz from 48000 to 8000 Hz | Silence within 0.001, because 8000 Hz can only hold tones up to 4000 Hz |
| One sample at 16,777,215 Hz to 1 Hz, with no more than 1024 bytes at once | One frame |
| Export as WAV and raw samples | The expected bytes |
| Export a tone as QOA and load it | Every sample within 1 percent of full volume |
| Export as Jai code | The compiler reads the constant, and it has the same samples |

## Timing wave format

Convert four minutes of 32-bit stereo from 48,000 to 44,100 Hz. Time only `wave_format` or
raylib 6.2's `WaveFormat`, then check for 10,584,000 frames. Reverse the order of the builds
on alternate runs. In four runs the median was 306 ms with `-o` (305 to 306), 2701 ms in
the default build (2693 to 2733) and 226 ms in raylib (225 to 226).

## Changing the rate of a stream

The module `mrknlib/resampler` takes samples in pieces and keeps what it needs between them.
The two rates decide how many input frames go into one output frame. Whole rates never round,
so the place in the sound stays exact.

The output holds tones up to half of its rate. Up to 8 input frames for each output frame the
filter grows with the rates. So tones up to 0.9 of this limit stay, and those from 1.1 times the
limit are silent. Above 8 the filter keeps its 192 frames on each side. Then the room around the
limit is a 140th of the input rate on each side, at any ratio. Inside it tones get weaker, and
those above the limit come back as false tones.

| Check | Expected |
| --- | --- |
| Equal rates with noise, 1 to 3 channels and pieces of 1 to 5000 frames | The same samples, exactly |
| Rates from 1 to 5 up to 40 to 1 with pieces of 1, 13 and 700 frames | The samples of one pass within 0.00001 |
| 48,000 frames from 48,000 to 44,100 Hz in pieces of any size | 44,100 frames |
| 441 frames from 44,100 to 48,000 Hz in pieces of any size | 480 frames. One frame more gives 482. |
| One minute between 44,100 and 48,000 Hz, both ways | One minute of frames, and the tone has not moved at the end |
| Two and five channels, including 44,100 to 48,000 Hz and back, 48,000 to 44,101 Hz, half rate and pitch 1.5 | Each channel as if it were alone, within 0.00001 |
| Tones up to 0.9 of the limit between 8000 and 96000 Hz | The same tone. No sample is off by more than a 500th of its height. |
| Tones from 1.1 times the limit | Silence within the same tolerance |
| Tones with 8.01, 16, 32, 100 and 1000 input frames for each output frame | The same tone up to a 140th of the input rate below the limit, silence from a 140th above it, and a constant level at any ratio. The same tolerance. |
| Rates that change with every frame, with 0.5 to 3 input frames for each output frame | The tone at the position that follows from all changes |
| After 200 frames, change the input from 44,101 to 44,100 Hz at 48,000 Hz output, or from 48,001 to 48,000 Hz at 44,100 Hz output | The next 480 samples follow the tone from its fractional position. |
| 480 frames at 16,000 Hz: 958 frames at 48,000 Hz, 320 at 32,000 Hz, the rest at 48,000 Hz | 1280 frames in all |
| 1 to 5 frames, given at one rate, at a second and again at the first, for all pairs of four usual rates | The number of frames that whole-number arithmetic gives |
| The same between 384,000 and 383,999 Hz, with the last frame as close to the end as these rates allow | That frame is there |
| 1000, 16,777,215 and 1,000,000,000 Hz to 1 Hz | The number of frames that follows from the rates |
| Rates of 0, below 0, and more than 2,147,483,648 to 1 | Refused, and the rates before stay |
| A restart in the middle of a sound | The first sample of the new input, exactly |
| Any request for memory while it runs | None |

The channel check puts NaNs before the samples so a read before the start spoils the result.
At 48,000 to 44,101 Hz the filter has 27 weights per side. Swapping channels or weights in
the last three changes the result even when the first six groups of four are correct.

The filter starts with 256 places between samples and 24 samples on each side. Above 8 input
frames for each output frame, it has 64 places for each output frame. With `-o`, the streaming
resampler uses [exact weights](audio-streams.md#speed) at the 160 positions from 44,100 to
48,000 Hz and the 147 positions in reverse. A rate change can leave the sound between those
positions. Then it keeps its place and uses the usual interpolation.

A new output rate can put the place between two of its steps, where it must be rounded. Then a
place within 2^-20 of a step counts as that step. Rounding moves it by at most 2^-51 times the
rate, which is less than 2^-32 of a step at 384,000 Hz. So more than 4000 changes in a row fit
into the limit before the place meets a step again. A real place between the steps is at least
1 divided by the rate before away from them. Up to 1,048,575 Hz that is more than 2^-20. The
usual rates from 8000 to 384,000 Hz stay 1/7056 of a step away in every order. Only three or
more unusual rates in a row can come closer. Then a frame can be lost if it lies less than a
millionth of a step before the end.

## Samples of a sound

The recording must have four audible parts at 44,100 Hz.

| Part | Left | Right | Frames |
| --- | ---: | ---: | ---: |
| A sound from a wave, whose own samples are erased before it plays | 8192 | 0 | 44,100 |
| The same sound, stopped by `update_sound` | 8192 | 0 | Fewer than 44,100 |
| An alias with the new first half | 0 | 4096 | 22,050 |
| The old second half | 8192 | 0 | 22,050 |

The fixture also expects errors for too many frames, a list that is too short, a negative
number and an empty sound. Without a device, `load_sound_from_wave` must give an error.
