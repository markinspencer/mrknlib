Native_Work :: struct {
    allocations, allocated_bytes, frees, live_bytes, peak_bytes: s64;
    maps, unmaps, copies, copied_buffer_bytes, copied_image_bytes, pipelines: s64;
    vertex_bindings, index_bindings, indexed_draws, plain_draws: s64;
}

Native_Allocation :: struct {
    memory, buffer, address: u64;
    bytes, kind, mappings: s64;
    live: bool;
}

Native_Draw :: struct {
    frame, vertices, indices, index_offset, index_count, instances: s64;
    mapped: bool;
}

Native_State :: struct {
    work: Native_Work;
    allocations: [256] Native_Allocation;
    traced_frame: s64;
    vertices, indices, index_offset: s64;
    draws: [256] Native_Draw;
    draw_count: s64;
}

native: Native_State;

native_allocated :: (memory: u64, bytes: s64, kind: s64) -> *Native_Allocation {
    using native.work;
    assert(allocations < native.allocations.count, "too many native allocations to track");
    entry := *native.allocations[allocations];
    entry.* = .{memory = memory, bytes = bytes, kind = kind, live = true};
    allocations += 1;
    allocated_bytes += bytes;
    live_bytes += bytes;
    peak_bytes = max(peak_bytes, live_bytes);
    return entry;
}

native_freed :: (index: s64) {
    if index < 0 return;
    entry := *native.allocations[index];
    entry.live = false;
    native.work.frees += 1;
    native.work.live_bytes -= entry.bytes;
}

native_mapped :: (index: s64) {
    native.work.maps += 1;
    if index >= 0 native.allocations[index].mappings += 1;
}

native_unmapped :: (index: s64) {
    native.work.unmaps += 1;
    if index >= 0 native.allocations[index].mappings -= 1;
}

native_drawn :: (index_count: s64, instances: s64) {
    native.work.indexed_draws += 1;
    if !native.traced_frame return;
    assert(native.draw_count < native.draws.count, "too many native draws to trace");
    is_mapped :: (index: s64) -> bool {
        return index >= 0 && native.allocations[index].mappings != 0;
    }
    native.draws[native.draw_count] = .{native.traced_frame, native.vertices, native.indices, native.index_offset,
                                       index_count, instances, is_mapped(native.vertices) || is_mapped(native.indices)};
    native.draw_count += 1;
}

native_index :: (memory: u64) -> s64 {
    for *entry, index: native.allocations if entry.live && entry.memory == memory return index;
    return -1;
}

#scope_file

#import "Basic";
