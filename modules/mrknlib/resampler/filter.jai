Frames :: struct {
    samples: *float32;
    count: s64;
    channels: s64;
}

Filter :: struct {
    rows: *float32;
    places: s64;
    reach: s64;
}

make_rows :: (width: float64, most_reach: s64, memory: *float32) -> Filter {
    filter := shape_of(width, most_reach);
    if width == 1 {
        filter.rows = ROWS_OF_WIDTH_ONE.data;
    } else {
        filter.rows = memory;
        fill_rows(filter, width, FILTER.data);
    }
    return filter;
}

make_short_rows :: (width: float64, reach: s64, memory: *float32) -> Filter {
    filter := Filter.{rows = memory, places = cast(s64) ceil(PLACES_OF_SHORT_ROWS / width), reach = reach};
    fill_rows(filter, width, FILTER.data);
    shorten(filter, CROSSINGS * width);
    return filter;
}

count_weights :: (width: float64, most_reach: s64) -> s64 {
    filter := shape_of(width, most_reach);
    return (filter.places + 1) * filter.reach;
}

filter_frame :: (frames: Frames, frame: s64, fraction: float64, filter: Filter, target: *float32) #expand {
    #if VECTORIZE {
        if frames.channels == 1 vector_frame(frames, frame, fraction, filter, target, 1);
        else if frames.channels == 2 vector_frame(frames, frame, fraction, filter, target, 2);
        else scalar_frame(frames, frame, fraction, filter, target);
    } else scalar_frame(frames, frame, fraction, filter, target);
}

#scope_module

scalar_frame :: (frames: Frames, frame: s64, fraction: float64, filter: Filter, target: *float32) {
    place := fraction * filter.places;
    row := min(cast(s64) place, filter.places - 1);
    before := Side.{
        nearest = frames.samples + frame * frames.channels,
        stride = -frames.channels,
        count = min(frame + 1, filter.reach),
        row = filter.rows + row * filter.reach,
        part = cast(float32) (place - row)
    };
    before.next_row = before.row + filter.reach;
    after := Side.{
        nearest = before.nearest + frames.channels,
        stride = frames.channels,
        count = min(frames.count - frame - 1, filter.reach),
        row = filter.rows + (filter.places - row) * filter.reach,
        part = before.part
    };
    after.next_row = after.row - filter.reach;

    channel := 0;
    while channel + 1 < frames.channels {
        pair: [2] float32;
        add_side(*pair, before, channel);
        add_side(*pair, after, channel);
        target[channel] = pair[0];
        target[channel + 1] = pair[1];
        channel += 2;
    }
    if channel < frames.channels {
        single: [1] float32;
        add_side(*single, before, channel);
        add_side(*single, after, channel);
        target[channel] = single[0];
    }
}

CROSSINGS :: 24;
PLACES :: 256;

VECTORIZE :: #run use_vectors();

RATE_UNIT :: 300;
STEPS_44100 :: 44100 / RATE_UNIT;
STEPS_48000 :: 48000 / RATE_UNIT;
DOWN_REACH :: (CROSSINGS * STEPS_48000 + STEPS_44100 - 1) / STEPS_44100;
DOWN_STRIDE :: (DOWN_REACH + LANES - 1) / LANES * LANES;

exact_filter :: (input, output, part: float64) -> Filter {
    #if VECTORIZE {
        if input == 44100 && output == 48000 && on_row(part) return .{UP.data, STEPS_48000, CROSSINGS};
        if input == 48000 && output == 44100 && on_row(part) return .{DOWN.data, STEPS_44100, DOWN_STRIDE};
    }
    return .{};
}

exact_step :: (filter: Filter) -> s64 {
    #if VECTORIZE {
        if filter.rows == UP.data return STEPS_44100;
        if filter.rows == DOWN.data return STEPS_48000;
    }
    return 0;
}

vector_frame :: (frames: Frames, frame: s64, fraction: float64, filter: Filter, target: *float32, $channels: s64) {
    if frame + 1 < filter.reach || frames.count - frame - 1 < filter.reach {
        scalar_frame(frames, frame, fraction, filter, target);
        return;
    }
    center := frames.samples + frame * channels;
    if fraction == 0 && filter.rows == ROWS_OF_WIDTH_ONE.data {
        target[0] = center[0];
        #if channels == 2 target[1] = center[1];
        return;
    }
    place := fraction * filter.places;
    row := min(cast(s64) place, filter.places - 1);
    part := cast(float32) (place - row);
    if filter.reach % LANES == 0 && part == 0 sum_frame(center, filter, row, 0, target, channels, .ON_ROW);
    else if filter.reach % LANES == 0 && fraction == 0.5 sum_frame(center, filter, row, part, target, channels, .MIDPOINT);
    else sum_frame(center, filter, row, part, target, channels, .BETWEEN_ROWS);
}

