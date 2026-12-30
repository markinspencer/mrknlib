# Music

A sound lies in memory with all its samples. Music is for long pieces: the library decodes a short
part, plays it, and decodes the next one. This page shows how to play, loop and seek music. The
[sound section](README.md#sound) explains sounds and how to open the output.

## A music player

Start this program with the path of a music file, for example `player.exe song.ogg`.

```jai
#import "Basic";
#import "mrknlib";

BAR :: Rectangle.{20, 110, 600, 24};

main :: () {
    arguments := get_command_line_arguments();
    if arguments.count < 2 {
        print("Start the player with the path of a music file.\n");
        exit(1);
    }
    if !init_window(640, 200, "SPACE pauses, ENTER starts again, L loops, a click on the bar seeks") exit(1);
    defer close_window();
    if !init_audio_device() exit(1);
    defer close_audio_device();
    music, error := load_music_stream(arguments[1]);
    if error exit(1);
    set_target_fps(60);

    volume: float32 = 0.5;
    length := get_music_time_length(music);
    play_music_stream(music);

    while !window_should_close() {
        update_music_stream(music);

        if is_key_pressed(.SPACE) {
            if is_music_stream_playing(music) pause_music_stream(music);
            else play_music_stream(music);
        }
        if is_key_pressed(.ENTER) {
            stop_music_stream(music);
            play_music_stream(music);
        }
        if is_key_pressed(.L) music.looping = !music.looping;

        mouse := get_mouse_position();
        if is_mouse_button_pressed(.LEFT) && check_collision_point_rec(mouse, BAR) {
            seek_music_stream(music, length * (mouse.x - BAR.x) / BAR.width);
        }
        volume = clamp(volume + 0.05 * get_mouse_wheel_move(), 0, 1);
        set_music_volume(music, volume);

        played := get_music_time_played(music);
        begin_drawing();
        clear_background(RAYWHITE);
        draw_text(tprint("% of % seconds", cast(int) played, cast(int) length), 20, 30, 30, DARKGRAY);
        draw_text(ifx music.looping then "Loops" else "Plays once", 20, 70, 20, GRAY);
        draw_rectangle(BAR, LIGHTGRAY);
        draw_rectangle(.{BAR.x, BAR.y, BAR.width * played / length, BAR.height}, MAROON);
        draw_text("The mouse wheel changes the volume", 20, 160, 10, GRAY);
        end_drawing();
        reset_temporary_storage();
    }
}
```

| raylib | Jai |
| --- | --- |
| `LoadMusicStream`, `UnloadMusicStream` | `music, error := load_music_stream(file_name)`, `unload_music_stream(music)` |
| `LoadMusicStreamFromMemory` | `music, error := load_music_stream_from_memory(file_type, data)` |
| `IsMusicValid` | `is_music_valid(music)` |
| `UpdateMusicStream` | `update_music_stream(music)` |
| `PlayMusicStream`, `StopMusicStream` | `play_music_stream(music)`, `stop_music_stream(music)` |
| `PauseMusicStream`, `ResumeMusicStream` | `pause_music_stream(music)`, `resume_music_stream(music)` |
| `IsMusicStreamPlaying` | `is_music_stream_playing(music)` |
| `SeekMusicStream` | `seek_music_stream(music, position)`, in seconds |
| `GetMusicTimeLength`, `GetMusicTimePlayed` | `get_music_time_length(music)`, `get_music_time_played(music)`, in seconds |
| `SetMusicVolume`, `SetMusicPitch`, `SetMusicPan` | `set_music_volume(music, volume)`, `set_music_pitch(music, pitch)`, `set_music_pan(music, pan)` |

The calls that change something return `ok, error`. Volume, pitch, pan and pause
[work as for a sound](audio-streams.md#pause-pitch-and-pan). To change the sound with
[your own code](audio-streams.md#change-a-sound-with-your-own-code), attach a processor to `music.stream`.
Use `music.stream` for nothing else. After `stop_audio_stream(music.stream)` the time played is wrong, and
after `unload_audio_stream(music.stream)` the file stays in memory until `close_audio_device`.

## Update it in every pass

`update_music_stream` decodes the next part when one of the two buffers is free. Call it once in
every pass of your loop. Most calls find nothing to do.

On an output with 48000 Hz a buffer holds 12,800 frames of the music. How long both last depends on the
rate of the file:

| Rate of the file | Both buffers |
| ---: | ---: |
| 48000 Hz | 0.53 seconds |
| 44100 Hz | 0.58 seconds |
| 22050 Hz | 1.16 seconds |

At pitch 2 they last half as long. If your program is away for longer, for example while it loads a
level, you hear silence. The next call goes on exactly where the music stopped, and nothing is left
out. For longer breaks call `set_audio_stream_buffer_size_default(frames)` before you load the music.

Play first, then update. After loading and after `stop_music_stream` the buffers are empty, and the
first update after `play_music_stream` fills both. While the music plays, `play_music_stream` changes
nothing. After a pause it goes on, like `resume_music_stream`. To hear the music from the start again,
stop it first and then play it.

## Loop or play once

`looping` is a field of your `Music`, and it is true after loading. The end and the start follow each
other without a gap. The next `update_music_stream` reads the field, so you can change it at any time.

With `music.looping = false` the music plays to its last sample. Then
`is_music_stream_playing` becomes false, the time goes back to 0, and `play_music_stream` starts again.
Set it before the first update if the music must play exactly once.

The buffers can already hold the end when you change the field. Then a change to `false` comes too
late, and you hear another pass, or several of a very short song. After a change to `true` a short
silence can stay before the next pass. So change it well before the end, and leave some time beyond
[both buffers](#update-it-in-every-pass), because the mixer reads a little ahead. For a file with
44100 Hz, 0.6 seconds of music are a useful margin.

If you hand `Music` to a procedure, it gets a copy. All copies play the same music, but each has its
own `looping`. What counts is the copy you give to `update_music_stream`.

## Time and seeking

`get_music_time_played` tells what was heard, not what was decoded. It also counts right across a
loop, with another pitch and after a pause. At pitch 2 it runs twice as fast.

`seek_music_stream(music, 12.5)` goes to the exact sample in every format except XM and MOD. The time
follows at once, whether the music plays, is paused or stopped. After a stop, `play_music_stream` starts
at the new place. Times below 0 or behind the end return an error and change nothing. A jump to the end
is allowed: looping music starts again, other music ends.

## Which files play

| File | Seek | Memory for an hour, about |
| --- | --- | ---: |
| OGG with Vorbis, 160 kbit/s | Yes | 72 MB |
| MP3, 192 kbit/s | Yes | 86 MB |
| QOA | Yes | 125 MB |
| FLAC | Yes | 400 MB |
| WAV, 16 bits | Yes | 635 MB |
| XM and MOD | No | A few MB, they hold notes |

The memory is the size of the file, because the whole file is loaded, but not its decoded samples. For
stereo with 44100 Hz these would need 1.3 GB as a sound. Each music adds about 0.3 MB for its buffers.

Files can have up to 8 channels, and WAV files up to 384,000 Hz. From more than two channels you hear
stereo. The library recognizes a file by its first bytes and uses the extension only if they say nothing.

The bytes for `load_music_stream_from_memory(".ogg", data)` stay yours. The library reads them while
the music plays, so free them after `unload_music_stream` or `close_audio_device`. `load_music_stream`
also asks your [file callback](files.md), if you set one.

`close_audio_device` unloads all music. Unload a music yourself when you load the next one.

## XM and MOD files

These files hold samples and the notes to play them, like a sheet of music. The players know the
effects that raylib knows.

- They cannot seek. `stop_music_stream` goes back to the start.
- Looping music goes back to the place that the song names, which is not always its start. The time
  goes back to the time of that place.
- The length is the time until the song comes back to a place it has played.
- A song that never ends, because a loop in it never stops, returns an error when you load it.
- XM files must have version 1.04 and at most 128 channels, MOD files at most 32.
- XM plays with the rate of the output, MOD with 48000 Hz. `load_sound` and `load_wave` do not read
  them.

## Damaged files

`load_music_stream` finds what is wrong at the start of a file. Damage in the middle only shows when
the music gets there. It then ends, also with `looping`, and that one `update_music_stream` returns a
reason such as `The music is damaged after 12.3 seconds and ends there.` What the formats notice
[differs a lot](waves.md#damaged-and-cut-files). MP3 notices very little.

## How long an update takes

Longest time to decode one buffer of 12,800 frames, for stereo files. It happens every quarter of a
second, and the first call after a start or a jump fills two buffers.

| File | Built with `-o` | Without `-o` |
| --- | ---: | ---: |
| WAV | 0.01 ms | 0.1 ms |
| MOD, 4 channels | 0.1 ms | 1.1 ms |
| QOA | 0.1 ms | 1.8 ms |
| XM, 11 channels | 0.2 ms | 1.2 ms |
| FLAC | 0.2 ms | 3.3 ms |
| MP3 | 0.3 ms | 3.8 ms |
| OGG | 0.3 ms | 4.8 ms |
| XM, 32 channels that all play | 0.9 ms | 4.9 ms |

A frame at 60 frames per second has 16.7 ms. If several music files play in a program without `-o`,
smaller buffers spread the work over more frames.

## Differences from raylib

- `Music` has no `ctxType` and `ctxData`. If your program needs the kind of file later, keep the
  ending of its name, or the `file_type` you gave to `load_music_stream_from_memory`.
- raylib plays centered music at [0.69 of its volume](audio-streams.md#differences-from-raylib).
- `PlayMusicStream` throws the buffers away and sets the time to 0. A second call, also after a pause,
  leaves out the music that they still held. Here nothing is left out.
- `SeekMusicStream` stays silent when XM and MOD do not seek. In QOA files it goes to the
  start of a block with 5120 frames.
- `GetMusicTimePlayed` counts the decoded buffers of an XM file, so its time jumps and runs about
  half a second ahead.
- raylib's lengths of XM and MOD files are too short. For XM it leaves out a fraction of a sample for
  each step of the song, up to a tenth of a second for each minute. A MOD file ends at the start of its
  last row. Without `looping` you do not hear this last part in raylib.
- `LoadMusicStream` never returns for a MOD file whose last pattern ends with a jump or a break.
- raylib starts an XM file with the rest of the row where its measuring ended, so the first
  note comes a moment later, and the first notes can have another volume or side.
- Three things sound wrong in raylib and right here: loops in XM samples that run forwards and
  backwards, the MOD effect 9 that starts inside a sample, and the loops of stereo XM samples with 16
  bits.
- raylib plays a cut XM file as far as it goes. Here it is an error.
- A MOD file sounds about a fifth of a semitone low, as in raylib, whose player rounds its clock.
- Wrong calls return an error. raylib writes a warning or stays silent.

[Sound](README.md#sound) ·
[Streams and effects](audio-streams.md) ·
[Waves](waves.md) ·
[Scenario](../../verification/scenarios/music.md)
