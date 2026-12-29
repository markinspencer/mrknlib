# Audio

[Parity tracker](../Parity.md) · [Jai reuse audit](Jai.md#audio) · [Sound](../../../modules/mrknlib/README.md#sound) · [Streams and effects](../../../modules/mrknlib/audio-streams.md) · [Waves](../../../modules/mrknlib/waves.md)

[What the columns mean](../Parity.md#coverage-rules). Sounds, waves, streams, callbacks and processors work today and do not depend on the renderer. Music comes with R7.

## Playback device and master volume

Check [device recovery](../../../verification/scenarios/audio.md) with an unavailable driver. Drawing must continue. A retry with the default driver must succeed, and closing the output must clear the ready state.

| raylib | mrknlib | State | Release | Note |
| --- | --- | --- | --- | --- |
| `InitAudioDevice` | `init_audio_device()` | Both | R7 | |
| `CloseAudioDevice` | `close_audio_device()` | Both | R7 | |
| `IsAudioDeviceReady` | `is_audio_device_ready()` | Both | R7 | |
| `SetMasterVolume` | `set_master_volume(volume)` | Both | R7 | |
| `GetMasterVolume` | `get_master_volume()` | Both | R7 | |

## Wave data and sound ownership

Check the [stereo fixture](../../../verification/scenarios/audio.md#check-the-decoded-samples). It must yield three frames at 44,100 Hz. Releasing an alias must leave the source playable.

The [decoder fixture](../../../verification/fixtures/wave.jai) imports `mrknlib/wave`, the part that reads WAV files, by itself. The [wave checks](../../../verification/scenarios/waves.md) load, damage, change and export waves and record a sound with new samples.

| raylib | mrknlib | State | Release | Note |
| --- | --- | --- | --- | --- |
| `LoadWave` | `load_wave(file_name)` | Both | R7 | WAV, OGG, MP3, QOA and FLAC files. |
| `LoadWaveFromMemory` | `load_wave_from_memory(file_type, file_data)` | Both | R7 | The same files as `LoadWave`. |
| `IsWaveValid` | `is_wave_valid(wave)` | Both | R7 | |
| `LoadSound` | `load_sound(file_name)` | Both | R7 | The same files as `LoadWave`. |
| `LoadSoundFromWave` | `load_sound_from_wave(wave)` | Both | R7 | |
| `LoadSoundAlias` | `load_sound_alias(source)` | Both | R7 | |
| `IsSoundValid` | `is_sound_valid(sound)` | Both | R7 | |
| `UpdateSound` | `update_sound(sound, data, frame_count)` | Both | R7 | Takes bytes in the format of `sound.stream`. An alias that is playing changes at its next start. |
| `UnloadWave` | `unload_wave(wave)` | Both | R7 | |
| `UnloadSound` | `unload_sound(sound)` | Both | R7 | |
| `UnloadSoundAlias` | `unload_sound_alias(alias)` | Both | R7 | |
| `ExportWave` | `export_wave(wave, file_name)` | Both | R7 | WAV, QOA and raw samples. |
| `ExportWaveAsCode` | `export_wave_as_code(wave, file_name)` | Both | R7 | Writes Jai code. |

## Short sounds and voice controls

Check [overlapping tones](../../../verification/scenarios/playback.md#compare-the-samples) with each channel at a peak of 8,192. Halving the left sound must reduce its peak to 4,096 while the right stays at 8,192. The [sound and stream checks](../../../verification/scenarios/audio-streams.md) cover pause, pitch and pan sample by sample.

| raylib | mrknlib | State | Release | Note |
| --- | --- | --- | --- | --- |
| `PlaySound` | `play_sound(sound)` | Both | R7 | |
| `StopSound` | `stop_sound(sound)` | Both | R7 | |
| `PauseSound` | `pause_sound(sound)` | Both | R7 | Fades out over 256 frames, so it does not click. No sample is lost. |
| `ResumeSound` | `resume_sound(sound)` | Both | R7 | |
| `IsSoundPlaying` | `is_sound_playing(sound)` | Both | R7 | |
| `SetSoundVolume` | `set_sound_volume(sound, volume)` | Both | R7 | |
| `SetSoundPitch` | `set_sound_pitch(sound, pitch)` | Both | R7 | From above 0 to 1000. |
| `SetSoundPan` | `set_sound_pan(sound, pan)` | Both | R7 | A centered sound keeps its full volume. raylib plays it at 0.69. |

## Wave editing and sample conversion

Check a copy of the stereo fixture. Keeping only its final frame must yield the float pair `(0.25, -0.5)`. The source must retain all three frames.

| raylib | mrknlib | State | Release | Note |
| --- | --- | --- | --- | --- |
| `WaveCopy` | `wave_copy(wave)` | Both | R7 | |
| `WaveCrop` | `wave_crop(*wave, init_frame, final_frame)` | Both | R7 | |
| `WaveFormat` | `wave_format(*wave, sample_rate, sample_size, channels)` | Both | R7 | A filter of its own removes tones from 1.1 times the limit of a lower rate. |
| `LoadWaveSamples` | `load_wave_samples(wave)` | Both | R7 | |
| `UnloadWaveSamples` | `array_free(samples)` | Jai | R7 | From `Basic`. |

## Streamed music

Check a two-second track with a different tone in each second. Seeking to 1.25 seconds must reach the second tone. Pausing must hold the playback position until resume.

| raylib | mrknlib | State | Release | Note |
| --- | --- | --- | --- | --- |
| `LoadMusicStream` | | Later | R7 | Open a music file for incremental decoding. |
| `LoadMusicStreamFromMemory` | | Later | R7 | Stream encoded music from memory using a file type hint. |
| `IsMusicValid` | | Later | R7 | Report whether the decoder and playback buffers are usable. |
| `UnloadMusicStream` | | Later | R7 | Release the music decoder and its playback buffers. |
| `PlayMusicStream` | | Later | R7 | Start playback of a loaded track. |
| `IsMusicStreamPlaying` | | Later | R7 | Report whether the track is playing. |
| `UpdateMusicStream` | | Later | R7 | Supply more decoded frames as playback consumes them. |
| `StopMusicStream` | | Later | R7 | Stop the track and reset its playback position. |
| `PauseMusicStream` | | Later | R7 | Suspend the track while retaining its position. |
| `ResumeMusicStream` | | Later | R7 | Continue the track from the paused position. |
| `SeekMusicStream` | | Later | R7 | Move to a requested time in seconds. |
| `SetMusicVolume` | | Later | R7 | Adjust one track's gain independently of master volume. |
| `SetMusicPitch` | | Later | R7 | Change the pitch of the selected track. |
| `SetMusicPan` | | Later | R7 | Adjust the track's position in the stereo output. |
| `GetMusicTimeLength` | | Later | R7 | Report the full track duration in seconds. |
| `GetMusicTimePlayed` | | Later | R7 | Report the current position in seconds, including seeks. |

## Raw audio streams

Check a stereo stream at the output rate with a left-only pulse followed by a right-only pulse in the next buffer. The capture must preserve pulse order and channel assignment across the refill. The [sound and stream checks](../../../verification/scenarios/audio-streams.md) do this for every format, and compare the result with raylib.

| raylib | mrknlib | State | Release | Note |
| --- | --- | --- | --- | --- |
| `LoadAudioStream` | `load_audio_stream(sample_rate, sample_size, channels)` | Both | R7 | 8, 16 or 32 bits, 1 or 2 channels. |
| `IsAudioStreamValid` | `is_audio_stream_valid(stream)` | Both | R7 | |
| `UnloadAudioStream` | `unload_audio_stream(stream)` | Both | R7 | |
| `UpdateAudioStream` | `update_audio_stream(stream, data, frame_count)` | Both | R7 | Takes bytes in the format of the stream. |
| `IsAudioStreamProcessed` | `is_audio_stream_processed(stream)` | Both | R7 | |
| `PlayAudioStream` | `play_audio_stream(stream)` | Both | R7 | Starts with empty buffers, as in raylib. |
| `PauseAudioStream` | `pause_audio_stream(stream)` | Both | R7 | |
| `ResumeAudioStream` | `resume_audio_stream(stream)` | Both | R7 | |
| `IsAudioStreamPlaying` | `is_audio_stream_playing(stream)` | Both | R7 | |
| `StopAudioStream` | `stop_audio_stream(stream)` | Both | R7 | |
| `SetAudioStreamVolume` | `set_audio_stream_volume(stream, volume)` | Both | R7 | |
| `SetAudioStreamPitch` | `set_audio_stream_pitch(stream, pitch)` | Both | R7 | |
| `SetAudioStreamPan` | `set_audio_stream_pan(stream, pan)` | Both | R7 | |
| `SetAudioStreamBufferSizeDefault` | `set_audio_stream_buffer_size_default(size)` | Both | R7 | |
| `SetAudioStreamCallback` | `set_audio_stream_callback(stream, callback, user_data)` | Both | R7 | The old callback has ended when the call returns. |

## Stream and mix processors

Check two tones on separate streams. A mute processor on one stream must preserve the other tone. On the mix, it must silence both. Detaching it must restore both tones. The [same checks](../../../verification/scenarios/audio-streams.md#threads-under-load) detach processors while they run.

| raylib | mrknlib | State | Release | Note |
| --- | --- | --- | --- | --- |
| `AttachAudioStreamProcessor` | `attach_audio_stream_processor(stream, processor, user_data)` | Both | R7 | Runs before volume and pan. |
| `DetachAudioStreamProcessor` | `detach_audio_stream_processor(stream, processor)` | Both | R7 | The processor has ended when the call returns. |
| `AttachAudioMixedProcessor` | `attach_audio_mixed_processor(processor, user_data)` | Both | R7 | Runs before the master volume. |
| `DetachAudioMixedProcessor` | `detach_audio_mixed_processor(processor)` | Both | R7 | The processor has ended when the call returns. |