exact_frames :: (resampler: *Resampler, target: *float32, ready: s64, wanted: s64, step: s64, $channels: s64) -> s64 {
    using resampler;
    row := cast(s64) (part / RATE_UNIT);
    count := 0;
    while count < wanted && frame < ready {
        if frame + 1 >= filter.reach && kept.count - frame - 1 >= filter.reach {
            sum_frame(kept.samples + frame * channels, filter, row, 0, target, channels, .ON_ROW);
        } else scalar_frame(kept, frame, cast(float64) row / filter.places, filter, target);
        target += channels;
        count += 1;
        row += step;
        while row >= filter.places {
            row -= filter.places;
            frame += 1;
        }
    }
    part = cast(float64) (row * RATE_UNIT);
    return count;
}

#scope_file

UP :: #run exact_rows(STEPS_48000, CROSSINGS);
DOWN :: #run exact_rows(STEPS_44100, DOWN_STRIDE);

on_row :: (part: float64) -> bool {
    return part == cast(s64) (part / RATE_UNIT) * RATE_UNIT;
}

exact_rows :: ($places: s64, $reach: s64) -> [(places + 1) * reach] float32 {
    rows: [(places + 1) * reach] float32;
    for row: 0..places for 0..reach - 1 {
        rows[row * reach + it] = cast(float32) (filter_at(row + it * places, STEPS_48000) * places / STEPS_48000);
    }
    return rows;
}

#import "Basic";
#import "Math";
Compiler :: #import "Compiler";
SIMD :: #import "Extensions/SIMD";

use_vectors :: () -> bool {
    options := Compiler.get_build_options();
    has_checks := options.array_bounds_check != .OFF || options.null_pointer_check != .OFF;
    level := options.llvm_options.bitcode_optimization_setting;
    inlines_vectors := level == .O2 || (level == .O3 && !options.llvm_options.disable_inlining);
    return options.optimization_level == .RELEASE && !has_checks && inlines_vectors;
}

LANES :: 4;
PLACES_OF_SHORT_ROWS :: 64;
WINDOW_SHAPE :: 8.0;
FILTER :: #run make_filter();
ROWS_OF_WIDTH_ONE :: #run make_rows_of_width_one();
WINDOW_PLACES :: 512;
WINDOW :: #run make_window();

Side :: struct {
    nearest: *float32;
    stride: s64;
    count: s64;
    row, next_row: *float32;
    part: float32;
}

shape_of :: (width: float64, most_reach: s64) -> Filter {
    reach := cast(s64) min(ceil(CROSSINGS * width), cast(float64) most_reach);
    return .{places = cast(s64) ceil(PLACES / width), reach = reach};
}

fill_rows :: (filter: Filter, width: float64, weights: *float32) {
    volume := cast(float32) (1 / width);
    target := filter.rows;
    for row: 0..filter.places {
        for 0..filter.reach - 1 {
            place := (cast(float64) row / filter.places + it) * PLACES / width;
            whole := cast(s64) place;
            if whole < CROSSINGS * PLACES {
                part := cast(float32) (place - whole);
                target.* = (weights[whole] + (weights[whole + 1] - weights[whole]) * part) * volume;
            } else {
                target.* = 0;
            }
            target += 1;
        }
    }
}

shorten :: (filter: Filter, long_reach: float64) #no_abc {
    weights := filter.rows;
    side := cast(float64) weights[0] / 2;
    for row: 0..filter.places {
        for 0..filter.reach - 1 {
            distance := cast(float64) row / filter.places + it;
            weights[it] *= read_window(distance / filter.reach) / read_window(distance / long_reach);
            if row side += weights[it];
        }
        weights += filter.reach;
    }
    volume := cast(float32) (filter.places / (2 * side));
    for 0..(filter.places + 1) * filter.reach - 1 filter.rows[it] *= volume;
}

read_window :: inline (x: float64) -> float32 #no_abc {
    values := WINDOW.data;
    place := x * WINDOW_PLACES;
    whole := min(cast(s64) place, WINDOW_PLACES - 1);
    return values[whole] + (values[whole + 1] - values[whole]) * cast(float32) (place - whole);
}

Phase :: enum { ON_ROW; MIDPOINT; BETWEEN_ROWS; }

