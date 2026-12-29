#scope_module

with_sample_rate :: (wave: Wave, sample_rate: s64) -> Wave, error: string {
    if sample_rate == wave.sample_rate return wave, "";
    frame_count := (cast(s64) wave.frame_count * sample_rate + wave.sample_rate - 1) / wave.sample_rate;
    width := max(cast(float64) wave.sample_rate / sample_rate, 1);
    rows := alloc(resampler.count_weights(width, wave.frame_count) * size_of(float32));
    if !rows return .{}, "There is not enough memory to change the rate of the wave.";
    defer free(rows);
    result, error := allocate_wave(frame_count, sample_rate, wave.sample_size, wave.channels);
    if error return .{}, error;

    filter := resampler.make_rows(width, wave.frame_count, rows);
    source := resampler.Frames.{samples = xx wave.data.data, count = wave.frame_count, channels = wave.channels};
    target := cast(*float32) result.data.data;
    for 0..frame_count - 1 {
        position := it * wave.sample_rate;
        fraction := cast(float64) (position % sample_rate) / sample_rate;
        resampler.filter_frame(source, position / sample_rate, fraction, filter, target);
        target += wave.channels;
    }
    return result, "";
}

#scope_file

#import "Basic";
resampler :: #import "mrknlib/resampler";
