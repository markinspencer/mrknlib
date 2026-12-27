set_random_seed :: (seed: u32) {
    PCG.random_seed(*stream, seed);
    seeded = true;
}

get_random_value :: (min: s32, max: s32) -> s32 {
    smallest, available := inclusive_range(min, max);
    return cast(s32) (smallest + random_offset(available));
}

random_sequence :: (count: s64, low: s32, high: s32) -> [] s32, error: string {
    smallest, available := inclusive_range(low, high);
    if count < 0 return .[], "A random sequence needs a count of zero or more.";
    if count > available {
        return .[], tprint("Cannot draw % distinct integers from a range of %.", count, available);
    }

    values := NewArray(count, s32, false);
    moved: Table(s64, s64);
    defer deinit(*moved);
    for index: 0..count - 1 {
        chosen := index + random_offset(available - index);
        values[index] = cast(s32) (smallest + offset_at(*moved, chosen));
        table_set(*moved, chosen, offset_at(*moved, index));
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

inclusive_range :: (low: s32, high: s32) -> smallest: s64, available: s64 {
    smallest: s64 = min(low, high);
    largest: s64 = max(low, high);
    return smallest, largest - smallest + 1;
}

random_offset :: (available: s64) -> s64 {
    if !seeded set_random_seed(clock_seed());
    if available == FULL_RANGE return PCG.random_get(*stream);
    return PCG.random_get_within_bound(*stream, cast(u32) available);
}

clock_seed :: () -> u32 {
    return cast,trunc(u32) to_nanoseconds(current_time_consensus());
}

offset_at :: (moved: *Table(s64, s64), position: s64) -> s64 {
    offset := table_find_pointer(moved, position);
    return ifx offset then offset.* else position;
}
