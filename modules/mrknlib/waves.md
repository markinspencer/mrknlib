# Waves

A `Wave` holds the samples of a sound in memory. You can load it from a file, change it, save
it and make a sound of it. Only the sound needs `init_audio_device()`. Everything else on this
page works without a device and without a window.

```jai
#import "Basic";
#import "mrknlib";

main :: () {
    wave, error := load_wave("assets/voice.flac");
    if error return;
    defer unload_wave(wave);
    print("% seconds\n", cast(float32) wave.frame_count / wave.sample_rate);

    half_a_second := wave.sample_rate / 2;
    wave_crop(*wave, 0, half_a_second);
    wave_format(*wave, 22050, 16, 1);
    export_wave(wave, "short-voice.wav");
}
```

This saves the first half second as a smaller file with one channel. If the file is shorter,
`wave_crop` returns an error and the wave keeps its length.

| raylib | Jai |
| --- | --- |
| `LoadWave` | `wave, error := load_wave(file_name);` |
| `LoadWaveFromMemory` | `wave, error := load_wave_from_memory(file_type, file_data);` |
| `IsWaveValid` | `is_wave_valid(wave)` |
| `UnloadWave` | `unload_wave(wave);` |
| `WaveCopy` | `copy, error := wave_copy(wave);` |
| `WaveCrop` | `ok, error := wave_crop(*wave, init_frame, final_frame);` |
| `WaveFormat` | `ok, error := wave_format(*wave, sample_rate, sample_size, channels);` |
| `LoadWaveSamples` | `samples, error := load_wave_samples(wave);` |
| `UnloadWaveSamples` | `array_free(samples);` |
| `ExportWave` | `ok, error := export_wave(wave, file_name);` |
| `ExportWaveAsCode` | `ok, error := export_wave_as_code(wave, file_name);` |
| `LoadSoundFromWave` | `sound, error := load_sound_from_wave(wave);` |
| `UpdateSound` | `ok, error := update_sound(sound, data, frame_count);` |

## What a wave holds

| Field | Meaning |
| --- | --- |
| `frame_count` | The length in frames. A frame has one sample for each channel. |
| `sample_rate` | Frames in a second, for example 44100 |
| `sample_size` | Bits of a sample: 8, 16 or 32 |
| `channels` | 1 for mono, 2 for stereo |
| `data` | The samples as bytes. The channels of a frame stand side by side, the left one first. |

| `sample_size` | Type | Range | Silence |
| ---: | --- | --- | --- |
| 8 | `u8` | 0 to 255 | 128 |
| 16 | `s16` | -32768 to 32767 | 0 |
| 32 | `float32` | -1 to 1 | 0 |

`load_wave_samples(wave)` gives a list of `float32` for all three sizes, for example to draw
the wave. Free the list with `array_free`.

## Load a file

`load_wave`, `load_wave_from_memory` and `load_sound` read the same files. MP3 files give
`float32` samples, all others samples with 16 bits.

| File | What is read |
| --- | --- |
| WAV | PCM with 8, 16, 24 or 32 bits, float with 32 or 64 bits, A-law, mu-law, MS ADPCM and IMA ADPCM, with up to 256 channels |
| QOA | Files that say how long they are, with up to 8 channels |
| FLAC | 4 to 24 bits, with up to 8 channels |
| MP3 | MPEG 1, 2 and 2.5, layers I to III, with a fixed or a changing bit rate |
| OGG | The first Vorbis sound in the file. Opus and other sounds in an OGG file give an error that names them. |

- The first bytes decide the format, so a FLAC file named `voice.wav` loads. If they are
  unknown, the ending of the name or `file_type` decides. `".wav"` and `"wav"` both work.
  Many MP3 files have no such first bytes, so an MP3 file needs the right name.
