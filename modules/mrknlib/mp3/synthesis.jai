#scope_module

ROW :: 64;
HISTORY :: 15;

synthesize :: (rows: *float32, spectrum: *float32, slots: s64, frame_channels: s64, samples: *float32, channels: s64) {
    for 0..frame_channels - 1 transform_slots(spectrum + it * LINES, slots);
    right := ifx frame_channels == 1 then 0 else LINES;
    for 0..slots / 2 - 1 enter_two_slots(rows + it * 2 * ROW, spectrum + it * 2, right);
    for 0..slots / 2 - 1 {
        output := samples + it * 2 * BANDS * channels;
        if channels == 1 write_two_slots(rows + it * 2 * ROW, output, 1);
        else write_two_slots(rows + it * 2 * ROW, output, 2);
    }
    memcpy(rows, rows + slots * ROW, HISTORY * ROW * size_of(float32));
}

#scope_file

LANES :: 4;

transform_slots :: (spectrum: *float32, slots: s64) {
    done := 0;
    while done + LANES <= slots {
        transform_lanes(spectrum + done, LANES);
        done += LANES;
    }
    if done < slots transform_lanes(spectrum + done, 2);
}

transform_lanes :: (lines: *float32, $lanes: s64) {
    FACTORS :: [3] float32.[
        .[10.190008, 0.500603, 0.5024193], .[3.4076085, 0.50547093, 0.5224986],
        .[2.057781, 0.5154473, 0.56694406], .[1.4841646, 0.5310426, 0.6468218],
        .[1.1694399, 0.5531039, 0.7881546], .[0.9725682, 0.582935, 1.0606776],
        .[0.8393496, 0.6225041, 1.7224472], .[0.7445363, 0.6748083, 5.1011486]
    ];
    parts: [4][8][lanes] float32 = ---;
    for 0..7 {
        first, second := lines + it * SLOTS, lines + (15 - it) * SLOTS;
        third, fourth := lines + (16 + it) * SLOTS, lines + (31 - it) * SLOTS;
        inner, outer, last := FACTORS[it][0], FACTORS[it][1], FACTORS[it][2];
        for lane: 0..lanes - 1 {
            a := first[lane] + fourth[lane];
            b := second[lane] + third[lane];
            c := (second[lane] - third[lane]) * inner;
            d := (first[lane] - fourth[lane]) * outer;
            parts[0][it][lane] = a + b;
            parts[1][it][lane] = (a - b) * last;
            parts[2][it][lane] = d + c;
            parts[3][it][lane] = (d - c) * last;
        }
    }
    for * parts transform_eight(xx it, lanes);

    output := lines;
    for 0..6 {
        for lane: 0..lanes - 1 {
            shared := parts[3][it][lane] + parts[3][it + 1][lane];
            output[lane] = parts[0][it][lane];
            output[lane + SLOTS] = parts[2][it][lane] + shared;
            output[lane + SLOTS * 2] = parts[1][it][lane] + parts[1][it + 1][lane];
            output[lane + SLOTS * 3] = parts[2][it + 1][lane] + shared;
        }
        output += SLOTS * 4;
    }
    for lane: 0..lanes - 1 {
        output[lane] = parts[0][7][lane];
        output[lane + SLOTS] = parts[2][7][lane] + parts[3][7][lane];
        output[lane + SLOTS * 2] = parts[1][7][lane];
        output[lane + SLOTS * 3] = parts[3][7][lane];
    }
}

