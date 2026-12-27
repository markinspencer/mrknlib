#load "samples.jai";

Image_Sample :: struct {
    name: string;
    file_type: string;
    width: s32;
    height: s32;
    format: Pixel_Format;
    tolerance: s64;
    levels: s32;
    frames: s64;
    delays: [] float32;
    bytes: string;
    pixels: string;
}

before_exit := () {};
live_allocations: s64;
largest_request: s64;
guarded_region: *u8;

require :: (condition: bool, format: string, args: ..Any) {
    if condition return;
    print("FAIL %\n", tprint(format, ..args));
    before_exit();
    exit(1);
}

count_allocations :: (mode: Allocator_Mode, size: s64, old_size: s64, old_memory: *void, data: *void) -> *void {
    original := cast(*Allocator) data;
    largest_request = max(largest_request, size);
    makes_memory := mode == .ALLOCATE || (mode == .RESIZE && !old_memory);
    if makes_memory live_allocations += 1;
    if mode == .FREE && old_memory live_allocations -= 1;
    return original.proc(mode, size, old_size, old_memory, original.data);
}

Memory_Budget :: struct {
    original: Allocator;
    limit: s64;
    used: s64;
}

spend_budget :: (mode: Allocator_Mode, size: s64, old_size: s64, old_memory: *void, data: *void) -> *void {
    LABEL :: 16;
    budget := cast(*Memory_Budget) data;
    if mode != .ALLOCATE && mode != .RESIZE && mode != .FREE return null;
    label := ifx old_memory then cast(*s64) (cast(*u8) old_memory - LABEL) else null;
    memory: *u8;
    if mode != .FREE {
        if budget.used + size > budget.limit return null;
        memory = alloc(size + LABEL, budget.original);
        (cast(*s64) memory).* = size;
        memory += LABEL;
        budget.used += size;
        if label memcpy(memory, old_memory, min(size, label.*));
    }
    if label {
        budget.used -= label.*;
        free(label, budget.original);
    }
    return memory;
}

from_hex :: (text: string) -> [] u8 {
    digit :: (character: u8) -> u8 {
        return ifx character <= #char "9" then character - #char "0" else character - #char "a" + 10;
    }
    bytes := NewArray(text.count / 2, u8);
    for * bytes it.* = (digit(text[2 * it_index]) << 4) | digit(text[2 * it_index + 1]);
    return bytes;
}

place_before_guard_page :: (bytes: [] u8) -> [] u8 {
    PAGE :: 4096;
    MOST_PAGES :: 16;
    if !guarded_region {
        guarded_region = Win.VirtualAlloc(null, (MOST_PAGES + 1) * PAGE, Win.MEM_COMMIT | Win.MEM_RESERVE, Win.PAGE_READWRITE);
        previous: u32;
        guarded := Win.VirtualProtect(guarded_region + MOST_PAGES * PAGE, PAGE, Win.PAGE_NOACCESS, *previous);
        require(guarded_region && guarded, "the fixture could not make a guard page");
    }
    require(bytes.count <= MOST_PAGES * PAGE, "a sample of % bytes does not fit before the guard page", bytes.count);
    placed: [] u8 = .{bytes.count, guarded_region + MOST_PAGES * PAGE - bytes.count};
    memcpy(placed.data, bytes.data, bytes.count);
    return placed;
}

largest_difference :: (a: [] u8, b: [] u8) -> s64 {
    worst: s64;
    for a worst = max(worst, abs(cast(s64) it - b[it_index]));
    return worst;
}

check_picture :: (sample: Image_Sample, image: Image, pixels: [] u8, frame: s64) {
    require(image.width == sample.width && image.height == sample.height && image.format == sample.format && image.mip_levels == sample.levels,
        "% frame % is % by % % with % levels", sample.name, frame, image.width, image.height, image.format, image.mip_levels);
    require(image.pixels.count == pixels.count, "% frame % has % bytes instead of %", sample.name, frame, image.pixels.count, pixels.count);
    worst := largest_difference(image.pixels, pixels);
    require(worst <= sample.tolerance, "% frame % is off by %:\n%\nexpected\n%", sample.name, frame, worst, image.pixels, pixels);
}

check_sample :: (sample: Image_Sample) {
    bytes, pixels := from_hex(sample.bytes), from_hex(sample.pixels);
    defer array_free(bytes);
    defer array_free(pixels);
    frame_size := pixels.count / sample.frames;
    for file_type: string.[sample.file_type, tprint(".%", to_upper_copy(sample.file_type,, temp))] {
        image, error := decode_image(place_before_guard_page(bytes), file_type);
        require(!error, "% did not decode: %", sample.name, error);
        check_picture(sample, image, array_view(pixels, 0, frame_size), 0);
        release_image(*image);

        animation, animation_error := decode_image_animation(place_before_guard_page(bytes), file_type);
        require(!animation_error, "% did not decode as an animation: %", sample.name, animation_error);
        require(animation.frames.count == sample.frames && animation.delays.count == sample.frames, "% has % frames and % delays",
            sample.name, animation.frames.count, animation.delays.count);
        for animation.frames {
            check_picture(sample, it, array_view(pixels, it_index * frame_size, frame_size), it_index);
            delay := ifx sample.delays then sample.delays[it_index] else 0;
            require(abs(animation.delays[it_index] - delay) < 0.0001, "% frame % lasts % seconds", sample.name, it_index,
                animation.delays[it_index]);
        }
        release_image_animation(*animation);
        require(!animation.frames.data && !animation.delays.data, "a released animation keeps its frames");
    }
}

check_damage :: (sample: Image_Sample) -> accepted: s64, refused: s64 {
    bytes := from_hex(sample.bytes);
    defer array_free(bytes);
    accepted, refused: s64;
    before := live_allocations;

    ends_in_optional_space := bytes[bytes.count - 1] == #char " ";
    whole := bytes.count - ifx ends_in_optional_space then 1 else 0;
    for size: 0..whole-1 {
        image, error := decode_image(place_before_guard_page(array_view(bytes, 0, size)), sample.file_type);
        require(error && !image.pixels.data, "% cut to % of % bytes gave an image", sample.name, size, bytes.count);
        require(live_allocations == before, "% cut to % bytes leaked", sample.name, size);
        animation, animation_error := decode_image_animation(place_before_guard_page(array_view(bytes, 0, size)), sample.file_type);
        require(animation_error && !animation.frames.data && live_allocations == before, "% cut to % bytes gave an animation",
            sample.name, size);
        reset_temporary_storage();
    }

    for index: 0..bytes.count-1 for bit: 0..7 {
        damaged := place_before_guard_page(bytes);
        damaged[index] ^= cast(u8) (1 << bit);
        image, error := decode_image(damaged, sample.file_type);
        if error {
            refused += 1;
            require(!image.pixels.data, "% with byte % damaged gave an error and an image", sample.name, index);
        } else {
            accepted += 1;
            require(image_is_valid(image), "% with byte % damaged gave an invalid image", sample.name, index);
            release_image(*image);
        }
        if sample.frames > 1 {
            animation, animation_error := decode_image_animation(damaged, sample.file_type);
            require(!animation_error == (animation.frames.count > 0), "% with byte % damaged has % frames and the error \"%\"",
                sample.name, index, animation.frames.count, animation_error);
            release_image_animation(*animation);
        }
        require(live_allocations == before, "% with byte % damaged leaked", sample.name, index);
        reset_temporary_storage();
    }
    return accepted, refused;
}

#scope_file

Win :: #import "Windows";
