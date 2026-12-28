#import "Basic";
#import "Process";
#import "Sort";
#import "System";
Caller_Random :: #import "Random";
mrknlib :: #import "mrknlib";

LOWEST :: cast(s32) -0x8000_0000;
HIGHEST :: cast(s32) 0x7fff_ffff;

require :: (condition: bool, format: string, args: ..Any) {
    if condition return;
    print("FAIL %\n", tprint(format, ..args));
    exit(1);
}

draw_text :: () -> string {
    return tprint("% % %", mrknlib.get_random_value(LOWEST, HIGHEST),
        mrknlib.get_random_value(LOWEST, HIGHEST), mrknlib.get_random_value(LOWEST, HIGHEST));
}

child_draws :: (mode: string) -> string {
    result, output, errors, timed_out := run_command(get_path_of_running_executable(), mode,
        capture_and_return_output = true, timeout_ms = 20000);
    require(!timed_out && result.type == .EXITED && result.exit_code == 0, "child % did not finish", mode);
    return output;
}

check_small_range :: (low: s32, high: s32) {
    counts: [3] s64;
    for 1..3000 {
        value := mrknlib.get_random_value(low, high);
        require(value >= -1 && value <= 1, "% to % returned %", low, high, value);
        counts[value + 1] += 1;
    }
    for counts require(it > 800 && it < 1200, "% to % returned % % times in 3000", low, high, it_index - 1, it);
}

check_full_range :: () {
    quarters: [4] s64;
    for 1..4000 {
        value: s64 = mrknlib.get_random_value(LOWEST, HIGHEST);
        quarters[(value + 0x8000_0000) / 0x4000_0000] += 1;
    }
    for quarters require(it > 800 && it < 1200, "full range quarter % held % of 4000 values", it_index, it);
}

check_wide_range_is_even :: () {
    LAST :: cast(s32) 0x3fff_ffff;
    thirds: [3] s64;
    for 1..9000 {
        value: s64 = mrknlib.get_random_value(LOWEST, LAST);
        require(value <= LAST, "wide range returned %", value);
        thirds[(value + 0x8000_0000) / 0x4000_0000] += 1;
    }
    for thirds require(it > 2700 && it < 3300, "wide range third % held % of 9000 values", it_index, it);
}

check_sequence :: (count: s64, low: s32, high: s32) {
    values, error := mrknlib.load_random_sequence(count, low, high);
    require(!error, "sequence of % from % to % failed: %", count, low, high, error);
    defer array_free(values);
    require(values.count == count, "sequence held % of % values", values.count, count);
    for value, index: values {
        require(value >= min(low, high) && value <= max(low, high), "sequence value % is outside % to %", value, low, high);
    }
    sorted := array_copy(values);
    defer array_free(sorted);
    quick_sort(sorted, (value) => value);
    for 1..count - 1 require(sorted[it - 1] != sorted[it], "sequence repeated %", sorted[it]);
}

check_rejected :: (count: s64, low: s32, high: s32) {
    values, error := mrknlib.load_random_sequence(count, low, high);
    require(error.count > 0 && values.count == 0 && values.data == null,
        "sequence of % from % to % was accepted", count, low, high);
    print("Rejected % values from % to %: %\n", count, low, high, error);
}

heap: Allocator;

bytes_in_use: s64;
most_bytes: s64;

limited_memory :: (mode: Allocator_Mode, size: s64, old_size: s64, old_memory: *void, data: *void) -> *void {
    HEADER_BYTES :: 16;
    if mode == {
        case .ALLOCATE;
            if !size || bytes_in_use + size > most_bytes return null;
            block: *s64 = heap.proc(.ALLOCATE, HEADER_BYTES + size, 0, null, heap.data);
            block.* = size;
            bytes_in_use += size;
            return cast(*u8) block + HEADER_BYTES;
        case .RESIZE;
            memory := limited_memory(.ALLOCATE, size, 0, null, null);
            if !memory || !old_memory return memory;
            memcpy(memory, old_memory, min(size, old_size));
            limited_memory(.FREE, 0, 0, old_memory, null);
            return memory;
        case .FREE;
            if !old_memory return null;
            block: *s64 = xx (cast(*u8) old_memory - HEADER_BYTES);
            bytes_in_use -= block.*;
            return heap.proc(.FREE, 0, 0, block, heap.data);
    }
    return heap.proc(mode, size, old_size, old_memory, heap.data);
}

