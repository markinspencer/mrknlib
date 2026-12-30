#import "Basic";
#import "Math";
resampler :: #import "mrknlib/resampler";

VOLUME :: 0.5;
MOST_DIFFERENCE :: VOLUME / 500;

require :: (condition: bool, format: string, args: ..Any) {
    if condition return;
    print("FAIL %\n", tprint(format, ..args));
    exit(1);
}

refuse_memory :: (mode: Allocator_Mode, size: s64, old_size: s64, old_memory: *void, data: *void) -> *void {
    require(false, "the resampler asks for % bytes while it runs", size);
    return null;
}

convert :: (state: *resampler.Resampler, input: [] float32, output: [] float32, input_ends: bool) -> taken: s64, given: s64 {
    push_allocator(Allocator.{refuse_memory, null});
    taken, given := resampler.convert(state, input, output, input_ends);
    return taken, given;
}

Rates :: struct {
    input, output: s64;
}

frames_after :: (rates: Rates, input_frames: s64) -> s64 {
    return (input_frames * rates.output + rates.input - 1) / rates.input;
}

converted :: (input: [] float32, channels: s64, rates: Rates, taken_at_once: s64, given_at_once: s64) -> [] float32 {
    state, error := resampler.open(channels, xx rates.input, xx rates.output);
    require(!error, error);
    defer resampler.close(*state);
    frame_count := input.count / channels;
    output := NewArray((frames_after(rates, frame_count) + given_at_once + 1) * channels, float32);
    first, count := 0, 0;
    while true {
        offered := min(taken_at_once, frame_count - first);
        taken, given := convert(*state, array_view(input, first * channels, offered * channels),
            array_view(output, count * channels, given_at_once * channels), first + offered == frame_count);
        require(taken <= offered && given <= given_at_once, "% of % frames are taken and % of % given", taken, offered, given, given_at_once);
        first += taken;
        count += given;
        if first == frame_count && given < given_at_once break;
        require(taken || given, "% stops after % frames", rates, count);
    }
    return array_view(output, 0, count * channels);
}

noise :: (count: s64) -> [] float32 {
    samples := NewArray(count, float32);
    state: u32 = 1;
    for * samples {
        state = state * 1664525 + 1013904223;
        it.* = cast(float32) (state >> 8) / (1 << 23) - 1;
    }
    return samples;
}

check_copies :: () {
    for channels: 1..3 for size: s64.[1, 7, 480, 5000] {
        input := noise(5000 * channels);
        output := converted(input, channels, .{1, 1}, size, 480);
        require(output.count == input.count, "equal rates give % samples instead of %", output.count, input.count);
        for output require(it == input[it_index], "equal rates change sample % from % to %", it_index, input[it_index], it);
    }
    print("Equal rates\n");
}

check_pieces :: () {
    for channels: 1..3 for rates: Rates.[.{1, 5}, .{44100, 48000}, .{48000, 44100}, .{10001, 10000}, .{37, 10}, .{40, 1}] {
        FRAMES :: 6001;
        input := noise(FRAMES * channels);
        whole := converted(input, channels, rates, FRAMES, 40000);
        expected := frames_after(rates, FRAMES);
        require(whole.count == expected * channels, "% gives % samples instead of % frames", rates, whole.count, expected);
        for size: s64.[1, 13, 700] {
            pieces := converted(input, channels, rates, size, 97);
            require(pieces.count == whole.count, "pieces of % frames give % samples instead of %", size, pieces.count, whole.count);
            for pieces require(abs(it - whole[it_index]) < 0.00001, "pieces of % frames give % instead of % at sample %", size, it, whole[it_index], it_index);
        }
        reset_temporary_storage();
    }
    print("Pieces\n");
}

check_frame_counts :: () {
    Case :: struct {
        rates: Rates;
        input_frames, output_frames: s64;
    }
    CASES :: Case.[
        .{.{48000, 44100}, 48000, 44100},
        .{.{44100, 48000}, 441, 480},
        .{.{44100, 48000}, 442, 482},
        .{.{8000, 44100}, 80, 441},
        .{.{192000, 44100}, 640, 147},
    ];
    for CASES for size: s64.[1, 13, 480, it.input_frames] {
        output := converted(noise(it.input_frames), 1, it.rates, size, 480);
        require(output.count == it.output_frames, "% frames in pieces of % and % give % frames instead of %",
            it.input_frames, size, it.rates, output.count, it.output_frames);
    }
    print("Numbers of frames\n");
}

