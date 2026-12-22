# Audio

[Parity tracker](../Parity.md) · [Jai reuse audit](Jai.md#audio) · [Current audio contract](../../../modules/mrknlib/README.md#optional-audio) · [Public audio calls](../../../modules/mrknlib/audio.jai)

R7 covers audio. In mrknlib a `Sound` identifies a loaded clip. Each play returns a separate `Voice`.

## Playback device and master volume

Check [device recovery](../../../verification/scenarios/audio.md) with an unavailable driver. Drawing must continue. A retry with the default driver must succeed, and closing the output must clear the ready state.

| raylib | Coverage | Target | Jai equivalent or remaining behavior |
| --- | --- | --- | --- |
| `InitAudioDevice` | Mapped | R7 | `open_audio` opens the default playback device and reports startup failures. |
| `CloseAudioDevice` | Mapped | R7 | `close_audio` stops voices, closes the output, and frees loaded clips. |
| `IsAudioDeviceReady` | Missing | R7 | Report whether the playback device is open without attempting another open. |
| `SetMasterVolume` | Missing | R7 | Apply one gain to the combined output. |
| `GetMasterVolume` | Missing | R7 | Return the current master gain. |

## Wave data and sound ownership

Check the [stereo fixture](../../../verification/scenarios/audio.md#check-the-decoded-samples). It must yield three frames at 44,100 Hz. Releasing an alias must leave the source playable.

The [decoder fixture](../../../verification/fixtures/wave.jai) imports `mrknlib/wave` separately. Its `wave.load` returns sample data. The public `mrknlib` import exposes clips for playback.

| raylib | Coverage | Target | Jai equivalent or remaining behavior |
| --- | --- | --- | --- |
| `LoadWave` | Missing | R7 | Decode a file to caller-owned samples and format information without opening a device. |
| `LoadWaveFromMemory` | Missing | R7 | Read wave data from memory using a supplied file type. |
| `IsWaveValid` | Missing | R7 | Check sample storage and wave format fields for consistency. |
| `LoadSound` | Partial | R7 | `load_sound` requires an open device and accepts only signed 16-bit mono or stereo PCM WAV files. |
| `LoadSoundFromWave` | Missing | R7 | Create a playable clip from decoded wave data. |
| `LoadSoundAlias` | Missing | R7 | Share source samples with an independently controlled sound that borrows them. |
| `IsSoundValid` | Missing | R7 | Report whether a sound still refers to a usable clip. |
| `UpdateSound` | Missing | R7 | Replace sound data by frame count in an existing clip. |
| `UnloadWave` | Missing | R7 | Release caller-owned wave data independently of sound playback. |
| `UnloadSound` | Partial | R7 | `release_sound` frees the clip. Stopping active playback also requires `stop_sound` for each voice. |
| `UnloadSoundAlias` | Missing | R7 | Release an alias while preserving the source samples. |
| `ExportWave` | Missing | R7 | Write wave data to a file and report write failures. |
| `ExportWaveAsCode` | Missing | R7 | Emit sample data and format information in a C header. |

## Short sounds and voice controls

Check [overlapping tones](../../../verification/scenarios/playback.md#compare-the-samples) with each channel at a peak of 8,192. Halving the left voice must reduce its peak to 4,096 while the right stays at 8,192.

| raylib | Coverage | Target | Jai equivalent or remaining behavior |
| --- | --- | --- | --- |
| `PlaySound` | Partial | R7 | `play_sound` starts a new voice on every call. Repeated plays of one clip can overlap. |
| `StopSound` | Partial | R7 | `stop_sound` stops one voice. The caller must keep the voice returned by playback. |
| `PauseSound` | Missing | R7 | Suspend a playing sound without losing its position. |
| `ResumeSound` | Missing | R7 | Continue a paused sound from the saved position. |
| `IsSoundPlaying` | Partial | R7 | `is_sound_playing` checks a single voice for samples still waiting to mix. |
| `SetSoundVolume` | Partial | R7 | `set_sound_volume` adjusts one voice. Future plays use their own initial gain. |
| `SetSoundPitch` | Missing | R7 | Change a sound's pitch relative to its recorded pitch. |
| `SetSoundPan` | Missing | R7 | Position a sound between the left and right channels, with zero at center. |

## Wave editing and sample conversion

Check a copy of the stereo fixture. Keeping only its final frame must yield the float pair `(0.25, -0.5)`. The source must retain all three frames.

| raylib | Coverage | Target | Jai equivalent or remaining behavior |
| --- | --- | --- | --- |
| `WaveCopy` | Missing | R7 | Copy the format and samples so edits leave the source intact. |
| `WaveCrop` | Missing | R7 | Keep a selected range of complete sample frames. |
| `WaveFormat` | Missing | R7 | Convert sample rate, bit depth, and channel count. |
| `LoadWaveSamples` | Missing | R7 | Extract wave samples as a separately owned array of 32-bit floats. |
| `UnloadWaveSamples` | Missing | R7 | Release the extracted array without freeing its source wave. |

## Streamed music

Check a two-second track with a different tone in each second. Seeking to 1.25 seconds must reach the second tone. Pausing must hold the playback position until resume.

| raylib | Coverage | Target | Jai equivalent or remaining behavior |
| --- | --- | --- | --- |
| `LoadMusicStream` | Missing | R7 | Open a music file for incremental decoding. |
| `LoadMusicStreamFromMemory` | Missing | R7 | Stream encoded music from memory using a file type hint. |
| `IsMusicValid` | Missing | R7 | Report whether the decoder and playback buffers are usable. |
| `UnloadMusicStream` | Missing | R7 | Release the music decoder and its playback buffers. |
| `PlayMusicStream` | Missing | R7 | Start playback of a loaded track. |
| `IsMusicStreamPlaying` | Missing | R7 | Report whether the track is playing. |
| `UpdateMusicStream` | Missing | R7 | Supply more decoded frames as playback consumes them. |
| `StopMusicStream` | Missing | R7 | Stop the track and reset its playback position. |
| `PauseMusicStream` | Missing | R7 | Suspend the track while retaining its position. |
| `ResumeMusicStream` | Missing | R7 | Continue the track from the paused position. |
| `SeekMusicStream` | Missing | R7 | Move to a requested time in seconds. |
| `SetMusicVolume` | Missing | R7 | Adjust one track's gain independently of master volume. |
| `SetMusicPitch` | Missing | R7 | Change the pitch of the selected track. |
| `SetMusicPan` | Missing | R7 | Adjust the track's position in the stereo output. |
| `GetMusicTimeLength` | Missing | R7 | Report the full track duration in seconds. |
| `GetMusicTimePlayed` | Missing | R7 | Report the current position in seconds, including seeks. |

## Raw audio streams

Check a stereo stream at the output rate with a left-only pulse followed by a right-only pulse in the next buffer. The capture must preserve pulse order and channel assignment across the refill.

| raylib | Coverage | Target | Jai equivalent or remaining behavior |
| --- | --- | --- | --- |
| `LoadAudioStream` | Missing | R7 | Create a PCM stream with a chosen rate, sample size, and channel count. |
| `IsAudioStreamValid` | Missing | R7 | Report whether the stream can accept audio frames. |
| `UnloadAudioStream` | Missing | R7 | Release a stream and its buffers. |
| `UpdateAudioStream` | Missing | R7 | Supply a block of PCM frames to an existing stream. |
| `IsAudioStreamProcessed` | Missing | R7 | Report when a consumed buffer can accept another block. |
| `PlayAudioStream` | Missing | R7 | Start output from the selected stream. |
| `PauseAudioStream` | Missing | R7 | Pause output while retaining queued audio. |
| `ResumeAudioStream` | Missing | R7 | Continue playback of the remaining queued frames. |
| `IsAudioStreamPlaying` | Missing | R7 | Report whether the stream is playing. |
| `StopAudioStream` | Missing | R7 | Stop playback and clear pending stream data. |
| `SetAudioStreamVolume` | Missing | R7 | Change the gain of one PCM stream. |
| `SetAudioStreamPitch` | Missing | R7 | Adjust playback pitch for one PCM stream. |
| `SetAudioStreamPan` | Missing | R7 | Set the stereo position of one PCM stream. |
| `SetAudioStreamBufferSizeDefault` | Missing | R7 | Set the default buffer size for newly created streams. |
| `SetAudioStreamCallback` | Missing | R7 | Let a callback supply the requested frame count on the audio thread. |

## Stream and mix processors

Check two tones on separate streams. A mute processor on one stream must preserve the other tone. On the mix, it must silence both. Detaching it must restore both tones.

| raylib | Coverage | Target | Jai equivalent or remaining behavior |
| --- | --- | --- | --- |
| `AttachAudioStreamProcessor` | Missing | R7 | Let a processor modify one stream's stereo float samples before mixing. |
| `DetachAudioStreamProcessor` | Missing | R7 | Remove the selected processor from one stream. |
| `AttachAudioMixedProcessor` | Missing | R7 | Let a processor modify the combined stereo float samples. |
| `DetachAudioMixedProcessor` | Missing | R7 | Remove the selected processor from the combined output. |