check_limited_memory :: () {
    COUNT :: 100_000;
    heap = context.allocator;
    push_allocator(.{limited_memory, null});
    check_sequence(0, 1, 6);
    for available: s32.[COUNT, COUNT + 1, 2 * COUNT, HIGHEST] {
        for bytes_per_number: 0..60 {
            most_bytes = bytes_per_number * COUNT;
            values, error := mrknlib.load_random_sequence(COUNT, 1, available);
            if bytes_per_number < size_of(s32) require(error.count > 0, "% bytes held % integers", most_bytes, COUNT);
            require(values.count == ifx error then 0 else COUNT, "% bytes gave % integers and the error \"%\"", most_bytes, values.count, error);
            if !error array_free(values);
            require(!bytes_in_use, "% of % bytes were not released", bytes_in_use, most_bytes);
        }
        most_bytes = 12 << 20;
        check_sequence(COUNT, 1, available);
        require(!bytes_in_use, "% bytes of a sequence were not released", bytes_in_use);
    }
}

first_values_vary :: () -> bool {
    first: s32;
    for seed: 0..19 {
        mrknlib.set_random_seed(cast(u32) seed);
        values := mrknlib.load_random_sequence(5, 1, 5);
        defer array_free(values);
        if seed == 0 first = values[0];
        else if values[0] != first return true;
    }
    return false;
}

main :: () {
    arguments := get_command_line_arguments();
    if arguments.count > 1 {
        if arguments[1] == "seeded" mrknlib.set_random_seed(42);
        print("%", draw_text());
        return;
    }

    mrknlib.set_random_seed(42);
    stream := draw_text();
    sequence := mrknlib.load_random_sequence(20, -50, 50);
    defer array_free(sequence);
    mrknlib.set_random_seed(42);
    require(draw_text() == stream, "seed 42 did not repeat its values");
    repeated := mrknlib.load_random_sequence(20, -50, 50);
    defer array_free(repeated);
    for sequence require(it == repeated[it_index], "seed 42 did not repeat its sequence");
    mrknlib.set_random_seed(43);
    require(draw_text() != stream, "seeds 42 and 43 gave the same values");

    require(child_draws("seeded") == stream, "seed 42 gave other values in another process");
    require(child_draws("unseeded") != child_draws("unseeded"), "two unseeded processes gave the same values");
    print("Seed 42 repeats % across processes\n", stream);

    check_small_range(-1, 1);
    check_small_range(1, -1);
    for edge: s32.[LOWEST, -7, 0, HIGHEST] {
        for 1..20 require(mrknlib.get_random_value(edge, edge) == edge, "a range of one value missed %", edge);
    }
    check_full_range();
    check_wide_range_is_even();

    check_sequence(11, -5, 5);
    check_sequence(11, 5, -5);
    check_sequence(3, HIGHEST - 2, HIGHEST);
    check_sequence(3, LOWEST, LOWEST + 2);
    check_sequence(2000, LOWEST, HIGHEST);
    check_sequence(0, 1, 6);
    require(first_values_vary(), "every seed started its sequence with the same value");
    check_rejected(7, 1, 6);
    check_rejected(12, 5, -5);
    check_rejected(-1, 1, 6);
    check_rejected(0x1_0000_0001, LOWEST, HIGHEST);
    check_limited_memory();

    Caller_Random.random_seed(cast(u64) 9);
    undisturbed := Caller_Random.random_get();
    Caller_Random.random_seed(cast(u64) 9);
    mrknlib.set_random_seed(1);
    mrknlib.get_random_value(1, 6);
    array_free(mrknlib.load_random_sequence(3, 1, 6));
    require(Caller_Random.random_get() == undisturbed, "drawing values moved the caller's random state");
    print("PASS random values\n");
}
