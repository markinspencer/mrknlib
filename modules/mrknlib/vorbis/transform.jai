#scope_module

Transform :: struct {
    size: s64;
    turns: [] float32;
    mirror_turns: [] float32;
    last_turns: [] float32;
    places: [] u16;
    window: [] float32;
}

prepare_transform :: (transform: *Transform, size: s64, memory: *Memory) {
    transform.size = size;
    transform.turns = take_array(memory, float32, size / 2);
    transform.mirror_turns = take_array(memory, float32, size / 4);
    transform.last_turns = take_array(memory, float32, size / 2);
    transform.places = take_array(memory, u16, size / 8);
    transform.window = take_array(memory, float32, size / 2);
    if memory.ran_out return;

    for 0..size / 4 - 1 {
        set_turn(transform.turns.data + it * 2, angle_of(4 * it, 1, size), -1.0);
        set_turn(transform.last_turns.data + it * 2, angle_of(2 * it + 1, 2, size), 1.0);
    }
    for * transform.last_turns it.* *= 0.5;
    for 0..size / 8 - 1 set_turn(transform.mirror_turns.data + it * 2, angle_of(2 * (2 * it + 1), 1, size), -1.0);
    place_bits := bits_to_hold(size / 8 - 1);
    for * transform.places it.* = cast(u16) (reversed_bits(it_index, place_bits) * 4);
    for * transform.window it.* = window_at(it_index, size / 2);
}

to_time :: (transform: *Transform, lines: *float32, work: *float32) {
    size := transform.size;
    turns := transform.turns.data;
    fold_spectrum(lines, work, turns, size);
    separate_halves(work, lines, turns, size);
    LAST_SPAN :: 16;
    span := size / 4;
    while span > LAST_SPAN {
        turn_spans(lines, turns, size, span);
        span /= 2;
    }
    turn_last_spans(lines, turns[size / 8], size);
    reorder(lines, work, transform.places);
    turn_mirrored(work, transform.mirror_turns.data, size);
    turn_to_samples(work, lines, transform.last_turns.data, size);
}

#scope_file

HALF_TURN: float32 : 3.1415927;

angle_of :: (numerator: s64, denominator: s64, size: s64) -> float32 {
    return cast(float32) numerator * HALF_TURN / cast(float32) size / cast(float32) denominator;
}

set_turn :: (turn: *float32, angle: float32, direction: float32) {
    turn[0] = cast(float32) cos(cast(float64) angle);
    turn[1] = cast(float32) sin(cast(float64) angle) * direction;
}

window_at :: (sample: s64, count: s64) -> float32 {
    quarter_turn := 0.5 * cast(float64) HALF_TURN;
    rise := cast(float32) sin((cast(float64) sample + 0.5) / cast(float64) count * 0.5 * cast(float64) HALF_TURN);
    return cast(float32) sin(quarter_turn * cast(float64) (rise * rise));
}

reversed_bits :: (value: s64, count: s64) -> s64 {
    result := 0;
    for 0..count - 1 if value & (1 << it) result |= 1 << (count - 1 - it);
    return result;
}

fold_spectrum :: (lines: *float32, folded: *float32, turns: *float32, size: s64) {
    half, quarter := size / 2, size / 4;
    for 0..size / 8 - 1 {
        turn := turns + 2 * it;
        first, second := lines[4 * it], lines[4 * it + 2];
        to := folded + half - 2 - 2 * it;
        to[1] = first * turn[0] - second * turn[1];
        to[0] = first * turn[1] + second * turn[0];

        turn += quarter;
        first, second = -lines[half - 1 - 4 * it], -lines[half - 3 - 4 * it];
        to -= quarter;
        to[1] = first * turn[0] - second * turn[1];
        to[0] = first * turn[1] + second * turn[0];
    }
}

separate_halves :: (from: *float32, to: *float32, turns: *float32, size: s64) {
    half, quarter := size / 2, size / 4;
    for 0..size / 8 - 1 {
        turn := turns + half - 4 - 4 * it;
        low, high := from + 2 * it, from + quarter + 2 * it;
        real, imaginary := high[0] - low[0], high[1] - low[1];
        to[quarter + 2 * it] = high[0] + low[0];
        to[quarter + 2 * it + 1] = high[1] + low[1];
        to[2 * it] = real * turn[0] + imaginary * turn[1];
        to[2 * it + 1] = imaginary * turn[0] - real * turn[1];
    }
}

