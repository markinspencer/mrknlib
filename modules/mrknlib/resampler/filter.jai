Frames :: struct {
    samples: *float32;
    count: s64;
    channels: s64;
}

filter_frame :: (frames: Frames, frame: s64, fraction: float64, width: float64, target: *float32) {
    before := Side.{frames.samples + frame * frames.channels, -frames.channels, frame + 1, fraction};
    after := Side.{before.nearest + frames.channels, frames.channels, frames.count - frame - 1, 1 - fraction};
    channel := 0;
    while channel < frames.channels {
        if channel + 1 < frames.channels {
            pair := filter_sides(before, after, width, 2);
            target[channel] = pair[0];
            target[channel + 1] = pair[1];
        } else {
            single := filter_sides(before, after, width, 1);
            target[channel] = single[0];
        }
        before.nearest += 2;
        after.nearest += 2;
        channel += 2;
    }
}

reach_of :: inline (width: float64) -> frames: float64 {
    return CROSSINGS * width;
}

CROSSINGS :: 24;

#scope_file

#import "Basic";
#import "Math";

PLACES :: 256;
WINDOW_SHAPE :: 8.0;
FILTER :: #run make_filter();
FILTER_ROWS :: #run make_filter_rows();

Side :: struct {
    nearest: *float32;
    stride: s64;
    count: s64;
    distance: float64;
}

filter_sides :: inline (before: Side, after: Side, width: float64, $CHANNELS: s64) -> [CHANNELS] float32 {
    sums: [CHANNELS] float32;
    if width == 1 && before.count >= CROSSINGS && after.count >= CROSSINGS {
        add_whole_side(*sums, before);
        add_whole_side(*sums, after);
        return sums;
    }
    add_side(*sums, before, width);
    add_side(*sums, after, width);
    for * sums it.* *= cast(float32) (1 / width);
    return sums;
}

add_whole_side :: inline (sums: *[$CHANNELS] float32, side: Side) {
    place := side.distance * PLACES;
    whole_place := cast(s64) place;
    part := cast(float32) (place - whole_place);
    row := FILTER_ROWS[whole_place].data;
    next_row := row + CROSSINGS;
    weights: [CROSSINGS] float32 = ---;
    for 0..CROSSINGS - 1 weights.data[it] = row[it] + (next_row[it] - row[it]) * part;

    LANES :: 4;
    left1, left2, left3, left4: float32;
    right1, right2, right3, right4: float32;
    samples1, weight := side.nearest, weights.data;
    for 1..CROSSINGS / LANES {
        samples2 := samples1 + side.stride;
        samples3 := samples2 + side.stride;
        samples4 := samples3 + side.stride;
        left1 += samples1[0] * weight[0];
        left2 += samples2[0] * weight[1];
        left3 += samples3[0] * weight[2];
        left4 += samples4[0] * weight[3];
        #if CHANNELS == 2 {
            right1 += samples1[1] * weight[0];
            right2 += samples2[1] * weight[1];
            right3 += samples3[1] * weight[2];
            right4 += samples4[1] * weight[3];
        }
        samples1 = samples4 + side.stride;
        weight += LANES;
    }
    sums.data[0] += left1 + left2 + left3 + left4;
    #if CHANNELS == 2 sums.data[1] += right1 + right2 + right3 + right4;
}

add_side :: inline (sums: *[$CHANNELS] float32, side: Side, width: float64) {
    PART_BITS :: 32;
    PART_MASK :: 0xffff_ffff;
    PART_SIZE :: 4294967296.0;
    END :: (CROSSINGS * PLACES) << PART_BITS;

    samples, filter := side.nearest, FILTER.data;
    spacing := cast(s64) (PLACES * PART_SIZE / width);
    distance := cast(s64) (side.distance * PLACES * PART_SIZE / width);
    most_frames := cast(s64) reach_of(width) + 1;
    end := min(distance + min(side.count, most_frames) * spacing, END);
    while distance < end {
        weights := filter + (distance >> PART_BITS);
        part := (cast(float32) (distance & PART_MASK)) * (1 / PART_SIZE);
        weight := weights[0] + (weights[1] - weights[0]) * part;
        sums.data[0] += samples[0] * weight;
        #if CHANNELS == 2 sums.data[1] += samples[1] * weight;
        samples += side.stride;
        distance += spacing;
    }
}

make_filter :: () -> [CROSSINGS * PLACES + 1] float32 {
    filter: [CROSSINGS * PLACES + 1] float32;
    for * filter it.* = cast(float32) filter_at(it_index);
    return filter;
}

make_filter_rows :: () -> [PLACES + 2][CROSSINGS] float32 {
    rows: [PLACES + 2][CROSSINGS] float32;
    for * row, place: rows for * row.* it.* = cast(float32) filter_at(it_index * PLACES + place);
    return rows;
}

filter_at :: (place: s64) -> float64 {
    if !place return 1;
    if place % PLACES == 0 || place > CROSSINGS * PLACES return 0;
    angle := PI * place / PLACES;
    return sin(angle) / angle * window(cast(float64) place / (CROSSINGS * PLACES));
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
