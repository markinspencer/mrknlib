AudioCallback :: mixing.Procedure;

set_audio_stream_buffer_size_default :: (size: int) {
    default_buffer_frames = max(size, 0);
}

load_audio_stream :: (sample_rate: int, sample_size: int, channels: int) -> AudioStream, string {
    stream, error := make_stream(sample_rate, sample_size, channels);
    return stream, reported(error);
}

is_audio_stream_valid :: (stream: AudioStream) -> bool {
    return live_voice(stream) != null;
}

unload_audio_stream :: (stream: AudioStream) -> bool, string {
    if context.inside_callback return false, INSIDE_CALLBACK;
    voice, error := live_voice(stream);
    if error return false, error;
    mixing.remove_voice(voice);
    return true, "";
}

update_audio_stream :: (stream: AudioStream, data: [] u8, frame_count: int) -> bool, string {
    voice, error := live_voice(stream);
    if error return false, error;
    room := voice.buffers.frames;
    if !room return false, "This stream belongs to a sound. Use update_sound().";
    if frame_count < 0 || frame_count > room return false, tprint("A buffer of the stream has room for % frames, not %.", room, frame_count);
    size := frame_count * voice.channels * voice.sample_size / 8;
    if data.count < size return false, tprint("% frames need % bytes. The data has %.", frame_count, size, data.count);
    if !mixing.has_room(voice) return false, "Both buffers of the stream are full. Ask is_audio_stream_processed() first.";
    mixing.fill(voice, data.data, frame_count);
    return true, "";
}

is_audio_stream_processed :: (stream: AudioStream) -> bool {
    voice := live_voice(stream);
    return voice && mixing.has_room(voice);
}

play_audio_stream :: (stream: AudioStream) -> bool, string {
    voice, error := live_voice(stream);
    if error return false, error;
    mixing.start(voice);
    return true, "";
}

pause_audio_stream :: (stream: AudioStream) -> bool, string {
    voice, error := live_voice(stream);
    if error return false, error;
    mixing.pause(voice);
    return true, "";
}

resume_audio_stream :: (stream: AudioStream) -> bool, string {
    voice, error := live_voice(stream);
    if error return false, error;
    mixing.resume(voice);
    return true, "";
}

is_audio_stream_playing :: (stream: AudioStream) -> bool {
    voice := live_voice(stream);
    return voice && mixing.is_playing(voice);
}

stop_audio_stream :: (stream: AudioStream) -> bool, string {
    voice, error := live_voice(stream);
    if error return false, error;
    mixing.stop(voice);
    return true, "";
}

set_audio_stream_volume :: (stream: AudioStream, volume: float32) -> bool, string {
    voice, error := live_voice(stream);
    if !error error = change_volume(voice, volume);
    return !error, error;
}

set_audio_stream_pitch :: (stream: AudioStream, pitch: float32) -> bool, string {
    voice, error := live_voice(stream);
    if !error error = change_pitch(voice, pitch);
    return !error, error;
}

set_audio_stream_pan :: (stream: AudioStream, pan: float32) -> bool, string {
    voice, error := live_voice(stream);
    if !error error = change_pan(voice, pan);
    return !error, error;
}

#scope_module

change_volume :: (voice: *mixing.Voice, volume: float32) -> error: string {
    if !valid_volume(volume) return INVALID_VOLUME;
    mixing.set_volume(voice, volume);
    return "";
}

change_pitch :: (voice: *mixing.Voice, pitch: float32) -> error: string {
    if !(pitch > 0 && pitch <= MOST_PITCH) return tprint("The pitch must be a number above 0 and up to %.", MOST_PITCH);
    mixing.set_pitch(voice, pitch);
    return "";
}

change_pan :: (voice: *mixing.Voice, pan: float32) -> error: string {
    if pan != pan return "The pan must be a number from -1 to 1.";
    mixing.set_pan(voice, pan);
    return "";
}

#scope_file

#import "Basic";
#import "Math";

MOST_PITCH :: 1000;
MOST_BUFFER_BYTES :: 1 << 30;

default_buffer_frames: s64;

make_stream :: (sample_rate: s64, sample_size: s64, channels: s64) -> AudioStream, error: string {
    if !audio.device return .{}, NO_DEVICE;
    if sample_rate < 1 || sample_rate > S32_MAX return .{}, tprint("An audio stream cannot have % samples per second.", sample_rate);
    if !can_store(sample_size) return .{}, tprint("Samples can have 8, 16 or 32 bits, not %.", sample_size);
    if channels < 1 || channels > 2 return .{}, tprint("An audio stream can have 1 or 2 channels, not %.", channels);
    frames := buffer_frames();
    if frames > MOST_BUFFER_BYTES / size_of([2] float32) return .{}, tprint("% frames are too many for a buffer.", frames);

    voice := mixing.add_stream(audio.mixer, sample_rate, sample_size, channels, frames);
    if !voice return .{}, "There is not enough memory for the audio stream.";
    return .{
        id = voice.id,
        sample_rate = cast(u32) sample_rate,
        sample_size = cast(u32) sample_size,
        channels = cast(u32) channels
    }, "";
}

buffer_frames :: () -> s64 {
    BYTES_PER_STEREO_FRAME :: 8;
    rate, period := mixing.output_format(audio.mixer);
    usual := rate / 30 * BYTES_PER_STEREO_FRAME;
    return max(ifx default_buffer_frames then default_buffer_frames else usual, period);
}
