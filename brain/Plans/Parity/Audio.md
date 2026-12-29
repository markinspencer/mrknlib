# Audio

[Parity tracker](../Parity.md) · [Jai reuse audit](Jai.md#audio) · [Sound](../../../modules/mrknlib/README.md#sound) · [Waves](../../../modules/mrknlib/waves.md)

[What the columns mean](../Parity.md#coverage-rules). Loading and playing short sounds and editing waves works today and does not depend on the renderer. Everything else comes with R7.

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
| `LoadWave` | `load_wave(file_name)` | Both | R7 | WAV, QOA and FLAC files. MP3 and OGG come with R7. |
| `LoadWaveFromMemory` | `load_wave_from_memory(file_type, file_data)` | Both | R7 | The same files as `LoadWave`. |
| `IsWaveValid` | `is_wave_valid(wave)` | Both | R7 | |
| `LoadSound` | `load_sound(file_name)` | Both | R7 | WAV, QOA and FLAC files. MP3 and OGG come with R7. |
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

Check [overlapping tones](../../../verification/scenarios/playback.md#compare-the-samples) with each channel at a peak of 8,192. Halving the left sound must reduce its peak to 4,096 while the right stays at 8,192.

| raylib | mrknlib | State | Release | Note |
| --- | --- | --- | --- | --- |
| `PlaySound` | `play_sound(sound)` | Both | R7 | |
| `StopSound` | `stop_sound(sound)` | Both | R7 | |
| `PauseSound` | | Later | R7 | Suspend a playing sound without losing its position. |
| `ResumeSound` | | Later | R7 | Continue a paused sound from the saved position. |
| `IsSoundPlaying` | `is_sound_playing(sound)` | Both | R7 | |
| `SetSoundVolume` | `set_sound_volume(sound, volume)` | Both | R7 | |
| `SetSoundPitch` | | Later | R7 | Change a sound's pitch relative to its recorded pitch. |
| `SetSoundPan` | | Later | R7 | Position a sound between the left and right channels, with zero at center. |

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

Check a stereo stream at the output rate with a left-only pulse followed by a right-only pulse in the next buffer. The capture must preserve pulse order and channel assignment across the refill.

| raylib | mrknlib | State | Release | Note |
| --- | --- | --- | --- | --- |
| `LoadAudioStream` | | Later | R7 | Create a PCM stream with a chosen rate, sample size, and channel count. |
| `IsAudioStreamValid` | | Later | R7 | Report whether the stream can accept audio frames. |
| `UnloadAudioStream` | | Later | R7 | Release a stream and its buffers. |
| `UpdateAudioStream` | | Later | R7 | Supply a block of PCM frames to an existing stream. |
| `IsAudioStreamProcessed` | | Later | R7 | Report when a consumed buffer can accept another block. |
| `PlayAudioStream` | | Later | R7 | Start output from the selected stream. |
| `PauseAudioStream` | | Later | R7 | Pause output while retaining queued audio. |
| `ResumeAudioStream` | | Later | R7 | Continue playback of the remaining queued frames. |
| `IsAudioStreamPlaying` | | Later | R7 | Report whether the stream is playing. |
| `StopAudioStream` | | Later | R7 | Stop playback and clear pending stream data. |
| `SetAudioStreamVolume` | | Later | R7 | Change the gain of one PCM stream. |
| `SetAudioStreamPitch` | | Later | R7 | Adjust playback pitch for one PCM stream. |
| `SetAudioStreamPan` | | Later | R7 | Set the stereo position of one PCM stream. |
| `SetAudioStreamBufferSizeDefault` | | Later | R7 | Set the default buffer size for newly created streams. |
| `SetAudioStreamCallback` | | Later | R7 | Let a callback supply the requested frame count on the audio thread. |

## Stream and mix processors

Check two tones on separate streams. A mute processor on one stream must preserve the other tone. On the mix, it must silence both. Detaching it must restore both tones.

| raylib | mrknlib | State | Release | Note |
| --- | --- | --- | --- | --- |
| `AttachAudioStreamProcessor` | | Later | R7 | Let a processor modify one stream's stereo float samples before mixing. |
| `DetachAudioStreamProcessor` | | Later | R7 | Remove the selected processor from one stream. |
| `AttachAudioMixedProcessor` | | Later | R7 | Let a processor modify the combined stereo float samples. |
| `DetachAudioMixedProcessor` | | Later | R7 | Remove the selected processor from the combined output. |