check_long_stream :: (rates: Rates, frequency: s64) {
    SECONDS :: 60;
    SETTLED :: 100;
    input := NewArray(rates.input / frequency, float32);
    expected := NewArray(rates.output / 100, float32);
    for * input it.* = cast(float32) (VOLUME * sin(TAU * it_index / input.count));
    for * expected it.* = cast(float32) (VOLUME * sin(TAU * frequency * it_index / rates.output));
    state, error := resampler.open(1, xx rates.input, xx rates.output);
    require(!error, error);
    defer resampler.close(*state);

    input_frames, output_frames := rates.input * SECONDS, rates.output * SECONDS;
    output: [480] float32;
    first, count := 0, 0;
    while true {
        start := first % input.count;
        offered := min(input.count - start, input_frames - first);
        taken, given := convert(*state, array_view(input, start, offered), output, first + offered == input_frames);
        first += taken;
        for 0..given - 1 {
            frame := count + it;
            if frame < SETTLED || frame >= output_frames - SETTLED continue;
            wanted := expected[frame % expected.count];
            require(abs(output[it] - wanted) < MOST_DIFFERENCE, "% has % instead of % at frame %", rates, output[it], wanted, frame);
        }
        count += given;
        if first == input_frames && given < output.count break;
    }
    require(count == output_frames, "% gives % frames in % seconds instead of %", rates, count, SECONDS, output_frames);
}

check_long_streams :: () {
    check_long_stream(.{48000, 44100}, 1000);
    check_long_stream(.{44100, 48000}, 900);
    print("Long streams\n");
}

check_channels :: (channels: s64) {
    with_nan_prefix :: (mode: Allocator_Mode, size: s64, old_size: s64, old_memory: *void, data: *void) -> *void {
        original := cast(*Allocator) data;
        if old_memory {
            old_memory = cast(*u8) old_memory - 64;
            old_size += 64;
        }
        if size size += 64;
        prefix := cast(*u8) original.proc(mode, size, old_size, old_memory, original.data);
        if !prefix return null;
        memset(prefix, 255, 64);
        return prefix + 64;
    }
    original := context.allocator;
    push_allocator(.{with_nan_prefix, *original});
    FRAMES :: 2000;
    input := noise(FRAMES * channels);
    for rates: Rates.[.{44100, 48000}, .{48000, 44100}, .{48000, 44101}, .{1, 2}, .{3, 2}] {
        output := converted(input, channels, rates, 480, 480);
        for channel: 0..channels - 1 {
            single := NewArray(FRAMES, float32);
            for * single it.* = input[it_index * channels + channel];
            for converted(single, 1, rates, 480, 480) {
                found := output[it_index * channels + channel];
                require(abs(it - found) < 0.00001, "channel % has % instead of % at frame %", channel, found, it, it_index);
            }
        }
    }
}

check_tone :: (rates: Rates, part_of_limit: float64) {
    limit := min(rates.input, rates.output) / 2.0;
    frequency := part_of_limit * limit;
    input := NewArray(rates.input / 5 * 2, float32);
    for 0..input.count / 2 - 1 {
        input[it * 2] = cast(float32) (VOLUME * sin(TAU * frequency * it / rates.input));
        input[it * 2 + 1] = -input[it * 2];
    }
    output := converted(input, 2, rates, 480, 480);
    frames := output.count / 2;
    for frames / 4..frames * 3 / 4 {
        expected := ifx part_of_limit < 1 then VOLUME * sin(TAU * frequency * it / rates.output) else 0;
        difference := max(abs(output[it * 2] - expected), abs(output[it * 2 + 1] + expected));
        require(difference < MOST_DIFFERENCE, "a tone of % Hz with % differs by % at frame %", frequency, rates, difference, it);
    }
    array_free(input);
}

check_tones :: () {
    for rates: Rates.[.{44100, 48000}, .{48000, 44100}, .{48000, 44101}, .{8000, 48000}, .{48000, 8000}, .{96000, 44100}] {
        for part: float64.[0.01, 0.3, 0.6, 0.8, 0.9, 1.1, 1.3, 1.8] {
            exists_in_input := part * min(rates.input, rates.output) < rates.input;
            if exists_in_input check_tone(rates, part);
        }
    }
    print("Tones\n");
}

