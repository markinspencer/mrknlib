set_audio_stream_callback :: (stream: AudioStream, callback: AudioCallback, user_data: *void = null) -> bool, string {
    if context.inside_callback return false, INSIDE_CALLBACK;
    voice, error := live_voice(stream);
    if error return false, error;
    if voice.next_samples && voice.next_samples.source_channels > 2 return false, "A callback needs a stream with 1 or 2 channels.";
    mixing.set_callback(voice, .{callback, user_data});
    return true, "";
}

attach_audio_stream_processor :: (stream: AudioStream, processor: AudioCallback, user_data: *void = null) -> bool, string {
    voice, error := live_voice(stream);
    if error return false, error;
    if !processor return false, NO_PROCESSOR;
    if !mixing.attach(voice, .{processor, user_data}) return false, NO_MEMORY_FOR_PROCESSOR;
    return true, "";
}

detach_audio_stream_processor :: (stream: AudioStream, processor: AudioCallback) -> bool, string {
    if context.inside_callback return false, INSIDE_CALLBACK;
    voice, error := live_voice(stream);
    if error return false, error;
    if !mixing.detach(voice, processor) return false, NOT_ATTACHED;
    return true, "";
}

attach_audio_mixed_processor :: (processor: AudioCallback, user_data: *void = null) -> bool, string {
    if !audio.device return false, NO_DEVICE;
    if !processor return false, NO_PROCESSOR;
    if !mixing.attach(audio.mixer, .{processor, user_data}) return false, NO_MEMORY_FOR_PROCESSOR;
    return true, "";
}

detach_audio_mixed_processor :: (processor: AudioCallback) -> bool, string {
    if context.inside_callback return false, INSIDE_CALLBACK;
    if !audio.device return false, NO_DEVICE;
    if !mixing.detach(audio.mixer, processor) return false, NOT_ATTACHED;
    return true, "";
}

#scope_file

NO_PROCESSOR :: "Provide a processor to attach.";
NO_MEMORY_FOR_PROCESSOR :: "There is not enough memory for the processor.";
NOT_ATTACHED :: "This processor is not attached.";
