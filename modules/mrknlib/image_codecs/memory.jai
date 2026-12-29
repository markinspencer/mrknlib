SMALL_ALLOCATIONS :: 1 << 20;
OUT_OF_MEMORY :: "There is not enough memory for the image.";
TOO_MANY_BYTES :: "The image needs more memory than is allowed.";

allocate_bytes :: (size: s64) -> [] u8 {
    memory := alloc(size);
    if !memory return .[];
    return .{size, memory};
}

has_memory :: (size: s64) -> bool {
    memory := alloc(size);
    if !memory return false;
    free(memory);
    return true;
}

#scope_file

#import "Basic";
