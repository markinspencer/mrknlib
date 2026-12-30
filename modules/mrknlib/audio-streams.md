# Sounds, streams and effects

This page shows how to pause a sound, change its pitch and its side, play samples that your
program computes, and change what is heard with your own code. The [sound section](README.md#sound)
explains how to load and play a sound. Long pieces are [music](music.md), which knows the same settings.

## Pause, pitch and pan

The space key pauses this sound. The mouse makes it higher or lower and moves it to a side.

```jai
#import "Basic";
#import "mrknlib";

main :: () {
    if !init_window(640, 200, "SPACE pauses, the mouse changes pitch and side") exit(1);
    defer close_window();
    if !init_audio_device() exit(1);
    defer close_audio_device();
    sound, error := load_sound("assets/ping.wav");
    if error exit(1);

    paused := false;
    play_sound(sound);
    while !window_should_close() {
        if is_key_pressed(.SPACE) {
            paused = !paused;
            if paused pause_sound(sound);
            else resume_sound(sound);
        }
        set_sound_pitch(sound, 0.5 + 1.5 * get_mouse_y() / get_screen_height());
        set_sound_pan(sound, 2.0 * get_mouse_x() / get_screen_width() - 1);
        if !paused && !is_sound_playing(sound) play_sound(sound);
        begin_drawing();
        clear_background(RAYWHITE);
        end_drawing();
    }
}
```

| raylib | Jai |
| --- | --- |
| `PauseSound`, `ResumeSound` | `pause_sound(sound)`, `resume_sound(sound)` |
| `SetSoundPitch` | `set_sound_pitch(sound, pitch)` |
| `SetSoundPan` | `set_sound_pan(sound, pan)` |

Each call returns `ok, error`. It fails if the sound is not loaded or the number is wrong.

- **Pause** keeps the place in the sound. `is_sound_playing` is false until `resume_sound`.
  `play_sound` starts a paused sound from the beginning, and `stop_sound` ends it. Other sounds
  play on. To avoid a click, a pause fades out over 256 frames, about five thousandths of a
  second, and `resume_sound` fades in. No part of the sound is lost.
- **Pitch** 1 is the recorded sound. 2 is an octave higher and takes half the time, 0.5 an octave
  lower and twice the time. It can be any number above 0 up to 1000. A tone that gets
  [too high for the output](#tones-that-get-too-high) falls silent.
- **Pan** goes from -1 for left to 1 for right, and 0 is the middle. Numbers beyond that count as
  the nearest end. The side you move to keeps its volume, the other side gets quieter.

Pitch and pan stay with the sound for later plays, like its volume. An alias has its own.

## Play samples you compute

An audio stream plays samples as your program makes them. This one is a tone that follows the
mouse:

```jai
#import "Basic";
#import "Math";
#import "mrknlib";

RATE :: 48000;

main :: () {
    if !init_window(640, 200, "Move the mouse to change the tone") exit(1);
    defer close_window();
    if !init_audio_device() exit(1);
    defer close_audio_device();

    samples: [4096] float32;
    set_audio_stream_buffer_size_default(samples.count);
    stream, error := load_audio_stream(RATE, 32, 1);
    if error exit(1);
    play_audio_stream(stream);

    turn: float32;
    while !window_should_close() {
        frequency := cast(float32) (220 + get_mouse_x());
        while is_audio_stream_processed(stream) {
            for * samples {
                it.* = 0.3 * sin(TAU * turn);
                turn += frequency / RATE;
                if turn >= 1 turn -= 1;
            }
            update_audio_stream(stream, .{size_of(type_of(samples)), xx samples.data}, samples.count);
        }

        begin_drawing();
        clear_background(RAYWHITE);
        draw_text(tprint("% Hz", frequency), 20, 80, 40, DARKGRAY);
        end_drawing();
        reset_temporary_storage();
    }
}
```

A stream has two buffers. While one plays, you fill the other. `is_audio_stream_processed` is true
as long as one is free, and `update_audio_stream` fills it. Three rules keep it going:

1. **Play first, then fill.** `play_audio_stream` starts with empty buffers, as in raylib.
2. **Fill whole buffers.** After a shorter block you hear silence up to the end of the buffer. A
   longer one is an error.
3. **Come back in time.** If both buffers run out, for example while a level loads, you hear a gap.
   The next `update_audio_stream` goes on.

`set_audio_stream_buffer_size_default(frames)` sets the size for the streams you load after it.
Small buffers react faster and large ones forgive a slow loop. The two buffers of 4096 frames
above last 0.17 seconds. Without this call a buffer holds 12,800 frames for an output with 48000 Hz,
which is about a quarter of a second. A buffer is never smaller than the part that the output asks
for at once, usually 10 to 25 milliseconds.

`load_audio_stream(sample_rate, sample_size, channels)` takes any rate and one or two channels:

| `sample_size` | Type | Silence |
| ---: | --- | --- |
| 8 | `u8` | 128 |
| 16 | `s16` | 0 |
| 32 | `float32` from -1 to 1 | 0 |

With two channels the samples alternate between left and right, and a frame is one pair.

| raylib | Jai |
| --- | --- |
| `LoadAudioStream`, `UnloadAudioStream` | `stream, error := load_audio_stream(sample_rate, sample_size, channels)`, `unload_audio_stream(stream)` |
| `IsAudioStreamValid` | `is_audio_stream_valid(stream)` |
| `UpdateAudioStream` | `update_audio_stream(stream, data, frame_count)`, where `data` is a list of bytes |
| `IsAudioStreamProcessed` | `is_audio_stream_processed(stream)` |
| `PlayAudioStream`, `StopAudioStream` | `play_audio_stream(stream)`, `stop_audio_stream(stream)` |
| `PauseAudioStream`, `ResumeAudioStream` | `pause_audio_stream(stream)`, `resume_audio_stream(stream)` |
| `IsAudioStreamPlaying` | `is_audio_stream_playing(stream)` |
| `SetAudioStreamVolume` | `set_audio_stream_volume(stream, volume)` |
| `SetAudioStreamPitch`, `SetAudioStreamPan` | `set_audio_stream_pitch(stream, pitch)`, `set_audio_stream_pan(stream, pan)` |
| `SetAudioStreamCallback` | `set_audio_stream_callback(stream, callback, user_data)`, see [below](#let-the-sound-ask-for-samples) |
| `SetAudioStreamBufferSizeDefault` | `set_audio_stream_buffer_size_default(size)` |

`stop_audio_stream` throws away what the buffers still hold. It also ends a paused stream. After that
`resume_audio_stream` does nothing, and only `play_audio_stream` starts the stream again. A stream
plays until you stop it, also if there is nothing to hear.

## Let the sound ask for samples

With a callback you fill no buffers. The sound calls your procedure when it needs the next frames,
a few hundredths of a second before you hear them, and a slow loop makes no gap.

```jai
#import "Basic";
#import "Math";
#import "mrknlib";

RATE :: 48000;

Tone :: struct {
    frequency: float32 = 440;
    turn: float32;
}

fill_with_tone :: (buffer_data: *void, frames: u32, user_data: *void) {
    samples := cast(*float32) buffer_data;
    tone := cast(*Tone) user_data;
    step := tone.frequency / RATE;
    for 0..cast(s64) frames - 1 {
        samples[it] = 0.3 * sin(TAU * tone.turn);
        tone.turn += step;
        if tone.turn >= 1 tone.turn -= 1;
    }
}

main :: () {
    if !init_window(640, 200, "Move the mouse to change the tone") exit(1);
    defer close_window();
    tone: Tone;
    if !init_audio_device() exit(1);
    defer close_audio_device();

    stream, error := load_audio_stream(RATE, 32, 1);
    if error exit(1);
    set_audio_stream_callback(stream, fill_with_tone, *tone);
    play_audio_stream(stream);

    while !window_should_close() {
        tone.frequency = xx (220 + get_mouse_x());
        begin_drawing();
        clear_background(RAYWHITE);
        end_drawing();
    }
}
```

`buffer_data` has room for `frames` frames in the format of the stream. The number of frames changes
from call to call. `user_data` is the pointer you gave to `set_audio_stream_callback`. You can leave
it out. `set_audio_stream_callback(stream, null)` takes the callback away.

### What a callback may do

Your callback runs on another thread, at the same time as your program. If it is late, everybody
hears a gap.

**It may** compute, read and write its buffer and the data behind `user_data`, and use the temporary
storage, for example with `tprint`. That storage belongs to the callback and is only good until the
callback returns.

**It should not** do anything that can take long: read or write files, `print`, wait for the program,
or ask for a lot of memory.

**It must not** use the sounds, the window or the files of mrknlib, not even with `play_sound` or
`is_sound_valid`. Leave a note in your data instead, and let the main loop act on it. The calls that
would wait for the callback itself do nothing there and report an error: unloading,
`set_audio_stream_callback`, the `detach` calls and `close_audio_device`.

**Share data with care.** A single number, such as `tone.frequency` above, always arrives whole. If
several values belong together, the callback can see the first one new and the second one still old.
Take the callback away, change them, and set it again.

**Free it safely.** When `set_audio_stream_callback`, a `detach` call, `unload_audio_stream`,
`unload_sound` or `close_audio_device` returns, the old callback has ended and does not run again.
You can free its data right after. If the callback is running, the call waits for the end of that
one run. `stop_audio_stream` and `pause_audio_stream` do not wait for the callback, so it can still be
running when they return. In the example `tone` stands before `init_audio_device`, so it is still
there when the output closes.

## Change a sound with your own code

A processor gets the samples of one sound or stream before they are mixed, and changes them. This one
takes away the high tones, as if the sound came through a wall:

```jai
#import "Basic";
#import "mrknlib";

Muffle :: struct {
    left, right: float32;
}

muffle :: (buffer_data: *void, frames: u32, user_data: *void) {
    samples := cast(*float32) buffer_data;
    last := cast(*Muffle) user_data;
    for 0..cast(s64) frames - 1 {
        last.left += 0.05 * (samples[it * 2] - last.left);
        last.right += 0.05 * (samples[it * 2 + 1] - last.right);
        samples[it * 2] = last.left;
        samples[it * 2 + 1] = last.right;
    }
}

main :: () {
    if !init_window(640, 200, "Hold SPACE to put the sound behind a wall") exit(1);
    defer close_window();
    last: Muffle;
    if !init_audio_device() exit(1);
    defer close_audio_device();
    sound, error := load_sound("assets/ping.wav");
    if error exit(1);

    while !window_should_close() {
        if !is_sound_playing(sound) play_sound(sound);
        if is_key_pressed(.SPACE) attach_audio_stream_processor(sound.stream, muffle, *last);
        if is_key_released(.SPACE) detach_audio_stream_processor(sound.stream, muffle);
        begin_drawing();
        clear_background(RAYWHITE);
        end_drawing();
    }
}
```

A processor always gets two `float32` samples for each frame, left and right, also for a sound with
one channel. What it writes is heard. The [rules for callbacks](#what-a-callback-may-do) hold here
too.

| raylib | Jai |
| --- | --- |
| `AttachAudioStreamProcessor`, `DetachAudioStreamProcessor` | `attach_audio_stream_processor(stream, processor)`, `detach_audio_stream_processor(stream, processor)` |
| `AttachAudioMixedProcessor`, `DetachAudioMixedProcessor` | `attach_audio_mixed_processor(processor)`, `detach_audio_mixed_processor(processor)` |

Both `attach` calls take `user_data` as another parameter. Several processors run in the order in
which you attached them. If one is attached twice, it runs twice, and `detach` takes both away.
A new processor starts with the next block at the latest.

An effect that starts or stops at full strength can click, because the samples jump. If you hear that,
leave the processor attached and move its strength in small steps, from 0 up or back to 0.

- **A stream processor** runs after the pitch and before the volume and the pan.
- **A mixed processor** gets the sum of all sounds, for example to record it, to show its volume or to
  add an echo to everything. It also runs while nothing plays. The master volume comes after it.

If you write the sum into a file, you need the rate of the output. raylib has no call for it, and neither
has this library. Ask SDL after `init_audio_device`:

```jai
SDL :: #import "Extensions/SDL3";

output: SDL.SDL_AudioSpec;
SDL.SDL_GetAudioDeviceFormat(SDL.SDL_AUDIO_DEVICE_DEFAULT_PLAYBACK, *output, null);
wave := Wave.{sample_rate = xx output.freq, sample_size = 32, channels = 2};
```

The rate can change [when the output changes](#when-the-output-changes).

## When it gets too loud

All sounds are added up. The output can only play samples from -1 to 1, so what goes beyond is cut
off, and that sounds harsh. raylib does the same. Lower the volume of the sounds or the master volume
if many play at once. Inside a mixed processor the sum may go beyond 1, and lowering it there
also helps.

## How many sounds can play

At 44,100 Hz the mixer has 11.61 ms to deliver 512 frames. At 48,000 Hz it has 10.67 ms.
These [times](../../verification/scenarios/audio-streams.md#speed) are milliseconds per block on one
processor core during playback. Leave room for slower blocks, especially when many sounds start at once.

| Sounds | File Hz | Output Hz | Pitch | With `-o` | Default build | raylib 6.2 |
| --- | ---: | ---: | ---: | ---: | ---: | ---: |
| 64 stereo | 44,100 | 44,100 | 1 | 0.034 | 0.30 | 0.240 |
| 64 mono | 22,050 | 44,100 | 1 | 0.260 | 6.58 | 0.243 |
| 64 stereo | 22,050 | 44,100 | 1 | 0.366 | 7.33 | 0.242 |
| 64 mono | 44,100 | 48,000 | 1 | 0.290 | 6.61 | 0.240 |
| 64 stereo | 44,100 | 48,000 | 1 | 0.452 | 7.45 | 0.241 |
| 64 mono | 48,000 | 44,100 | 1 | 0.317 | 7.35 | 0.240 |
| 64 stereo | 48,000 | 44,100 | 1 | 0.517 | 8.35 | 0.240 |
| 64 mono | 40,000 | 44,100 | 1 | 0.661 | 6.60 | 0.240 |
| 64 stereo | 40,000 | 44,100 | 1 | 0.739 | 7.43 | 0.241 |
| 64 mono | 44,100 | 44,100 | 1.5 | 0.547 | 8.38 | 0.585 |
| 64 stereo | 44,100 | 44,100 | 1.5 | 0.820 | 9.66 | 0.584 |
| 400 stereo | 44,100 | 44,100 | 1.5 | 5.314 | 60.68 | 3.670 |

At pitch 1, a sound that matches the output rate needs no filter. At half the rate, every other
frame already has the right sample. With `-o`, the mixer also knows the weights for every position
it visits between 44,100 and 48,000 Hz in either direction. Other rates can take longer.
raylib changes the rate of a file once, while it loads. In an independent check with `-o`,
mixing 64 stereo sounds took 2.9 times as long as raylib from 22,050 to 48,000 Hz and
3.1 times as long from 40,000 to 44,100 Hz.

Build with `-o` for the fastest mixing. In a build program of your own, use
`set_optimization(*options, .OPTIMIZED)` after `options := get_build_options()`. `.VERY_OPTIMIZED` also
uses vectors. Builds such as `-od`, `-O2` and `.OPTIMIZED_SMALL` use the slower scalar filter, and so does
the default build. If such a program plays dozens of sounds, save them with 48000 Hz or
[convert them once](waves.md#change-a-wave) with `wave_format`. If the computer cannot keep up,
the sound gets gaps. Your calls and `close_audio_device` still return quickly.

## Tones that get too high

An output with 48000 Hz can hold tones up to 24000 Hz, half of its rate. A higher pitch can lift a tone
beyond this limit. It would come back as a false tone, so a filter takes it out. The filter needs some
room around the limit, as [in a wave](waves.md#tones-near-the-limit):

- **Up to eight times as fast**, tones up to nine tenths of the limit stay as they were, and those
  from 1.1 times the limit are silent.
- **Faster than that**, the room is a 140th of the file's rate on each side of the limit, at any pitch.

"Eight times as fast" counts the frames of the file for each frame of the output. For an output with
48000 Hz that is pitch 8 with a file of 48000 Hz, or pitch 2 with a file of 192000 Hz.

For example, pitch 16 lifts a tone of 1500 Hz in a file with 48000 Hz to the limit:

| Tone in the file | What you hear at pitch 16 |
| --- | --- |
| Up to 1150 Hz | The tone, 16 times as high |
| 1150 to 1850 Hz | A weaker tone. From 1500 Hz it is a false one, and at 1700 Hz it has a 30th of its strength. |
| From 1850 Hz | Nothing |

## When the output changes

If Windows switches to other speakers or headphones, the sounds play on there, with the right pitch
also if the new output has another rate. An output with one channel gets the average of both
sides. With more than two, only the two front speakers play. While there is no output at all, everything
goes on without being heard.

## Differences from raylib

- raylib plays a centered sound at 0.69 of its volume. Here it keeps its full volume, and so does the
  side to which you pan. To get raylib's volume, multiply by 0.6875.
- For the same reason a mixed processor hears a centered sound 1.45 times as loud as in raylib.
- `PauseSound` cuts the sound off at once, which can click. `StopSound` and `StopAudioStream` do nothing
  to a paused sound or stream. Here they end it.
- `update_sound` takes samples with the rate and the channels of the file, and aliases that are playing
  go on with the old ones. The [wave guide](waves.md#differences-from-raylib) has more about this.
- raylib changes the rate with a simple filter. High tones get weaker, and false tones appear. A sound
  with 44100 Hz on an output with 48000 Hz loses a sixth of its strength at 10000 Hz there, and
  nothing here. In return the filter here [takes longer](#how-many-sounds-can-play).
- raylib plays every sound one frame late. If you play a sound again, it starts with the last frame of
  the time before.
- The middle of 8-bit samples is 128. raylib makes a small constant offset of it, and it fills the rest
  of a short block with 0, which clicks.
- raylib's callbacks have no `user_data`.
- Wrong calls return an error. raylib writes a warning or stays silent.

[Sound](README.md#sound) ·
[Waves](waves.md) ·
[Scenario](../../verification/scenarios/audio-streams.md)
