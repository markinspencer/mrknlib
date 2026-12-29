# The interface for audio

[Plan for R5, R7 and R8](Release-5-8.md) · [Sound in the module guide](../../modules/mrknlib/README.md#sound) · [Feature tracker](Parity/Audio.md)

This note lists the calls that R7 adds. The sound calls of today stay as they are. Names, order of parameters and results are raylib's.

## Types

```jai
Wave :: struct {
    frame_count: u32;
    sample_rate: u32;
    sample_size: u32;
    channels: u32;
    data: [] u8;
    allocator: Allocator;
}

Music :: struct {
    stream: AudioStream;
    frame_count: u32;
    looping: bool;
}

AudioCallback :: #type (buffer_data: *void, frames: u32, user_data: *void);
```

`AudioStream` and `Sound` keep their fields. `Wave` remembers its allocator, as `Image` does. raylib's `ctxType` and `ctxData` stay inside the library.

## Rules

1. **Without a device.** Waves need no open device. Everything that plays does and returns a reason without one.
2. **Who owns what.** Free a wave with `unload_wave`, samples with `array_free`, a music with `unload_music_stream` and a stream with `unload_audio_stream`.
   `close_audio_device` stops and frees everything that plays. A wave given to `load_sound_from_wave` is copied. The bytes given to
   `load_music_stream_from_memory` are borrowed until `unload_music_stream`, as in raylib.
3. **Music needs `update_music_stream`** in every pass of the loop, as in raylib. It decodes the next part of the file. `music.looping` is a field of the
   program's copy and starts at true. The next `update_music_stream` reads it.
4. **Pause** keeps the position, `stop` goes back to the start. `is_sound_playing` is false during a pause. Pausing one sound leaves all others alone.
5. **Pitch** 1 is the recorded speed. 2 plays twice as fast and an octave higher.
6. **Pan** goes from -1 for left to 1 for right. Values outside use the nearest end. A sound in the middle keeps the volume it has today. Toward one side, that side keeps its
   volume and the other gets quieter along raylib's curve. With `x` from 0 to 1 as raylib's level of a side, its gain is `x * (3 - x*x) / 1.375`, at most 1. raylib makes every
   centered sound quieter by about a third, mrknlib does not.
7. **Callbacks run on the audio thread.** They must be fast, and they may only call Jai code that is safe there. The guide says what that means. When
   `set_audio_stream_callback` with another callback or `null`, a `detach` call, an unload or `close_audio_device` returns, the old callback does not run any more, and its
   `user_data` can be freed. A callback itself may not call these.
8. **Processors** get stereo samples as `float32`, two for each frame, and change them in place. Several run in the order in which they were attached. Those of a
   stream run before its volume and pan, those of the mix at the very end.
9. **Streams** have two buffers of `set_audio_stream_buffer_size_default` frames. Without that call they have raylib's size for a stereo device, `rate of the device / 30 * 8`,
   which is 12,800 frames at 48,000 Hz. As in raylib a buffer is never smaller than the part that the device asks for at once. `update_audio_stream` fills one that is played and
   returns an error when none is free or when `frame_count` is larger than a buffer. A shorter block is followed by silence up to the end of the buffer.
   `is_audio_stream_processed` says when a buffer is free.
   - raylib fills a short block with zeros. For 8 bits without a sign that is a click, and mrknlib fills it with 128.
   - Samples have 8 bits without a sign, 16 bits with a sign or 32 bits as `float32`, with one or two channels. A stream callback gets the format of its stream.
   - `update_sound` takes the format of `sound.stream`, which `load_sound` leaves at `float32` with the rate and the channels of the file. raylib converts each sound to stereo at
     the rate of the device, so a program that computes samples reads both from `sound.stream`. The call stops the sound. More frames than `sound.frame_count` are an error.
   - Aliases share the new samples from their next start. In raylib an alias that is playing changes at once.
10. **Files.** WAV, OGG with Vorbis, MP3, QOA and FLAC load as sounds, waves and music. XM and MOD load as music only. Every decoder checks damaged files and returns a reason.
11. **Export.** `export_wave` writes WAV, QOA and raw samples, by the file extension. `export_wave_as_code` writes Jai, raylib writes a C header.
12. **Seek** goes to the exact frame in every format except XM and MOD, which cannot seek. There the call returns a reason. raylib stays silent about it, and in QOA files it goes to
    the start of a block of 5,120 frames.
13. **XM and MOD** play like raylib's players, sample by sample, from a clean start. `frame_count` holds the frames until the song returns to a row that it has played. raylib's numbers are
    too small: in XM it drops the fraction of each tick, and in MOD it stops counting at the start of the last row.

## Waves

```jai
load_wave :: (file_name: string) -> Wave, string;
load_wave_from_memory :: (file_type: string, file_data: [] u8) -> Wave, string;
is_wave_valid :: (wave: Wave) -> bool;
unload_wave :: (wave: Wave);
wave_copy :: (wave: Wave) -> Wave, string;
wave_crop :: (wave: *Wave, init_frame: int, final_frame: int) -> bool, string;
wave_format :: (wave: *Wave, sample_rate: int, sample_size: int, channels: int) -> bool, string;
load_wave_samples :: (wave: Wave) -> [] float32, string;
export_wave :: (wave: Wave, file_name: string) -> bool, string;
export_wave_as_code :: (wave: Wave, file_name: string) -> bool, string;
```

## Sounds

```jai
load_sound_from_wave :: (wave: Wave) -> Sound, string;
update_sound :: (sound: Sound, data: [] u8, frame_count: int) -> bool, string;
pause_sound :: (sound: Sound) -> bool, string;
resume_sound :: (sound: Sound) -> bool, string;
set_sound_pitch :: (sound: Sound, pitch: float32) -> bool, string;
set_sound_pan :: (sound: Sound, pan: float32) -> bool, string;
```

## Music

```jai
load_music_stream :: (file_name: string) -> Music, string;
load_music_stream_from_memory :: (file_type: string, data: [] u8) -> Music, string;
is_music_valid :: (music: Music) -> bool;
unload_music_stream :: (music: Music) -> bool, string;
play_music_stream :: (music: Music) -> bool, string;
is_music_stream_playing :: (music: Music) -> bool;
update_music_stream :: (music: Music) -> bool, string;
stop_music_stream :: (music: Music) -> bool, string;
pause_music_stream :: (music: Music) -> bool, string;
resume_music_stream :: (music: Music) -> bool, string;
seek_music_stream :: (music: Music, position: float32) -> bool, string;
set_music_volume :: (music: Music, volume: float32) -> bool, string;
set_music_pitch :: (music: Music, pitch: float32) -> bool, string;
set_music_pan :: (music: Music, pan: float32) -> bool, string;
get_music_time_length :: (music: Music) -> float32;
get_music_time_played :: (music: Music) -> float32;
```

## Streams and processors

```jai
load_audio_stream :: (sample_rate: int, sample_size: int, channels: int) -> AudioStream, string;
is_audio_stream_valid :: (stream: AudioStream) -> bool;
unload_audio_stream :: (stream: AudioStream) -> bool, string;
update_audio_stream :: (stream: AudioStream, data: [] u8, frame_count: int) -> bool, string;
is_audio_stream_processed :: (stream: AudioStream) -> bool;
play_audio_stream :: (stream: AudioStream) -> bool, string;
pause_audio_stream :: (stream: AudioStream) -> bool, string;
resume_audio_stream :: (stream: AudioStream) -> bool, string;
is_audio_stream_playing :: (stream: AudioStream) -> bool;
stop_audio_stream :: (stream: AudioStream) -> bool, string;
set_audio_stream_volume :: (stream: AudioStream, volume: float32) -> bool, string;
set_audio_stream_pitch :: (stream: AudioStream, pitch: float32) -> bool, string;
set_audio_stream_pan :: (stream: AudioStream, pan: float32) -> bool, string;
set_audio_stream_buffer_size_default :: (size: int);
set_audio_stream_callback :: (stream: AudioStream, callback: AudioCallback, user_data: *void = null) -> bool, string;
attach_audio_stream_processor :: (stream: AudioStream, processor: AudioCallback, user_data: *void = null) -> bool, string;
detach_audio_stream_processor :: (stream: AudioStream, processor: AudioCallback) -> bool, string;
attach_audio_mixed_processor :: (processor: AudioCallback, user_data: *void = null) -> bool, string;
detach_audio_mixed_processor :: (processor: AudioCallback) -> bool, string;
```

`update_sound` and `update_audio_stream` take bytes, as `update_texture` does. The call refuses a list that is too short for `frame_count`.