- A wave can have up to 2 GiB of samples.
- Files go through the [file callbacks](files.md#callbacks), so sounds can come from a package.

### Damaged and cut files

If the damage can be found, you get an error and no wave. That depends on the format:

| File | What is found |
| --- | --- |
| WAV and QOA | Sizes that do not fit together. There are no checksums, so a wrong sample or a wrong rate can stay unnoticed. |
| FLAC | A wrong bit in the sound, because each block has a checksum. The start of the file has none, so a wrong rate can stay unnoticed. |
| OGG | A wrong bit in the sound, because each page has a checksum. If it is in one of the last two pages, you get the sound before that page instead of an error. The same can happen in a file with several sounds, one behind the other. |
| MP3 | Very little. The damaged part can sound wrong or be missing. |

A cut file is an error too, except for MP3 and OGG. There you get the whole blocks or pages
before the cut. A short OGG file often has all its sound in one page. If a single byte of that
page is missing, nothing is left, and you get an error.

A WAV, QOA or FLAC file must also end where it says. Only zeros or a whole tag with the title
(ID3v1, APE or both) may follow. One cut stays unnoticed. If a FLAC file does not say how long
it is and ends exactly between two blocks, you get the blocks that are there.

### Unusual WAV files

Some programs write WAV files that break the rules a little. These load:

| WAV file | What you get |
| --- | --- |
| The size of the file is 0 or at least 0x7FFF0000, because the program did not know it yet | The whole file is read |
| The size of the samples is at least 0x7FFF0000 for the same reason | The samples up to the end of the file |
| The size of the file is up to 8 bytes too large, as in the `sound.wav` of raylib's examples | The samples |
| Unknown chunks before or after the samples | The samples |
| No filler byte after a chunk with an odd size | The samples |
| Up to 7 bytes, zeros or a tag behind the last chunk | The samples |
| A few bytes behind the last frame, too few for another one | The whole frames |
| A last ADPCM block that is shorter than the others | The frames in it |

Any other size that does not fit is an error. So are other bytes behind the samples, and a
frame size that does not match the channels and the bits. If the size of the samples is too
small and only zeros follow, the file loads without these zeros, because they look like filler.

## Make a wave

Fill an array and describe it. This wave borrows the samples from the array, so there is
nothing to free.

```jai
#import "Math";
#import "mrknlib";

main :: () {
    RATE :: 44100;
    samples: [RATE / 2] s16;
    for * samples it.* = cast(s16) (8000 * sin(TAU * 440 * it_index / RATE));

    beep := Wave.{
        frame_count = samples.count,
        sample_rate = RATE,
        sample_size = 16,
        channels = 1,
        data = .{size_of(type_of(samples)), xx samples.data}
    };
    export_wave(beep, "beep.wav");
}
```

`wave_crop` and `wave_format` replace the samples, so they refuse a wave that borrows them.
Give them a `wave_copy(beep)`.

## Change a wave

`wave_crop(*wave, init_frame, final_frame)` keeps the frames from `init_frame` up to the one
before `final_frame`.

`wave_format(*wave, sample_rate, sample_size, channels)` converts the samples. If one of the
two calls fails, the wave stays as it was.

- **Fewer bits** cut off what does not fit. Values of a `float32` outside of -1 to 1 become the
  nearest end.
- **One channel** gets the average of all channels.
- **More channels** from one get a copy each. Other changes, such as 6 channels to 2, share the
  sound by the usual places of the speakers. They work for up to 8 channels.
- **Another rate** keeps the pitch and the length in seconds. A lower rate cannot hold high
  tones, as the next section shows.

### Tones near the limit

A rate can hold tones up to half of its number. At 8000 Hz this limit is 4000 Hz. A filter
takes out what lies above, but it needs some room around the limit:

| Tone | At 8000 Hz | What remains |
| --- | --- | --- |
| Up to nine tenths of the limit | Up to 3600 Hz | The tone as it was |
| Around the limit | 3600 to 4400 Hz | A weaker tone. From above the limit it comes back as a false tone below it. |
| From 1.1 times the limit | From 4400 Hz | Less than a thousandth |

For example, a tone of 4100 Hz leaves a quarter of its strength as a false tone of 3900 Hz.

## Play a wave

`load_sound_from_wave(wave)` copies the samples into a sound. You can unload the wave right
after it. A sound can have up to 8 channels.

`update_sound(sound, data, frame_count)` puts new samples into a sound that is there already,
for example for a sound that your program computes. It stops the sound. Its length stays, and
frames after `frame_count` keep their old samples. More frames than `sound.frame_count` are an
error.

`data` needs `float32` samples with the channels and the rate in `sound.stream`. This makes
noise with Jai's `Random` module:

```jai
count := cast(s64) sound.frame_count * sound.stream.channels;
samples := NewArray(count, float32);
defer array_free(samples);
for * samples it.* = 0.2 * (random_get_zero_to_one() * 2 - 1);
update_sound(sound, .{count * size_of(float32), xx samples.data}, sound.frame_count);
play_sound(sound);
```

Aliases of the sound play the new samples from their next start.

## Save a wave

`export_wave` takes the format from the ending of the file name.

| Ending | What it writes |
| --- | --- |
| `.wav` | The samples as they are, with 8 or 16 bits or as `float32` |
| `.qoa` | About a fifth of the size, with a small loss. It needs 16 bits and up to 8 channels. |
| `.raw` | Only the bytes of the samples. The file does not say what they mean. |

`export_wave_as_code(wave, "beep.jai")` writes a file that builds the wave into your program.
The constant has the name of the file in capitals and ends in `_WAVE`:

```jai
#load "beep.jai";

beep := load_sound_from_wave(BEEP_WAVE);
```

It borrows its samples from the program. The file imports `mrknlib` itself.

## Differences from raylib

- raylib plays the good part of a damaged or cut file. Here such a file is an error
  [if the damage can be found](#damaged-and-cut-files). The same goes for a file with a wrong
  length or other bytes behind its end, and for a FLAC file that changes its channels or bits in
  the middle.
- Cut MP3 and OGG files play up to the cut, as in raylib. But raylib also reads the cut page of
  an OGG file, and here you only get the whole pages.
- raylib reads OGG files with six channels wrongly and refuses those of very old encoders. Both
  load here.
- An MP3 file with an APE tag loses its last part in raylib.
- raylib leaves out FLAC unless you build it with its switch.
- raylib also reads the rare WAV relatives RIFX, RF64, W64 and AIFF.
- When a lower rate cannot hold a tone, raylib only weakens it, and the rest comes back as a
  false tone. Here that only happens [near the limit](#tones-near-the-limit).
- [Converting four minutes of 32-bit stereo](../../verification/scenarios/waves.md#timing-wave-format)
  from 48,000 to 44,100 Hz took 0.3 to 0.4 seconds with `-o`, 2.70 seconds in the default build and
  0.23 seconds in raylib 6.2 on the same computer.
- For 16-bit waves with 3, 5, 6 or 7 channels, raylib turns negative values into loud noise
  when it makes one channel of them. Here you get the average.
- raylib turns every sound into stereo with the rate of the device. Here `sound.stream` keeps
  the rate and the channels of the file, and `update_sound` uses them.
- `UpdateSound` also changes aliases that are playing.
- `ExportWaveAsCode` writes a C header.

[Sound](README.md#sound) ·
[Wave scenario](../../verification/scenarios/waves.md)