turn_spans :: (lines: *float32, turns: *float32, size: s64, span: s64) {
    turn_step := 2 * size / span;
    end := lines + size / 2;
    while end > lines {
        high, low := end, end - span / 2;
        turn := turns;
        for 1..span / 4 {
            high -= 2;
            low -= 2;
            real, imaginary := high[1] - low[1], high[0] - low[0];
            high[1] += low[1];
            high[0] += low[0];
            low[1] = real * turn[0] - imaginary * turn[1];
            low[0] = imaginary * turn[0] + real * turn[1];
            turn += turn_step;
        }
        end -= span;
    }
}

turn_last_spans :: (lines: *float32, eighth_turn: float32, size: s64) {
    end := lines + size / 2;
    while end > lines {
        z := end - 16;
        turn_sixteen(z, eighth_turn);
        turn_eight(z + 8);
        turn_eight(z);
        end = z;
    }
}

turn_sixteen :: inline (z: *float32, eighth_turn: float32) {
    real_0, imaginary_0 := z[15] - z[7], z[14] - z[6];
    real_1, imaginary_1 := z[13] - z[5], z[12] - z[4];
    real_2, imaginary_2 := z[11] - z[3], z[10] - z[2];
    real_3, imaginary_3 := z[9] - z[1], z[8] - z[0];
    for 8..15 z[it] += z[it - 8];
    z[7] = real_0;
    z[6] = imaginary_0;
    z[5] = (real_1 + imaginary_1) * eighth_turn;
    z[4] = (imaginary_1 - real_1) * eighth_turn;
    z[3] = imaginary_2;
    z[2] = -real_2;
    z[1] = (imaginary_3 - real_3) * eighth_turn;
    z[0] = (real_3 + imaginary_3) * -eighth_turn;
}

turn_eight :: inline (z: *float32) {
    real_0, real_1 := z[7] - z[3], z[5] - z[1];
    imaginary_0, imaginary_1 := z[6] - z[2], z[4] - z[0];
    real_sum_0, real_sum_1 := z[7] + z[3], z[5] + z[1];
    imaginary_sum_0, imaginary_sum_1 := z[6] + z[2], z[4] + z[0];
    z[7] = real_sum_0 + real_sum_1;
    z[6] = imaginary_sum_0 + imaginary_sum_1;
    z[5] = real_sum_0 - real_sum_1;
    z[4] = imaginary_sum_0 - imaginary_sum_1;
    z[3] = real_0 + imaginary_1;
    z[2] = imaginary_0 - real_1;
    z[1] = real_0 - imaginary_1;
    z[0] = imaginary_0 + real_1;
}

reorder :: (from: *float32, to: *float32, places: [] u16) {
    quarter := places.count * 2;
    for places {
        source := from + it;
        low := to + quarter - 2 - 2 * it_index;
        high := low + quarter;
        high[1] = source[0];
        high[0] = source[1];
        low[1] = source[2];
        low[0] = source[3];
    }
}

turn_mirrored :: (lines: *float32, turns: *float32, size: s64) {
    for 0..size / 8 - 1 {
        low := lines + 2 * it;
        high := lines + size / 2 - 2 - 2 * it;
        turn := turns + 2 * it;
        real, imaginary := low[0] - high[0], low[1] + high[1];
        turned_0 := turn[1] * real + turn[0] * imaginary;
        turned_1 := turn[1] * imaginary - turn[0] * real;
        sum, difference := low[0] + high[0], low[1] - high[1];
        low[0] = sum + turned_0;
        low[1] = difference + turned_1;
        high[0] = sum - turned_0;
        high[1] = turned_1 - difference;
    }
}

turn_to_samples :: (lines: *float32, samples: *float32, turns: *float32, size: s64) {
    quarter := size / 4;
    for 0..quarter - 1 {
        from := 2 * (quarter - 1 - it);
        real, imaginary := lines[from], lines[from + 1];
        turn := turns + from;
        samples[it] = real * turn[1] - imaginary * turn[0];
        samples[quarter + it] = -real * turn[0] - imaginary * turn[1];
    }
}

#import "Math";
