#scope_module

Memory :: struct {
    allocator: Allocator;
    newest: *Chunk;
    next: *u8;
    left_in_chunk: s64;
    left: s64;
    ran_out: bool;
}

Chunk :: struct {
    older: *Chunk;
}

new_memory :: (most_bytes: s64) -> Memory {
    return .{allocator = context.allocator, left = most_bytes};
}

take_array :: (memory: *Memory, $T: Type, count: s64) -> [] T {
    ALIGNMENT :: 16;
    size := (count * size_of(T) + ALIGNMENT - 1) & -ALIGNMENT;
    if size > memory.left_in_chunk && !add_chunk(memory, size) return .[];
    result := [] T.{count, xx memory.next};
    memset(result.data, 0, size);
    memory.next += size;
    memory.left_in_chunk -= size;
    return result;
}

release :: (memory: *Memory) {
    while memory.newest {
        older := memory.newest.older;
        free(memory.newest, memory.allocator);
        memory.newest = older;
    }
    memory.* = .{};
}

#scope_file

add_chunk :: (memory: *Memory, size: s64) -> bool {
    HEAD :: 16;
    USUAL_SIZE :: 64 * 1024;
    whole := HEAD + max(size, USUAL_SIZE);
    chunk: *Chunk;
    if whole <= memory.left chunk = alloc(whole, memory.allocator);
    if !chunk {
        memory.ran_out = true;
        return false;
    }
    chunk.older = memory.newest;
    memory.newest = chunk;
    memory.next = cast(*u8) chunk + HEAD;
    memory.left_in_chunk = whole - HEAD;
    memory.left -= whole;
    return true;
}