transform_eight :: inline (values: *float32, $lanes: s64) {
    ROOT_HALF :: 0.70710677;
    TURN :: 0.19891237;
    DOUBLE_TURN :: 0.38268343;
    for lane: 0..lanes - 1 {
        row := values + lane;
        x0, x1, x2, x3 := row[0], row[lanes], row[2 * lanes], row[3 * lanes];
        x4, x5, x6, x7 := row[4 * lanes], row[5 * lanes], row[6 * lanes], row[7 * lanes];
        s0, d0 := x0 + x7, x0 - x7;
        s1, d1 := x1 + x6, x1 - x6;
        s2, d2 := x2 + x5, x2 - x5;
        s3, d3 := x3 + x4, x3 - x4;

        a0, a3 := s0 + s3, s0 - s3;
        a1, a2 := s1 + s2, s1 - s2;
        a2 = (a2 + a3) * ROOT_HALF;

        b0 := d3 + d2;
        b1 := (d2 + d1) * ROOT_HALF;
        b2 := d1 + d0;
        b0 -= b2 * TURN;
        b2 += b0 * DOUBLE_TURN;
        b0 -= b2 * TURN;
        low, high := d0 - b1, d0 + b1;

        row[0] = a0 + a1;
        row[lanes] = (high + b2) * 0.5097956;
        row[2 * lanes] = (a3 + a2) * 0.5411961;
        row[3 * lanes] = (low - b0) * 0.6013449;
        row[4 * lanes] = (a0 - a1) * ROOT_HALF;
        row[5 * lanes] = (low + b0) * 0.8999762;
        row[6 * lanes] = (a3 - a2) * 1.306563;
        row[7 * lanes] = (high - b2) * 2.5629156;
    }
}

WINDOW :: [16] float32.[
    .[-1, 26, -31, 208, 218, 401, -519, 2063, 2000, 4788, -5517, 7134, 5959, 35640, -39336, 74992],
    .[-1, 24, -35, 202, 222, 347, -581, 2080, 1952, 4425, -5879, 7640, 5288, 33791, -41176, 74856],
    .[-1, 21, -38, 196, 225, 294, -645, 2087, 1893, 4063, -6237, 8092, 4561, 31947, -43006, 74630],
    .[-1, 19, -41, 190, 227, 244, -711, 2085, 1822, 3705, -6589, 8492, 3776, 30112, -44821, 74313],
    .[-1, 17, -45, 183, 228, 197, -779, 2075, 1739, 3351, -6935, 8840, 2935, 28289, -46617, 73908],
    .[-1, 16, -49, 176, 228, 153, -848, 2057, 1644, 3004, -7271, 9139, 2037, 26482, -48390, 73415],
    .[-2, 14, -53, 169, 227, 111, -919, 2032, 1535, 2663, -7597, 9389, 1082, 24694, -50137, 72835],
    .[-2, 13, -58, 161, 224, 72, -991, 2001, 1414, 2330, -7910, 9592, 70, 22929, -51853, 72169],
    .[-2, 11, -63, 154, 221, 36, -1064, 1962, 1280, 2006, -8209, 9750, -998, 21189, -53534, 71420],
    .[-2, 10, -68, 147, 215, 2, -1137, 1919, 1131, 1692, -8491, 9863, -2122, 19478, -55178, 70590],
    .[-3, 9, -73, 139, 208, -29, -1210, 1870, 970, 1388, -8755, 9935, -3300, 17799, -56778, 69679],
    .[-3, 8, -79, 132, 200, -57, -1283, 1817, 794, 1095, -8998, 9966, -4533, 16155, -58333, 68692],
    .[-4, 7, -85, 125, 189, -83, -1356, 1759, 605, 814, -9219, 9959, -5818, 14548, -59838, 67629],
    .[-4, 7, -91, 117, 177, -106, -1428, 1698, 402, 545, -9416, 9916, -7154, 12980, -61289, 66494],
    .[-5, 6, -97, 111, 163, -127, -1498, 1634, 185, 288, -9585, 9838, -8540, 11455, -62684, 65290],
];

enter_two_slots :: (rows: *float32, left: *float32, right_offset: s64) {
    newest := rows + HISTORY * ROW;
    enter_lanes(newest + LANES * 15, left + 16 * SLOTS, left, right_offset);
    enter_lanes(newest + LANES * 31, left + 16 * SLOTS + 1, left + 1, right_offset);
    for 0..14 {
        low, high := left + (1 + it) * SLOTS, left + (31 - it) * SLOTS;
        lanes := newest + it * LANES;
        enter_lanes(lanes, high, high + 1, right_offset);
        lanes[ROW] = low[1];
        lanes[ROW + 1] = low[right_offset + 1];
        lanes[2 - ROW] = low[0];
        lanes[3 - ROW] = low[right_offset];
    }
}