height_of_tone :: (ratio: float64, cycles_per_frame: float64) -> height: float64, difference: float64 {
    FRAMES :: 100;
    state, error := resampler.open(1, ratio, 1);
    require(!error, error);
    defer resampler.close(*state);
    input: [4096] float32;
    output: [FRAMES] float32;
    first, count := 0, 0;
    while count < FRAMES {
        for * input it.* = cast(float32) (VOLUME * cos(TAU * cycles_per_frame * (first + it_index)));
        taken, given := convert(*state, input, array_view(output, count), false);
        require(taken || given, "a ratio of % stops after % frames", ratio, count);
        first += taken;
        count += given;
    }
    height, difference: float64;
    for FRAMES / 2..FRAMES - 1 {
        height = max(height, abs(output[it]));
        difference = max(difference, abs(output[it] - VOLUME * cos(TAU * cycles_per_frame * ratio * it)));
    }
    return height, difference;
}

check_high_ratios :: () {
    EDGE :: 1.0 / 140;
    FILE_RATE :: 192000.0;
    for ratio: float64.[8.01, 16, 32, 100, 1000] {
        limit := 0.5 / ratio;
        tones, silent := 0, 0;
        for cycles: float64.[0, limit / 4, 500 / FILE_RATE, 4000 / FILE_RATE, 5000 / FILE_RATE, 8000 / FILE_RATE, 10000 / FILE_RATE,
            16000 / FILE_RATE, 19000 / FILE_RATE, 20000 / FILE_RATE, limit + EDGE, limit + EDGE * 1.7, limit * 2 + EDGE, 0.31, 0.499] {
            height, difference := height_of_tone(ratio, cycles);
            if cycles == 0 || cycles <= limit - EDGE {
                require(difference < MOST_DIFFERENCE, "a tone of % turns per frame differs by % at a ratio of %", cycles, difference, ratio);
                tones += 1;
            } else if cycles >= limit + EDGE {
                require(height < MOST_DIFFERENCE, "a tone of % turns per frame has the height % at a ratio of %", cycles, height, ratio);
                silent += 1;
            }
        }
        require(tones >= 1 && silent >= 8, "% tones and % silent tones are too few", tones, silent);
    }
    print("High ratios\n");
}

check_changing_rates :: () {
    FRAMES :: 20000;
    CYCLES_PER_FRAME :: 0.1;
    input := NewArray(FRAMES * 3, float32);
    for * input it.* = cast(float32) (VOLUME * sin(TAU * CYCLES_PER_FRAME * it_index));
    state, error := resampler.open(1);
    require(!error, error);
    defer resampler.close(*state);
    first := 0;
    position: float64;
    for 0..FRAMES - 1 {
        step := ifx it % 1000 < 300 then 1.0 else 1.75 + 1.25 * sin(it * 0.003);
        output_rate := ifx it % 2 then 44100.0 else 48000.0;
        require(resampler.set_rates(*state, step * output_rate, output_rate), "a step of % is refused", step);
        output: [1] float32;
        taken, given := convert(*state, array_view(input, first, 100), output, false);
        require(given == 1, "changing rates stop at frame %", it);
        expected := VOLUME * sin(TAU * CYCLES_PER_FRAME * position);
        settled := position > 100;
        require(!settled || abs(output[0] - expected) < MOST_DIFFERENCE, "a step of % gives % instead of % at frame %", step, output[0], expected, it);
        first += taken;
        position += step;
    }
    for rates: Rates.[.{44100, 48000}, .{48000, 44100}] {
        resampler.restart(*state);
        require(resampler.set_rates(*state, xx (rates.input + 1), xx rates.output), "cannot start just above %", rates);
        lead: [200] float32;
        taken, given := convert(*state, input, lead, false);
        require(given == lead.count, "cannot play the lead at %", rates);
        require(resampler.set_rates(*state, xx rates.input, xx rates.output), "cannot switch to %", rates);
        tail: [480] float32;
        _, given = convert(*state, array_view(input, taken), tail, false);
        require(given == tail.count, "cannot play the tail at %", rates);
        for tail {
            frame := cast(float64) ((lead.count + it_index) * rates.input + lead.count) / rates.output;
            expected := VOLUME * sin(TAU * CYCLES_PER_FRAME * frame);
            require(abs(it - expected) < MOST_DIFFERENCE, "switching to % moves the tone at frame %", rates, it_index);
        }
    }
    print("Changing rates\n");
}

