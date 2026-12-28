set_random_seed :: (seed: u32) {
    PCG.random_seed(*stream, seed);
    seeded = true;
}

get_random_value :: (min: int, max: int) -> s32 {
    smallest, available := inclusive_range(min, max);
    return cast(s32) (smallest + random_offset(available));
}

load_random_sequence :: (count: s64, min: int, max: int) -> [] s32, error: string {
    smallest, available := inclusive_range(min, max);
    if count < 0 return .[], "A random sequence needs a count of zero or more.";
    if count > available {
        return .[], tprint("Cannot draw % distinct integers from a range of %.", count, available);
    }

    if !count return .[], "";

    beyond := numbers_beyond(count, available);
    if !beyond.data return .[], no_memory_for(count);
    defer free(beyond.data);
    values: [] s32 = .{count, alloc(count * size_of(s32))};
    if !values.data return .[], no_memory_for(count);

    for * values it.* = cast(s32) (smallest + it_index);
    for * values {
        chosen := it_index + random_offset(available - it_index);
        other := ifx chosen < count then *values[chosen] else number_beyond(beyond, chosen, smallest);
        swap(it, other);
    }
    return values, "";
}

#scope_file

#import "Basic";
PCG :: #import "PCG";

FULL_RANGE :: 0x1_0000_0000;

stream: u64;
seeded: bool;

inclusive_range :: (low: s64, high: s64) -> smallest: s64, available: s64 {
    smallest: s64 = to_s32(min(low, high));
    largest: s64 = to_s32(max(low, high));
    return smallest, largest - smallest + 1;
}

random_offset :: (available: s64) -> s64 {
    if !seeded set_random_seed(clock_seed());
    if available == FULL_RANGE return PCG.random_get(*stream);
    return PCG.random_get_within_bound(*stream, cast(u32) available);
}

clock_seed :: () -> u32 {
    return cast,trunc(u32) (to_nanoseconds(current_time_consensus()) ^ to_nanoseconds(current_time_monotonic()));
}

Number_Beyond :: struct {
    position: u32;
    value: s32;
}

numbers_beyond :: (count: s64, available: s64) -> [] Number_Beyond {
    most_used := min(count, available - count);
    slots := max(2 * most_used, 1);
    numbers: [] Number_Beyond = .{slots, alloc(slots * size_of(Number_Beyond))};
    if numbers.data memset(numbers.data, 0, slots * size_of(Number_Beyond));
    return numbers;
}

number_beyond :: (numbers: [] Number_Beyond, position: s64, smallest: s64) -> *s32 {
    slot := position % numbers.count;
    while numbers[slot].position && numbers[slot].position != position slot = (slot + 1) % numbers.count;
    number := *numbers[slot];
    if !number.position number.* = .{cast(u32) position, cast(s32) (smallest + position)};
    return *number.value;
}

no_memory_for :: (count: s64) -> error: string {
    return tprint("There is not enough memory for % distinct integers.", count);
}
