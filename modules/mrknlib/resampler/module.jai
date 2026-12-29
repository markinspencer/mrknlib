#load "filter.jai";

Resampler :: struct {
    input_rate, output_rate: float64;
    frame: s64;
    part: float64;

    kept: Frames;
    allocator: Allocator;
}

open :: (channels: s64, input_rate: float64 = 1, output_rate: float64 = 1) -> Resampler, error: string {
    if channels < 1 return .{}, tprint("A resampler needs at least one channel, not %.", channels);
    if !can_convert(input_rate, output_rate) return .{}, tprint("A resampler cannot change a rate of % to %.", input_rate, output_rate);
    memory := alloc(MOST_KEPT * channels * size_of(float32));
    if !memory return .{}, "There is not enough memory for the resampler.";
    return .{
        input_rate = input_rate,
        output_rate = output_rate,
        kept = .{samples = memory, count = 0, channels = channels},
        allocator = context.allocator
    }, "";
}

set_rates :: (resampler: *Resampler, input_rate: float64, output_rate: float64) -> ok: bool {
    if !can_convert(input_rate, output_rate) return false;
    if output_rate != resampler.output_rate {
        part := near_whole_step(resampler.part * output_rate / resampler.output_rate);
        if part >= output_rate {
            part = 0;
            resampler.frame += 1;
        }
        resampler.part = part;
    }
    resampler.input_rate = input_rate;
    resampler.output_rate = output_rate;
    return true;
}

restart :: (resampler: *Resampler) {
    resampler.frame = 0;
    resampler.part = 0;
    resampler.kept.count = 0;
}

convert :: (resampler: *Resampler, input: [] float32, output: [] float32, input_ends := false) -> taken: s64, given: s64 {
    using resampler;
    offered, wanted := input.count / kept.channels, output.count / kept.channels;
    step := input_rate / output_rate;
    width := clamp(step, 1, MOST_WIDTH);
    whole_step, part_step := split_step(input_rate, output_rate);
    taken, given := 0, 0;
    while given < wanted {
        copies := input_rate == output_rate && part == 0;
        reach := ifx copies then 1.0 else reach_of(width);
        fraction := part / output_rate;
        missing := (frame - kept.count) + fraction + reach;
        if missing > 0 {
            if taken < offered {
                missing_for_all := ceil(missing + (wanted - given - 1) * step);
                taken += keep(resampler, input.data + taken * kept.channels, cast(s64) min(missing_for_all, cast(float64) (offered - taken)));
                continue;
            }
            if !input_ends || frame >= kept.count break;
        }
        target := output.data + given * kept.channels;
        if copies {
            count := min(kept.count - frame, wanted - given);
            memcpy(target, kept.samples + frame * kept.channels, count * kept.channels * size_of(float32));
            frame += count;
            given += count;
            continue;
        }
        filter_frame(kept, frame, fraction, width, target);
        frame += whole_step;
        if part >= output_rate - part_step {
            frame += 1;
            part -= output_rate - part_step;
        } else {
            part += part_step;
        }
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
SAME_STEP :: 1.0 / (1 << 20);
MOST_WIDTH :: 8;
KEPT_BEHIND :: CROSSINGS * MOST_WIDTH;
MOST_KEPT :: 4 * KEPT_BEHIND;

can_convert :: (input_rate: float64, output_rate: float64) -> bool {
    return input_rate > 0 && output_rate > 0 && input_rate / output_rate > 0 && input_rate / output_rate <= MOST_STEP;
}

near_whole_step :: (part: float64) -> float64 {
    whole := floor(part + 0.5);
    return ifx abs(part - whole) < SAME_STEP then whole else part;
}

split_step :: (input_rate: float64, output_rate: float64) -> whole: s64, part: float64 {
    whole := cast(s64) floor(input_rate / output_rate);
    return whole, input_rate - whole * output_rate;
}

keep :: (resampler: *Resampler, samples: *float32, count: s64) -> taken: s64 {
    using resampler;
    if kept.count == MOST_KEPT || unneeded(resampler) > kept.count {
        dropped := clamp(unneeded(resampler), 0, kept.count);
        kept.count -= dropped;
        frame -= dropped;
        memcpy(kept.samples, kept.samples + dropped * kept.channels, kept.count * kept.channels * size_of(float32));
    }
    skipped := min(unneeded(resampler) - kept.count, count);
    if skipped > 0 {
        frame -= skipped;
        return skipped;
    }
    copied := min(MOST_KEPT - kept.count, count);
    memcpy(kept.samples + kept.count * kept.channels, samples, copied * kept.channels * size_of(float32));
    kept.count += copied;
    return copied;
}

unneeded :: (resampler: *Resampler) -> frames: s64 {
    return resampler.frame - KEPT_BEHIND;
}
