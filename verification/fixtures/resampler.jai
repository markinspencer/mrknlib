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

converted :: (input: [] float32, channels: s64, step: float64, taken_at_once: s64, given_at_once: s64) -> [] float32 {
    state, error := resampler.open(channels, step);
    require(!error, error);
    defer resampler.close(*state);
    frame_count := input.count / channels;
    output := NewArray((cast(s64) (frame_count / step) + given_at_once + 1) * channels, float32);
    first, count := 0, 0;
    while true {
        offered := min(taken_at_once, frame_count - first);
        taken, given := convert(*state, array_view(input, first * channels, offered * channels),
            array_view(output, count * channels, given_at_once * channels), first + offered == frame_count);
        require(taken <= offered && given <= given_at_once, "% of % frames are taken and % of % given", taken, offered, given, given_at_once);
        first += taken;
        count += given;
        if first == frame_count && given < given_at_once break;
        require(taken || given, "a step of % stops after % frames", step, count);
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
        output := converted(input, channels, 1, size, 480);
        require(output.count == input.count, "equal rates give % samples instead of %", output.count, input.count);
        for output require(it == input[it_index], "equal rates change sample % from % to %", it_index, input[it_index], it);
    }
    print("Equal rates\n");
}

check_pieces :: () {
    for channels: 1..3 for step: float64.[0.2, 0.91875, 1.0001, 3.7, 40] {
        FRAMES :: 6001;
        input := noise(FRAMES * channels);
        whole := converted(input, channels, step, FRAMES, 40000);
        expected := cast(s64) ceil(FRAMES / step);
        require(whole.count == expected * channels, "a step of % gives % samples instead of % frames", step, whole.count, expected);
        for size: s64.[1, 13, 700] {
            pieces := converted(input, channels, step, size, 97);
            require(pieces.count == whole.count, "pieces of % frames give % samples instead of %", size, pieces.count, whole.count);
            for pieces require(abs(it - whole[it_index]) < 0.00001, "pieces of % frames give % instead of % at sample %", size, it, whole[it_index], it_index);
        }
        reset_temporary_storage();
    }
    print("Pieces\n");
}

check_channels :: () {
    CHANNELS :: 5;
    FRAMES :: 2000;
    input := noise(FRAMES * CHANNELS);
    for step: float64.[0.91875, 1.5] {
        output := converted(input, CHANNELS, step, 480, 480);
        for channel: 0..CHANNELS - 1 {
            single := NewArray(FRAMES, float32);
            for * single it.* = input[it_index * CHANNELS + channel];
            for converted(single, 1, step, 480, 480) {
                found := output[it_index * CHANNELS + channel];
                require(abs(it - found) < 0.00001, "channel % has % instead of % at frame %", channel, found, it, it_index);
            }
        }
    }
    print("Channels\n");
}

check_tone :: (input_rate: s64, output_rate: s64, part_of_limit: float64) {
    limit := min(input_rate, output_rate) / 2.0;
    frequency := part_of_limit * limit;
    input := NewArray(input_rate / 5 * 2, float32);
    for 0..input.count / 2 - 1 {
        input[it * 2] = cast(float32) (VOLUME * sin(TAU * frequency * it / input_rate));
        input[it * 2 + 1] = -input[it * 2];
    }
    output := converted(input, 2, cast(float64) input_rate / output_rate, 480, 480);
    frames := output.count / 2;
    for frames / 4..frames * 3 / 4 {
        expected := ifx part_of_limit < 1 then VOLUME * sin(TAU * frequency * it / output_rate) else 0;
        difference := max(abs(output[it * 2] - expected), abs(output[it * 2 + 1] + expected));
        require(difference < MOST_DIFFERENCE, "a tone of % Hz from % to % Hz differs by % at frame %",
            frequency, input_rate, output_rate, difference, it);
    }
    array_free(input);
}

check_tones :: () {
    for rates: [2] s64.[.[44100, 48000], .[48000, 44100], .[48000, 44101], .[8000, 48000], .[48000, 8000], .[96000, 44100]] {
        for part: float64.[0.01, 0.3, 0.6, 0.8, 0.9, 1.1, 1.3, 1.8] {
            exists_in_input := part * min(rates[0], rates[1]) < rates[0];
            if exists_in_input check_tone(rates[0], rates[1], part);
        }
    }
    print("Tones\n");
}

check_changing_step :: () {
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
        state.step = 1.75 + 1.25 * sin(it * 0.003);
        output: [1] float32;
        taken, given := convert(*state, array_view(input, first, 100), output, false);
        require(given == 1, "a changing step stops at frame %", it);
        expected := VOLUME * sin(TAU * CYCLES_PER_FRAME * position);
        settled := position > 100;
        require(!settled || abs(output[0] - expected) < MOST_DIFFERENCE, "a step of % gives % instead of % at frame %", state.step, output[0], expected, it);
        first += taken;
        position += state.step;
    }
    print("Changing steps\n");
}

check_unusual_steps :: () {
    input := noise(100000);
    for step: float64.[1000, 1.0e9] {
        expected := cast(s64) ceil(input.count / step);
        output := converted(input, 1, step, 480, 480);
        require(output.count == expected, "a step of % gives % frames instead of %", step, output.count, expected);
    }
    state, error := resampler.open(1);
    require(!error, error);
    output: [4] float32;
    for step: float64.[0, -1, 1.0e300] {
        state.step = step;
        taken, given := convert(*state, input, output, true);
        require(!taken && !given, "a step of % gives % frames", step, given);
    }
    state.step = 1;
    convert(*state, input, output, false);
    resampler.restart(*state);
    OTHER_FRAME :: 50;
    convert(*state, array_view(input, OTHER_FRAME), output, false);
    require(output[0] == input[OTHER_FRAME], "a restart begins with % instead of %", output[0], input[OTHER_FRAME]);
    resampler.close(*state);
    _, no_channels := resampler.open(0);
    require(no_channels.count > 0, "a resampler has no channels");
    print("Unusual steps\n");
}

main :: () {
    check_copies();
    check_pieces();
    check_channels();
    check_tones();
    check_changing_step();
    check_unusual_steps();
    print("PASS resampler\n");
}
