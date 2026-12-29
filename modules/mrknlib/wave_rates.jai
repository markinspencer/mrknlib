#scope_module

with_sample_rate :: (wave: Wave, sample_rate: s64) -> Wave, error: string {
    if sample_rate == wave.sample_rate return wave, "";
    divisor := common_divisor(wave.sample_rate, sample_rate);
    step, phase_count := wave.sample_rate / divisor, sample_rate / divisor;
    frame_count := (cast(s64) wave.frame_count * phase_count + step - 1) / step;
    result, error := allocate_wave(frame_count, sample_rate, wave.sample_size, wave.channels);
    if error return .{}, error;

    reach := cast(s64) ceil(ZERO_CROSSINGS * max(cast(float64) step / phase_count, 1));
    filters: [] float32;
    filters, error = make_filters(min(phase_count, frame_count), step, phase_count, reach);
    if error {
        unload_wave(result);
        return .{}, error;
    }
    defer array_free(filters);

    target := cast(*float32) result.data.data;
    for 0..frame_count - 1 {
        filter := array_view(filters, (it % phase_count) * 2 * reach, 2 * reach);
        apply_filter(wave, filter, it * step / phase_count - reach + 1, target);
        target += wave.channels;
    }
    return result, "";
}

#scope_file

#import "Basic";
#import "Math";

ZERO_CROSSINGS :: 16;
WINDOW_SHAPE :: 8.0;

make_filters :: (filter_count: s64, step: s64, phase_count: s64, reach: s64) -> [] float32, error: string {
    size := 2 * reach;
    memory := alloc(filter_count * size * size_of(float32));
    if !memory return .[], NO_MEMORY_FOR_SAMPLES;
    filters := [] float32.{filter_count * size, memory};
    cutoff := min(cast(float64) phase_count / step, 1);
    for index: 0..filter_count - 1 {
        filter := array_view(filters, index * size, size);
        offset := cast(float64) (index * step % phase_count) / phase_count + reach - 1;
        sum: float64;
        for * filter {
            distance := it_index - offset;
            weight := sine_cardinal(distance * cutoff) * window(distance / reach);
            it.* = cast(float32) weight;
            sum += weight;
        }
        for * filter it.* /= cast(float32) sum;
    }
    return filters, "";
}

apply_filter :: inline (wave: Wave, filter: [] float32, first_frame: s64, target: *float32) {
    channels := cast(s64) wave.channels;
    samples := cast(*float32) wave.data.data;
    first := max(-first_frame, 0);
    last := min(filter.count, wave.frame_count - first_frame) - 1;
    for channel: 0..channels - 1 {
        source := samples + first_frame * channels + channel;
        sums: [4] float32;
        index := first;
        while index + sums.count - 1 <= last {
            for * sums it.* += filter[index + it_index] * source[(index + it_index) * channels];
            index += sums.count;
        }
        for index..last sums[0] += filter[it] * source[it * channels];
        target[channel] = sums[0] + sums[1] + sums[2] + sums[3];
    }
}

sine_cardinal :: (x: float64) -> float64 {
    if !x return 1;
    return sin(PI * x) / (PI * x);
}

window :: (x: float64) -> float64 {
    if x <= -1 || x >= 1 return 0;
    return bessel(WINDOW_SHAPE * sqrt(1 - x * x)) / bessel(WINDOW_SHAPE);
}

bessel :: (x: float64) -> float64 {
    sum, term: float64 = 1;
    for 1..32 {
        term *= (x / (2 * it)) * (x / (2 * it));
        sum += term;
    }
    return sum;
}

common_divisor :: (a: s64, b: s64) -> s64 {
    larger, smaller := a, b;
    while smaller larger, smaller = smaller, larger % smaller;
    return larger;
}
