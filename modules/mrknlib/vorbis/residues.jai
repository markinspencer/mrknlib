#scope_module

Residue :: struct {
    Kind :: enum {
        SCATTERED :: 0;
        IN_ORDER :: 1;
        INTERLEAVED :: 2;
    }
    kind: Kind;
    first, end: s64;
    part_size: s64;
    classifier: *Codebook;
    books: [] [PASSES] *Codebook;
    pass_count: s64;
}

read_residue :: (residue: *Residue, bits: *Bits, setup: *Setup, memory: *Memory) -> bool {
    LOW_BITS :: 3;
    kind := take(bits, 16);
    if kind > xx Residue.Kind.INTERLEAVED return false;
    residue.kind = xx kind;
    residue.first = take(bits, 24);
    residue.end = take(bits, 24);
    residue.part_size = take(bits, 24) + 1;
    class_count := take(bits, 6) + 1;
    residue.classifier = take_codebook(bits, setup);
    if !residue.classifier || !residue.classifier.dimensions || residue.end < residue.first return false;

    passes: [64] s64;
    for class: 0..class_count - 1 {
        passes[class] = take(bits, LOW_BITS);
        if take(bits, 1) passes[class] |= take(bits, PASSES - LOW_BITS) << LOW_BITS;
    }
    residue.books = take_array(memory, [PASSES] *Codebook, class_count);
    for * books, class: residue.books for pass: 0..PASSES - 1 {
        if !(passes[class] & (1 << pass)) continue;
        book := take_codebook(bits, setup);
        if !book || !book.has_vectors return false;
        books.*[pass] = book;
        residue.pass_count = max(residue.pass_count, pass + 1);
    }
    return true;
}

add_residue :: (residue: *Residue, bits: *Bits, spectra: [] *float32, line_count: s64, classes: *u8) {
    first := min(residue.first, line_count);
    part_count := (min(residue.end, line_count) - first) / residue.part_size;
    for pass: 0..residue.pass_count - 1 {
        part := 0;
        while part < part_count {
            if !pass for spectra {
                if !read_classes(residue, bits, classes + it_index * part_count, part, part_count) return;
            }
            group_end := min(part + residue.classifier.dimensions, part_count);
            for part..group_end - 1 for spectrum, index: spectra {
                book := residue.books.data[classes[index * part_count + it]][pass];
                if !book continue;
                lines := spectrum + first + it * residue.part_size;
                if residue.kind == .SCATTERED {
                    if !add_scattered(book, bits, lines, residue.part_size) return;
                }
                else if !add_in_order(book, bits, lines, residue.part_size) return;
            }
            part = group_end;
        }
    }
}

#scope_file

PASSES :: 8;

read_classes :: (residue: *Residue, bits: *Bits, classes: *u8, part: s64, part_count: s64) -> bool {
    digits := next_entry(bits, residue.classifier);
    if digits == NO_CODE return false;
    for < part..part + residue.classifier.dimensions - 1 {
        if it < part_count classes[it] = cast(u8) (digits % residue.books.count);
        digits /= residue.books.count;
    }
    return true;
}

add_in_order :: (book: *Codebook, bits: *Bits, lines: *float32, count: s64) -> bool {
    dimensions := book.dimensions;
    done := 0;
    while done < count {
        index := next_code(bits, book);
        if index == NO_CODE return false;
        vector := book.vectors.data + index * dimensions;
        for 0..min(dimensions, count - done) - 1 lines[done + it] += vector[it];
        done += dimensions;
    }
    return true;
}

add_scattered :: (book: *Codebook, bits: *Bits, lines: *float32, count: s64) -> bool {
    distance := count / book.dimensions;
    for line: 0..distance - 1 {
        index := next_code(bits, book);
        if index == NO_CODE return false;
        vector := book.vectors.data + index * book.dimensions;
        for 0..book.dimensions - 1 lines[line + it * distance] += vector[it];
    }
    return true;
}

#import "Basic";
