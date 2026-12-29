#scope_module

MOST_PARTS :: 31;
MOST_PART_SIZE :: 8;
MOST_POSTS :: MOST_PARTS * MOST_PART_SIZE + 2;

Line_Floor :: struct {
    part_count: s64;
    classes_of_parts: [MOST_PARTS] u8;
    classes: [16] Class;
    multiplier: s64;
    posts: [] Post;
    order: [] u8;
}

Class :: struct {
    size: s64;
    choice_bits: s64;
    chooser: *Codebook;
    books: [8] *Codebook;
}

Post :: struct {
    line: s32;
    below, above: s32;
}

read_line_floor :: (floor: *Line_Floor, bits: *Bits, setup: *Setup, memory: *Memory) -> bool {
    floor.part_count = take(bits, 5);
    class_count := 0;
    for part: 0..floor.part_count - 1 {
        floor.classes_of_parts[part] = cast(u8) take(bits, 4);
        class_count = max(class_count, floor.classes_of_parts[part] + 1);
    }
    for 0..class_count - 1 if !read_class(*floor.classes[it], bits, setup) return false;

    floor.multiplier = take(bits, 2) + 1;
    line_bits := take(bits, 4);
    post_count := 2;
    for 0..floor.part_count - 1 post_count += floor.classes[floor.classes_of_parts[it]].size;
    floor.posts = take_array(memory, Post, post_count);
    floor.order = take_array(memory, u8, post_count);
    if memory.ran_out return false;
    floor.posts[1].line = xx (1 << line_bits);
    for 2..post_count - 1 floor.posts[it].line = xx take(bits, line_bits);
    return sort_posts(floor);
}

read_heights :: (floor: *Line_Floor, bits: *Bits, heights: *s32) -> bool {
    HEIGHT_BITS :: s64.[8, 7, 7, 6];
    if !take(bits, 1) return false;
    heights[0] = xx take(bits, HEIGHT_BITS[floor.multiplier - 1]);
    heights[1] = xx take(bits, HEIGHT_BITS[floor.multiplier - 1]);
    next := heights + 2;
    for part: 0..floor.part_count - 1 {
        class := *floor.classes[floor.classes_of_parts[part]];
        choices := ifx class.choice_bits then next_entry(bits, class.chooser) else 0;
        if choices == NO_CODE return false;
        for 1..class.size {
            book := class.books[choices & ((1 << class.choice_bits) - 1)];
            choices >>= class.choice_bits;
            height := ifx book then next_entry(bits, book) else 0;
            if height == NO_CODE return false;
            next.* = xx height;
            next += 1;
        }
    }
    if has_run_out(bits.*) return false;
    unfold_heights(floor, heights);
    return true;
}

multiply_lines :: (floor: *Line_Floor, heights: *s32, spectrum: [] float32) {
    line := 0;
    level := level_of(floor, heights[0]);
    for 1..floor.order.count - 1 {
        post := floor.order.data[it];
        if heights[post] < 0 continue;
        next_line := cast(s64) floor.posts.data[post].line;
        next_level := level_of(floor, heights[post]);
        multiply_line(spectrum, line, next_line, level, next_level);
        line, level = next_line, next_level;
    }
    for line..spectrum.count - 1 spectrum.data[it] *= LEVELS[level];
}

#scope_file

NOT_USED: s32 : -1;

level_of :: (floor: *Line_Floor, height: s32) -> s32 {
    LAST_LEVEL :: 255;
    return clamp(height * cast(s32) floor.multiplier, 0, LAST_LEVEL);
}

read_class :: (class: *Class, bits: *Bits, setup: *Setup) -> bool {
    class.size = take(bits, 3) + 1;
    class.choice_bits = take(bits, 2);
    if class.choice_bits {
        class.chooser = take_codebook(bits, setup);
        if !class.chooser return false;
    }
    for 0..(1 << class.choice_bits) - 1 {
        number := take(bits, 8);
        if number > setup.codebooks.count return false;
        if number class.books[it] = *setup.codebooks[number - 1];
    }
    return true;
}

sort_posts :: (floor: *Line_Floor) -> are_distinct: bool {
    posts := floor.posts;
    for post: 0..posts.count - 1 {
        place := post;
        while place && posts[floor.order[place - 1]].line > posts[post].line {
            floor.order[place] = floor.order[place - 1];
            place -= 1;
        }
        floor.order[place] = xx post;
        if place && posts[floor.order[place - 1]].line == posts[post].line return false;
        if post < 2 continue;
        posts[post].below = floor.order[place - 1];
        posts[post].above = floor.order[place + 1];
    }
    return true;
}

unfold_heights :: (floor: *Line_Floor, heights: *s32) {
    RANGES :: s64.[256, 128, 86, 64];
    range := RANGES[floor.multiplier - 1];
    is_used: [MOST_POSTS] bool;
    is_used[0], is_used[1] = true;
    for post: 2..floor.posts.count - 1 {
        place := floor.posts.data[post];
        expected := expected_height(floor.posts.data, place, heights);
        distance := cast(s64) heights[post];
        if distance {
            is_used[place.below] = true;
            is_used[place.above] = true;
            is_used[post] = true;
        }
        heights[post] = xx move_height(expected, distance, range);
    }
    for 2..floor.posts.count - 1 if !is_used[it] heights[it] = NOT_USED;
}

expected_height :: (posts: *Post, place: Post, heights: *s32) -> s64 {
    first, last := posts[place.below].line, posts[place.above].line;
    from, to := cast(s64) heights[place.below], cast(s64) heights[place.above];
    change := abs(to - from) * (place.line - first) / (last - first);
    return ifx to < from then from - change else from + change;
}

move_height :: (expected: s64, distance: s64, range: s64) -> s64 {
    if !distance return expected;
    below, above := expected, range - expected;
    if distance >= 2 * min(below, above) return ifx above > below then distance else range - 1 - distance;
    return expected + ifx distance & 1 then -((distance + 1) >> 1) else distance >> 1;
}

multiply_line :: (spectrum: [] float32, first: s64, end: s64, first_level: s32, end_level: s32) {
    length := cast(s32) (end - first);
    rise := end_level - first_level;
    step := rise / length;
    rest := abs(rise) - abs(step) * length;
    extra_step := ifx rise < 0 then cast(s32) -1 else 1;
    level := first_level;
    error: s32 = 0;
    for first..min(end, spectrum.count) - 1 {
        spectrum.data[it] *= LEVELS[level];
        level += step;
        error += rest;
        if error >= length {
            error -= length;
            level += extra_step;
        }
    }
}

#import "Basic";