Part :: struct {
    output_rate, frames: s64;
}

common_multiple :: (a: s64, b: s64) -> s64 {
    divisor, rest := a, b;
    while rest divisor, rest = rest, divisor % rest;
    return a / divisor * b;
}

check_order :: (input_rate: s64, input: [] float32, parts: ..Part) {
    places_in_frame := 1;
    for parts places_in_frame = common_multiple(places_in_frame, it.output_rate);
    state, error := resampler.open(1, xx input_rate, xx parts[0].output_rate);
    require(!error, error);
    defer resampler.close(*state);
    first, place := 0, 0;
    for parts {
        step := input_rate * (places_in_frame / it.output_rate);
        left := max((input.count * places_in_frame - place + step - 1) / step, 0);
        wanted := min(it.frames, left);
        output := NewArray(it.frames, float32,, temp);
        require(resampler.set_rates(*state, xx input_rate, xx it.output_rate), "% Hz is refused", it.output_rate);
        taken, given := convert(*state, array_view(input, first), output, true);
        require(given == wanted, "% frames at % Hz give % instead of % in part % of %", input.count, input_rate, given, wanted, it_index, parts);
        first += taken;
        place += given * step;
    }
}

check_orders_of_rates :: () {
    ENOUGH :: 1000;
    RATES :: s64.[16000, 32000, 44100, 48000];
    input := noise(480);
    defer array_free(input);
    check_order(16000, input, .{48000, 958}, .{32000, 320}, .{48000, ENOUGH});
    for input_rate: RATES for a: RATES for b: RATES {
        if a == b continue;
        for input_frames: s64.[1, 2, 3, 5] for frames_a: 1..6 for frames_b: 1..6 {
            check_order(input_rate, array_view(input, 0, input_frames), .{a, frames_a}, .{b, frames_b}, .{a, ENOUGH});
        }
        reset_temporary_storage();
    }

    HIGHEST :: 384000;
    RATE_WITH_FRAME_IN_LAST_PLACE :: 2633033143;
    FRAMES_WITH_FRAME_IN_LAST_PLACE :: 102853;
    long_input := NewArray(FRAMES_WITH_FRAME_IN_LAST_PLACE, float32);
    defer array_free(long_input);
    check_order(RATE_WITH_FRAME_IN_LAST_PLACE, long_input, .{HIGHEST, 7}, .{HIGHEST - 1, 9});
    print("Orders of rates\n");
}

check_unusual_rates :: () {
    input := noise(100000);
    for rates: Rates.[.{1000, 1}, .{1000000000, 1}, .{16777215, 1}] {
        output := converted(input, 1, rates, 480, 480);
        expected := frames_after(rates, input.count);
        require(output.count == expected, "% gives % frames instead of %", rates, output.count, expected);
    }
    state, error := resampler.open(1);
    require(!error, error);
    output: [4] float32;
    for rates: [2] float64.[.[0, 1], .[1, 0], .[-1, -1], .[1.0e10, 1], .[1, 1.0e-300]] {
        require(!resampler.set_rates(*state, rates[0], rates[1]), "% to % is accepted", rates[0], rates[1]);
        _, refused := resampler.open(1, rates[0], rates[1]);
        require(refused.count > 0, "a resampler opens with % to %", rates[0], rates[1]);
    }
    convert(*state, input, output, false);
    require(output[3] == input[3], "refused rates change sample 3 from % to %", input[3], output[3]);
    resampler.set_rates(*state, 44100, 48000);
    convert(*state, input, output, false);
    resampler.set_rates(*state, 1, 1);
    resampler.restart(*state);
    OTHER_FRAME :: 50;
    convert(*state, array_view(input, OTHER_FRAME), output, false);
    require(output[0] == input[OTHER_FRAME], "a restart begins with % instead of %", output[0], input[OTHER_FRAME]);
    resampler.close(*state);
    _, no_channels := resampler.open(0);
    require(no_channels.count > 0, "a resampler has no channels");
    print("Unusual rates\n");
}

main :: () {
    check_channels(2);
    check_channels(5);
    print("Channels\n");
    check_copies();
    check_pieces();
    check_frame_counts();
    check_long_streams();
    check_tones();
    check_high_ratios();
    check_changing_rates();
    check_orders_of_rates();
    check_unusual_rates();
    print("PASS resampler\n");
}
