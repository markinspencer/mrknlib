#scope_module

MOST_SCRATCH :: 4 * 1024 * 1024;
NO_CODE :: -1;

Codebook :: struct {
    dimensions: s64;
    table: [] s32;
    table_mask: u64;
    table_bits: s64;
    branches: [] [2] s32;
    entries: [] s32;
    has_vectors: bool;
    vectors: [] float32;
}

read_codebook :: (book: *Codebook, bits: *Bits, memory: *Memory) -> bool {
    MARK :: 0x564342;
    if take(bits, 24) != MARK return false;
    book.dimensions = take(bits, 16);
    entry_count := take(bits, 24);
    if !book.dimensions && entry_count return false;

    scratch := new_memory(MOST_SCRATCH);
    defer release(*scratch);
    valid := read_codes(book, bits, entry_count, memory, *scratch) &&
             read_vectors(book, bits, entry_count, memory, *scratch);
    if scratch.ran_out memory.ran_out = true;
    return valid;
}

next_code :: inline (bits: *Bits, book: *Codebook) -> s64 {
    window := peek(bits.*);
    leaf := cast(s64) book.table.data[window & book.table_mask];
    size := leaf & SIZE_MASK;
    if leaf <= 0 leaf, size = follow_branches(book, window, leaf);
    bits.position += size;
    if bits.position > bits.end || !leaf {
        run_out(bits);
        return NO_CODE;
    }
    return leaf >> INDEX_SHIFT;
}

next_entry :: (bits: *Bits, book: *Codebook) -> s64 {
    index := next_code(bits, book);
    return ifx index == NO_CODE then NO_CODE else cast(s64) book.entries[index];
}

#scope_file

MOST_TABLE_BITS :: 10;
MOST_CODE_SIZE :: 32;
INDEX_SHIFT :: 5;
SIZE_MASK :: (1 << INDEX_SHIFT) - 1;

follow_branches :: (book: *Codebook, window: u64, first_link: s64) -> leaf: s64, size: s64 {
    link := first_link;
    size := book.table_bits;
    while link < 0 {
        link = book.branches[~link][(window >> cast(u64) size) & 1];
        size += 1;
    }
    return link, size;
}

read_codes :: (book: *Codebook, bits: *Bits, entry_count: s64, memory: *Memory, scratch: *Memory) -> bool {
    sizes := take_array(scratch, u8, entry_count);
    codes := take_array(scratch, u32, entry_count);
    if scratch.ran_out || !read_sizes(bits, sizes) return false;
    longest := 0;
    used_count := 0;
    for sizes {
        longest = max(longest, it);
        if it used_count += 1;
    }
    book.table_bits = min(longest, MOST_TABLE_BITS);
    branch_count, fits := assign_codes(sizes, codes, book.table_bits);
    if !fits return false;

    book.table = take_array(memory, s32, 1 << book.table_bits);
    book.branches = take_array(memory, [2] s32, branch_count);
    book.entries = take_array(memory, s32, used_count);
    if memory.ran_out return false;
    book.table_mask = cast(u64) (book.table.count - 1);
    add_codes(book, sizes, codes);
    if used_count == 1 && longest == 1 book.table[1] = book.table[0];
    return true;
}

read_sizes :: (bits: *Bits, sizes: [] u8) -> bool {
    is_ordered := take(bits, 1) != 0;
    if is_ordered return read_ordered_sizes(bits, sizes);
    has_unused := take(bits, 1) != 0;
    if sizes.count > bits.end - bits.position return false;
    for * sizes if !has_unused || take(bits, 1) it.* = cast(u8) (take(bits, 5) + 1);
    return !has_run_out(bits.*);
}

read_ordered_sizes :: (bits: *Bits, sizes: [] u8) -> bool {
    size := take(bits, 5) + 1;
    done := 0;
    while done < sizes.count {
        left := sizes.count - done;
        count := take(bits, bits_to_hold(left));
        if size > MOST_CODE_SIZE || count > left return false;
        memset(sizes.data + done, xx size, count);
        done += count;
        size += 1;
    }
    return !has_run_out(bits.*);
}