write_two_slots :: (rows: *float32, samples: *float32, $channels: s64) {
    for 0..channels - 1 {
        write_middle_pair(samples + it, channels, rows + LANES * 15 + it);
        write_middle_pair(samples + it + BANDS * channels, channels, rows + LANES * 15 + ROW + it);
    }
    for 0..14 {
        first, second := apply_window(rows + HISTORY * ROW + it * LANES, WINDOW[14 - it].data);
        for channel: 0..channels - 1 {
            output := samples + channel;
            output[(15 - it) * channels] = first[channel];
            output[(17 + it) * channels] = second[channel];
            output[(47 - it) * channels] = first[channel + 2];
            output[(49 + it) * channels] = second[channel + 2];
        }
    }
}

enter_lanes :: inline (lanes: *float32, first: *float32, second: *float32, right_offset: s64) {
    lanes[0] = first[0];
    lanes[1] = first[right_offset];
    lanes[2] = second[0];
    lanes[3] = second[right_offset];
}

apply_window :: inline (newest: *float32, window: *float32) -> first: [4] float32, second: [4] float32 {
    first, second: [4] float32;
    near, far := newest, newest - HISTORY * ROW;
    for 0..3 {
        w0, w1, w2, w3 := window[4 * it], window[4 * it + 1], window[4 * it + 2], window[4 * it + 3];
        for lane: 0..3 first[lane] += near[lane] * w0 - far[lane] * w1;
        for lane: 0..3 first[lane] += far[lane + ROW] * w3 - near[lane - ROW] * w2;
        near -= 2 * ROW;
        far += 2 * ROW;
    }
    near = newest;
    far = newest - HISTORY * ROW;
    for 0..3 {
        w0, w1, w2, w3 := window[4 * it], window[4 * it + 1], window[4 * it + 2], window[4 * it + 3];
        for lane: 0..3 second[lane] += near[lane] * w1 + far[lane] * w0;
        for lane: 0..3 second[lane] += near[lane - ROW] * w3 + far[lane + ROW] * w2;
        near -= 2 * ROW;
        far += 2 * ROW;
    }
    for * first it.* = to_sample(it.*);
    for * second it.* = to_sample(it.*);
    return first, second;
}

write_middle_pair :: (samples: *float32, channels: s64, rows: *float32) {
    value := (rows[14 * ROW] - rows[0]) * 29.0;
    value += (rows[ROW] + rows[13 * ROW]) * 213.0;
    value += (rows[12 * ROW] - rows[2 * ROW]) * 459.0;
    value += (rows[3 * ROW] + rows[11 * ROW]) * 2037.0;
    value += (rows[10 * ROW] - rows[4 * ROW]) * 5153.0;
    value += (rows[5 * ROW] + rows[9 * ROW]) * 6574.0;
    value += (rows[8 * ROW] - rows[6 * ROW]) * 37489.0;
    value += rows[7 * ROW] * 75038.0;
    samples[0] = to_sample(value);

    later := rows + 2;
    value = later[14 * ROW] * 104.0;
    value += later[12 * ROW] * 1567.0;
    value += later[10 * ROW] * 9727.0;
    value += later[8 * ROW] * 64019.0;
    value += later[6 * ROW] * -9975.0;
    value += later[4 * ROW] * -45.0;
    value += later[2 * ROW] * 146.0;
    value += later[0] * -5.0;
    samples[16 * channels] = to_sample(value);
}

to_sample :: inline (value: float32) -> float32 {
    FULL_SCALE :: 32768.0;
    return min(max(value * (1.0 / FULL_SCALE), -1.0), 1.0);
}

#import "Basic";
