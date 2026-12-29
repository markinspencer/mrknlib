#scope_module

MOST_ORDER :: 255;

Lsp_Floor :: struct {
    order: s64;
    sample_rate: s64;
    step_count: s64;
    amplitude_bits: s64;
    loudest: s64;
    books: [16] *Codebook;
    book_count: s64;
    steps_of_lines: [2] [] s32;
}

Curve :: struct {
    amplitude: float32;
    places: [MOST_ORDER] float32;
}

read_lsp_floor :: (floor: *Lsp_Floor, bits: *Bits, setup: *Setup, memory: *Memory) -> bool {
    MOST_AMPLITUDE_BITS :: 32;
    floor.order = take(bits, 8);
    floor.sample_rate = take(bits, 16);
    floor.step_count = take(bits, 16);
    floor.amplitude_bits = take(bits, 6);
    floor.loudest = take(bits, 8);
    floor.book_count = take(bits, 4) + 1;
    if !floor.order || !floor.sample_rate || !floor.step_count return false;
    if floor.amplitude_bits > MOST_AMPLITUDE_BITS return false;
    for 0..floor.book_count - 1 {
        floor.books[it] = take_codebook(bits, setup);
        if !floor.books[it] || !floor.books[it].has_vectors return false;
    }
    for * steps, index: floor.steps_of_lines {
        steps.* = take_array(memory, s32, setup.block_sizes[index] / 2);
        for * steps.* it.* = xx step_of_line(floor, it_index, steps.count);
    }
    return true;
}

read_curve :: (floor: *Lsp_Floor, bits: *Bits, curve: *Curve) -> bool {
    amplitude := take(bits, floor.amplitude_bits);
    if !amplitude return false;
    most := (1 << floor.amplitude_bits) - 1;
    curve.amplitude = cast(float32) amplitude / cast(float32) most * cast(float32) floor.loudest;
    number := take(bits, bits_to_hold(floor.book_count));
    if number >= floor.book_count return false;
    book := floor.books[number];
    done := 0;
    last: float32 = 0.0;
    while done < floor.order {
        index := next_code(bits, book);
        if index == NO_CODE return false;
        vector := book.vectors.data + index * book.dimensions;
        count := min(book.dimensions, floor.order - done);
        for 0..count - 1 curve.places[done + it] = vector[it] + last;
        done += count;
        last = curve.places[done - 1];
    }
    return !has_run_out(bits.*);
}

multiply_curve :: (floor: *Lsp_Floor, transform_index: s64, curve: *Curve, spectrum: [] float32) {
    cosines: [MOST_ORDER] float32 = ---;
    for 0..floor.order - 1 cosines[it] = cast(float32) (2.0 * cos(cast(float64) curve.places[it]));
    places := array_view(cosines, 0, floor.order);
    last_step: s32 = -1;
    level: float32;
    for step: floor.steps_of_lines[transform_index] {
        if step != last_step level = level_at(floor, step, curve.amplitude, places);
        last_step = step;
        spectrum[it_index] *= level;
    }
}

#scope_file

step_of_line :: (floor: *Lsp_Floor, line: s64, line_count: s64) -> s64 {
    highest := cast(float32) floor.sample_rate / 2.0;
    scale := cast(float32) floor.step_count / bark_of(highest);
    step := cast(s64) (bark_of(highest / cast(float32) line_count * cast(float32) line) * scale);
    return min(step, floor.step_count - 1);
}

bark_of :: (frequency: float32) -> float32 {
    low := 13.1 * atan(0.00074 * frequency);
    high := 2.24 * atan(frequency * frequency * 1.85e-8);
    return low + high + 0.0001 * frequency;
}

level_at :: (floor: *Lsp_Floor, step: s32, amplitude: float32, cosines: [] float32) -> float32 {
    NATURAL_LOG_OF_A_DECIBEL :: 0.11512925;
    here := cast(float32) (2.0 * cos(PI * cast(float64) step / cast(float64) floor.step_count));
    sum: float32 = 0.5;
    difference: float32 = 0.5;
    for cosines {
        if it_index & 1 sum *= here - it;
        else difference *= here - it;
    }
    if cosines.count & 1 {
        sum *= sum * (4.0 - here * here);
        difference *= difference;
    }
    else {
        sum *= sum * (2.0 - here);
        difference *= difference * (2.0 + here);
    }
    decibels := amplitude / sqrt(sum + difference) - cast(float32) floor.loudest;
    return exp(decibels * NATURAL_LOG_OF_A_DECIBEL);
}

#import "Basic";
#import "Math";