assign_codes :: (sizes: [] u8, codes: [] u32, table_bits: s64) -> branch_count: s64, fits: bool {
    TAKEN: u64 : 0xffff_ffff_ffff_ffff;
    free_codes: [MOST_CODE_SIZE + 1] u64;
    for * free_codes it.* = TAKEN;
    free_codes[0] = 0;
    branch_count := 0;
    for size, entry: sizes {
        if !size continue;
        depth := cast(s64) size;
        while depth >= 0 && free_codes[depth] == TAKEN depth -= 1;
        if depth < 0 return 0, false;
        code := free_codes[depth];
        free_codes[depth] = TAKEN;
        for depth + 1..size free_codes[it] = code + (cast(u64) 1 << cast(u64) (MOST_CODE_SIZE - it));
        codes[entry] = cast(u32) code;
        branch_count += max(0, size - max(depth, table_bits));
    }
    return branch_count, true;
}

add_codes :: (book: *Codebook, sizes: [] u8, codes: [] u32) {
    index := 0;
    branch_count := 0;
    for size, entry: sizes {
        if !size continue;
        path := cast(s64) reversed(codes[entry]);
        if size <= book.table_bits add_to_table(book, path, size, index);
        else add_branches(book, path, size, index, *branch_count);
        book.entries[index] = xx entry;
        index += 1;
    }
}

add_to_table :: (book: *Codebook, path: s64, size: s64, index: s64) {
    slot := path;
    while slot < book.table.count {
        book.table[slot] = xx ((index << INDEX_SHIFT) | size);
        slot += 1 << size;
    }
}

add_branches :: (book: *Codebook, path: s64, size: s64, index: s64, branch_count: *s64) {
    link := *book.table[path & cast(s64) book.table_mask];
    for book.table_bits..size - 1 {
        if !link.* {
            link.* = xx ~branch_count.*;
            branch_count.* += 1;
        }
        link = *book.branches[~link.*][(path >> it) & 1];
    }
    link.* = xx ((index << INDEX_SHIFT) | SIZE_MASK);
}

reversed :: (code: u32) -> u32 {
    bits := code;
    bits = ((bits >> 1) & 0x5555_5555) | ((bits & 0x5555_5555) << 1);
    bits = ((bits >> 2) & 0x3333_3333) | ((bits & 0x3333_3333) << 2);
    bits = ((bits >> 4) & 0x0f0f_0f0f) | ((bits & 0x0f0f_0f0f) << 4);
    return byte_swap(bits);
}

read_vectors :: (book: *Codebook, bits: *Bits, entry_count: s64, memory: *Memory, scratch: *Memory) -> bool {
    GRID :: 1;
    LIST :: 2;
    kind := take(bits, 4);
    if !kind return true;
    if kind > LIST || !book.dimensions return false;
    lowest := unpack_float(take(bits, 32));
    step := unpack_float(take(bits, 32));
    value_size := take(bits, 4) + 1;
    adds_up := take(bits, 1) != 0;
    value_count := entry_count * book.dimensions;
    if kind == GRID value_count = side_of_grid(entry_count, book.dimensions);
    if value_count * value_size > bits.end - bits.position return false;

    values := take_array(scratch, float32, value_count);
    book.vectors = take_array(memory, float32, book.entries.count * book.dimensions);
    if scratch.ran_out || memory.ran_out return false;
    for * values it.* = cast(float32) take(bits, value_size) * step + lowest;
    next := book.vectors.data;
    for entry: book.entries {
        place := ifx kind == GRID then cast(s64) entry else entry * book.dimensions;
        last: float32 = 0.0;
        for 1..book.dimensions {
            next.* = values[ifx kind == GRID then place % value_count else place] + last;
            if adds_up last = next.*;
            next += 1;
            place = ifx kind == GRID then place / value_count else place + 1;
        }
    }
    book.has_vectors = true;
    return true;
}

side_of_grid :: (entry_count: s64, dimensions: s64) -> s64 {
    if dimensions == 1 return entry_count;
    side := 0;
    while is_grid_within(side + 1, dimensions, entry_count) side += 1;
    return side;
}

is_grid_within :: (side: s64, dimensions: s64, most: s64) -> bool {
    count := 1;
    for 1..dimensions {
        count *= side;
        if count > most return false;
        if side == 1 return true;
    }
    return true;
}

unpack_float :: (packed: s64) -> float32 {
    MANTISSA :: 0x1f_ffff;
    EXPONENT_BIAS :: 788;
    FLOAT64_BIAS :: 1023;
    exponent := (packed >> 21) & 0x3ff;
    power_bits := (exponent - EXPONENT_BIAS + FLOAT64_BIAS) << 52;
    size := cast(float64) (packed & MANTISSA) * (cast(*float64) *power_bits).*;
    return cast(float32) (ifx packed & 0x8000_0000 then -size else size);
}

#import "Basic";
#import "Bit_Operations";
