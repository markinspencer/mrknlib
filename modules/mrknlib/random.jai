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

    if !has_memory_for_sequence(count, available) {
        return .[], tprint("There is not enough memory for % distinct integers.", count);
    }

    values := NewArray(count, s32, false);
    for * values it.* = cast(s32) (smallest + it_index);
    moved_from_beyond: Table(s64, s32);
    defer deinit(*moved_from_beyond);
    for * values {
        chosen := it_index + random_offset(available - it_index);
        if chosen < count {
            swap(it, *values[chosen]);
            continue;
        }
        known := table_find_pointer(*moved_from_beyond, chosen);
        value := ifx known then known.* else cast(s32) (smallest + chosen);
        table_set(*moved_from_beyond, chosen, it.*);
        it.* = value;
    }
    return values, "";
}

#scope_file

#import "Basic";
#import "Hash_Table";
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

has_memory_for_sequence :: (count: s64, available: s64) -> bool {
    MOST_TABLE_BYTES_PER_NUMBER :: 128;
    memory := alloc(count * size_of(s32) + min(count, available - count) * MOST_TABLE_BYTES_PER_NUMBER);
    if !memory return false;
    free(memory);
    return true;
}
