#load "filter.jai";

Resampler :: struct {
    step: float64;
    position: float64;

    kept: Frames;
    allocator: Allocator;
}

open :: (channels: s64, step: float64 = 1) -> Resampler, error: string {
    if channels < 1 return .{}, tprint("A resampler needs at least one channel, not %.", channels);
    memory := alloc(MOST_KEPT * channels * size_of(float32));
    if !memory return .{}, "There is not enough memory for the resampler.";
    return .{
        step = step,
        kept = .{samples = memory, count = 0, channels = channels},
        allocator = context.allocator
    }, "";
}

restart :: (resampler: *Resampler) {
    resampler.position = 0;
    resampler.kept.count = 0;
}

convert :: (resampler: *Resampler, input: [] float32, output: [] float32, input_ends := false) -> taken: s64, given: s64 {
    using resampler;
    if !(step > 0 && step <= MOST_STEP) return 0, 0;

    offered, wanted := input.count / kept.channels, output.count / kept.channels;
    taken, given := 0, 0;
    while given < wanted {
        copies := step == 1 && position == floor(position);
        reach := ifx copies then 1.0 else reach_of(width_for(step));
        if position + reach > kept.count {
            if taken < offered {
                missing := cast(s64) ceil(position + (wanted - given - 1) * step + reach) - kept.count;
                taken += keep(resampler, input.data + taken * kept.channels, min(missing, offered - taken));
                continue;
            }
            if !input_ends || position >= kept.count break;
        }
        frame := cast(s64) position;
        target := output.data + given * kept.channels;
        if copies {
            count := min(kept.count - frame, wanted - given);
            memcpy(target, kept.samples + frame * kept.channels, count * kept.channels * size_of(float32));
            position += count;
            given += count;
            continue;
        }
        filter_frame(kept, frame, position - frame, width_for(step), target);
        position += step;
        given += 1;
    }
    return taken, given;
}

close :: (resampler: *Resampler) {
    if resampler.kept.samples free(resampler.kept.samples, resampler.allocator);
    resampler.* = .{};
}

#scope_file

#import "Basic";
#import "Math";

MOST_STEP :: 2147483648.0;
MOST_WIDTH :: 8;
KEPT_BEHIND :: CROSSINGS * MOST_WIDTH;
MOST_KEPT :: 4 * KEPT_BEHIND;

width_for :: inline (step: float64) -> float64 {
    return clamp(step, 1, MOST_WIDTH);
}

keep :: (resampler: *Resampler, samples: *float32, count: s64) -> taken: s64 {
    using resampler;
    if kept.count == MOST_KEPT || unneeded(resampler) > kept.count {
        dropped := clamp(unneeded(resampler), 0, kept.count);
        kept.count -= dropped;
        position -= dropped;
        memcpy(kept.samples, kept.samples + dropped * kept.channels, kept.count * kept.channels * size_of(float32));
    }
    skipped := min(unneeded(resampler) - kept.count, count);
    if skipped > 0 {
        position -= skipped;
        return skipped;
    }
    copied := min(MOST_KEPT - kept.count, count);
    memcpy(kept.samples + kept.count * kept.channels, samples, copied * kept.channels * size_of(float32));
    kept.count += copied;
    return copied;
}

unneeded :: (resampler: *Resampler) -> frames: s64 {
    return cast(s64) resampler.position - KEPT_BEHIND;
}
