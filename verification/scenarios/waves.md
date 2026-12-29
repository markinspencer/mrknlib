# Verify waves on Windows

Follow the [Jacket and MSVC setup](../../README.md#build-the-standalone-consumer) and
[SDL3 setup](../../README.md#set-up-window-and-graphics-tools). Run the two fixtures from the
project root in PowerShell. They open no window and play nothing aloud.

- [waves.jai](../fixtures/waves.jai) loads, damages, changes and exports waves in memory. Its
  small files are in [wave_bytes.jai](../fixtures/wave_bytes.jai).
- [sound_samples.jai](../fixtures/sound_samples.jai) records what a sound plays with SDL's
  `disk` driver. The file goes into a new folder below `TEMP`, which the fixture removes.

```powershell
foreach ($backend in 'vulkan', 'd3d12') {
    foreach ($name in 'waves', 'sound_samples') {
        jaic "verification/fixtures/$name.jai" -import_dir modules -exe "build/$name-$backend.exe" - "mrkn_backend=$backend"
        if ($LASTEXITCODE) { throw "The $name fixture build failed for $backend" }
        & "./build/$name-$backend.exe"
        if ($LASTEXITCODE) { throw "The $name check failed for $backend" }
    }
}
```

Expect `PASS waves` and `PASS sound samples` for each renderer and exit code `0`. A mismatch
prints `FAIL` and exits with code `1`. The disk driver of SDL announces itself with two lines
that start with `ERROR`.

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
| Text, no bytes, an MP3 file and an OGG file | An error that names the reason |
| Every seventh frame of a QOA file with two blocks and of the FLAC file, from the end to the start | The same samples as in one pass |
| Crop, copy and wrong ranges | The chosen frames. The source and a refused wave stay as they were. |
| 8, 16 and 32 bits, one and two channels | Values that both sizes can hold survive. Two channels become their average. |
| A tone of 1000, 3000 or 10000 Hz between 8000, 44100 and 48000 Hz | The same tone within 0.001 in the middle half |
| A tone of 5000 Hz from 48000 to 8000 Hz | Silence within 0.001, because 8000 Hz can only hold tones up to 4000 Hz |
| Export as WAV and raw samples | The expected bytes |
| Export a tone as QOA and load it | Every sample within 1 percent of full volume |
| Export as Jai code | The compiler reads the constant, and it has the same samples |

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
