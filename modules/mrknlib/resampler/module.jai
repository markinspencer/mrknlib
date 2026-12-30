#load "filter.jai";

Resampler :: struct {
    input_rate, output_rate: float64;
    frame: s64;
    part: float64;

    kept: Frames;
    width: float64;
    filter: Filter;
    rows: *float32;
    allocator: Allocator;
}

open :: (channels: s64, input_rate: float64 = 1, output_rate: float64 = 1) -> Resampler, error: string {
    if channels < 1 return .{}, tprint("A resampler needs at least one channel, not %.", channels);
    if !can_convert(input_rate, output_rate) return .{}, tprint("A resampler cannot change a rate of % to %.", input_rate, output_rate);
    memory := alloc(MOST_KEPT * channels * size_of(float32));
    if !memory return .{}, "There is not enough memory for the resampler.";
    resampler := Resampler.{
        kept = .{samples = memory, count = 0, channels = channels},
        allocator = context.allocator
    };
    if !set_rates(*resampler, input_rate, output_rate) {
        close(*resampler);
        return .{}, "There is not enough memory for the resampler.";
    }
    return resampler, "";
}

set_rates :: (resampler: *Resampler, input_rate: float64, output_rate: float64) -> ok: bool {
    if !can_convert(input_rate, output_rate) return false;
    if input_rate == resampler.input_rate && output_rate == resampler.output_rate return true;
    part := resampler.part;
    if output_rate != resampler.output_rate && resampler.output_rate {
        part = near_whole_step(part * output_rate / resampler.output_rate);
    }
    carry := part >= output_rate;
    if carry part = 0;
    if !set_filter(resampler, input_rate, output_rate, part) return false;
    if carry resampler.frame += 1;
    resampler.part = part;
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
    row_step := exact_step(filter);
    lookahead := ifx row_step == STEPS_48000 then DOWN_REACH else filter.reach;
    taken, given := 0, 0;
    while given < wanted {
        copies := input_rate == output_rate && part == 0;
        ready := ifx copies then kept.count else kept.count - lookahead;
        if frame >= ready {
            if taken < offered {
                missing_for_all := ceil((frame + 1 - ready) + (wanted - given - 1) * step);
                taken += keep(resampler, input.data + taken * kept.channels, cast(s64) min(missing_for_all, cast(float64) (offered - taken)));
                continue;
            }
            if !input_ends || frame >= kept.count break;
            ready = kept.count;
        }
        target := output.data + given * kept.channels;
        if copies {
            count := min(kept.count - frame, wanted - given);
            memcpy(target, kept.samples + frame * kept.channels, count * kept.channels * size_of(float32));
            frame += count;
            given += count;
            continue;
        }
        #if VECTORIZE {
            if kept.channels == 1 given += filter_frames(resampler, target, ready, wanted - given, row_step, 1);
            else if kept.channels == 2 given += filter_frames(resampler, target, ready, wanted - given, row_step, 2);
            else given += filter_frames(resampler, target, ready, wanted - given, 0, 0);
        } else given += filter_frames(resampler, target, ready, wanted - given, 0, 0);
    }
    return taken, given;
}

close :: (resampler: *Resampler) {
    if resampler.kept.samples free(resampler.kept.samples, resampler.allocator);
    if resampler.rows free(resampler.rows, resampler.allocator);
    resampler.* = .{};
}

#scope_file

#import "Basic";
#import "Math";

filter_frames :: (resampler: *Resampler, target: *float32, ready: s64, wanted: s64, row_step: s64, $channels: s64) -> s64 {
    #if channels if row_step return exact_frames(resampler, target, ready, wanted, row_step, channels);
    using resampler;
    whole_step, part_step := split_step(input_rate, output_rate);
    count := 0;
    while count < wanted && frame < ready {
        #if channels vector_frame(kept, frame, part / output_rate, filter, target, channels);
        else scalar_frame(kept, frame, part / output_rate, filter, target);
        frame += whole_step;
        if part >= output_rate - part_step {
            frame += 1;
            part -= output_rate - part_step;
        } else part += part_step;
        count += 1;
        target += kept.channels;
    }
    return count;
}

MOST_STEP :: 2147483648.0;
SAME_STEP :: 1.0 / (1 << 20);
WIDTH_OF_MOST_REACH :: 8;
MOST_REACH :: CROSSINGS * WIDTH_OF_MOST_REACH;
MOST_WEIGHTS :: (PLACES / WIDTH_OF_MOST_REACH + 2) * (MOST_REACH + 1);
MOST_KEPT :: 4 * MOST_REACH;

can_convert :: (input_rate: float64, output_rate: float64) -> bool {
    return input_rate > 0 && output_rate > 0 && input_rate / output_rate > 0 && input_rate / output_rate <= MOST_STEP;
}

near_whole_step :: (part: float64) -> float64 {
    whole := floor(part + 0.5);
    return ifx abs(part - whole) < SAME_STEP then whole else part;
}

set_filter :: (resampler: *Resampler, input_rate, output_rate, part: float64) -> ok: bool {
    width := max(input_rate / output_rate, 1);
    exact := exact_filter(input_rate, output_rate, part);
    opening := !resampler.output_rate;
    if width > 1 && !resampler.rows && (opening || !exact.rows) {
        resampler.rows = alloc(MOST_WEIGHTS * size_of(float32),, allocator = resampler.allocator);
        if !resampler.rows return false;
    }
    if exact.rows {
        resampler.filter = exact;
        resampler.width = 0;
        return true;
    }
    if width == resampler.width return true;
    resampler.width = width;
    if width > WIDTH_OF_MOST_REACH resampler.filter = make_short_rows(width, MOST_REACH, resampler.rows);
    else resampler.filter = make_rows(width, MOST_REACH, resampler.rows);
    return true;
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
    return resampler.frame - MOST_REACH;
}