sum_frame :: (center: *float32, filter: Filter, row: s64, part: float32, target: *float32, $channels: s64, $phase: Phase) #no_abc {
    using SIMD;
    reach := filter.reach;
    before := filter.rows + row * reach;
    after := filter.rows + (filter.places - row) * reach;
    past_near, past_far, future_near, future_far: f32x4;
    for 0..reach / LANES - 1 {
        i := it * LANES;
        past := center - i * channels;
        future := center + (i + 1) * channels;
        past_weights := load(f32x4, before + i);
        #if phase != .ON_ROW {
            past_weights = past_weights + (load(f32x4, before + reach + i) - past_weights) * part;
        }
        future_weights := past_weights;
        #if phase != .MIDPOINT {
            future_weights = load(f32x4, after + i);
            #if phase == .BETWEEN_ROWS future_weights = future_weights + (load(f32x4, after - reach + i) - future_weights) * part;
        }
        #if channels == 1 {
            past_near = past_near + load(f32x4, past - 3) * shuffle(past_weights, .[3, 2, 1, 0]);
            future_near = future_near + load(f32x4, future) * future_weights;
        } else {
            past_near = past_near + load(f32x4, past - 2) * shuffle(past_weights, .[1, 1, 0, 0]);
            past_far = past_far + load(f32x4, past - 6) * shuffle(past_weights, .[3, 3, 2, 2]);
            future_near = future_near + load(f32x4, future) * shuffle(future_weights, .[0, 0, 1, 1]);
            future_far = future_far + load(f32x4, future + 4) * shuffle(future_weights, .[2, 2, 3, 3]);
        }
    }
    sum := (past_near + past_far) + (future_near + future_far);
    left, right := sum[0] + sum[2], sum[1] + sum[3];
    #if phase == .BETWEEN_ROWS for reach - (reach % LANES)..reach - 1 {
        a := before[it] + (before[it + reach] - before[it]) * part;
        b := after[it] + (after[it - reach] - after[it]) * part;
        past := center - it * channels;
        future := center + (it + 1) * channels;
        left += past[0] * a + future[0] * b;
        #if channels == 2 right += past[1] * a + future[1] * b;
    }
    #if channels == 1 target[0] = left + right;
    else {
        target[0] = left;
        target[1] = right;
    }
}

add_side :: inline (sums: *[$CHANNELS] float32, side: Side, channel: s64) #no_abc {
    samples1 := side.nearest + channel;
    stride, row, next_row, part := side.stride, side.row, side.next_row, side.part;
    left := sums.data[0];
    #if CHANNELS == 2 right := sums.data[1];
    for 1..side.count / LANES {
        weight1 := row[0] + (next_row[0] - row[0]) * part;
        weight2 := row[1] + (next_row[1] - row[1]) * part;
        weight3 := row[2] + (next_row[2] - row[2]) * part;
        weight4 := row[3] + (next_row[3] - row[3]) * part;
        samples2 := samples1 + stride;
        samples3 := samples2 + stride;
        samples4 := samples3 + stride;
        left += samples1[0] * weight1 + samples2[0] * weight2 + samples3[0] * weight3 + samples4[0] * weight4;
        #if CHANNELS == 2 right += samples1[1] * weight1 + samples2[1] * weight2 + samples3[1] * weight3 + samples4[1] * weight4;
        samples1 = samples4 + stride;
        row += LANES;
        next_row += LANES;
    }
    for 0..side.count % LANES - 1 {
        weight := row[it] + (next_row[it] - row[it]) * part;
        left += samples1[0] * weight;
        #if CHANNELS == 2 right += samples1[1] * weight;
        samples1 += stride;
    }
    sums.data[0] = left;
    #if CHANNELS == 2 sums.data[1] = right;
}

make_filter :: () -> [CROSSINGS * PLACES + 1] float32 {
    filter: [CROSSINGS * PLACES + 1] float32;
    for * filter it.* = cast(float32) filter_at(it_index);
    return filter;
}

make_window :: () -> [WINDOW_PLACES + 1] float32 {
    values: [WINDOW_PLACES + 1] float32;
    for * values it.* = cast(float32) window(cast(float64) it_index / WINDOW_PLACES);
    return values;
}

make_rows_of_width_one :: () -> [(PLACES + 1) * CROSSINGS] float32 {
    rows: [(PLACES + 1) * CROSSINGS] float32;
    weights := make_filter();
    filter := shape_of(1, CROSSINGS);
    filter.rows = rows.data;
    fill_rows(filter, 1, weights.data);
    return rows;
}

filter_at :: (place: s64, places := PLACES) -> float64 {
    if !place return 1;
    if place % places == 0 || place > CROSSINGS * places return 0;
    angle := PI * place / places;
    return sin(angle) / angle * window(cast(float64) place / (CROSSINGS * places));
}

window :: (x: float64) -> float64 {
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
