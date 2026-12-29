#load "samples.jai";

Image_Sample :: struct {
    name: string;
    file_type: string;
    width: s32;
    height: s32;
    format: PixelFormat;
    tolerance: s64;
    levels: s32;
    frames: s64;
    delays: [] float32;
    bytes: string;
    pixels: string;
}

before_exit := () {};
live_allocations: s64;
requested_bytes: s64;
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
    if mode == .ALLOCATE || mode == .RESIZE requested_bytes += size;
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
    require(image.width == sample.width && image.height == sample.height && image.format == sample.format && image.mipmaps == sample.levels,
        "% frame % is % by % % with % levels", sample.name, frame, image.width, image.height, image.format, image.mipmaps);
    require(image.data.count == pixels.count, "% frame % has % bytes instead of %", sample.name, frame, image.data.count, pixels.count);
    worst := largest_difference(image.data, pixels);
    require(worst <= sample.tolerance, "% frame % is off by %:\n%\nexpected\n%", sample.name, frame, worst, image.data, pixels);
}

picture_at :: (animation: Image, frame: s64) -> Image {
    size := get_pixel_data_size(animation.width, animation.height, animation.format, animation.mipmaps);
    picture := animation;
    picture.data = array_view(animation.data, frame * size, size);
    return picture;
}

check_sample :: (sample: Image_Sample) {
    bytes, pixels := from_hex(sample.bytes), from_hex(sample.pixels);
    defer array_free(bytes);
    defer array_free(pixels);
    frame_size := pixels.count / sample.frames;
    for file_type: string.[sample.file_type, tprint(".%", to_upper_copy(sample.file_type,, temp))] {
        image, error := load_image_from_memory(file_type, place_before_guard_page(bytes));
        require(!error, "% did not decode: %", sample.name, error);
        check_picture(sample, image, array_view(pixels, 0, frame_size), 0);
        unload_image(image);

        delays: [..] float32;
        defer array_free(delays);
        animation, frames, animation_error := load_image_anim_from_memory(file_type, place_before_guard_page(bytes), *delays);
        require(!animation_error, "% did not decode as an animation: %", sample.name, animation_error);
        require(frames == sample.frames && delays.count == sample.frames, "% has % frames and % delays", sample.name, frames, delays.count);
        for 0..frames - 1 {
            check_picture(sample, picture_at(animation, it), array_view(pixels, it * frame_size, frame_size), it);
            delay := ifx sample.delays then sample.delays[it] else 0;
            require(abs(delays[it] - delay) < 0.0001, "% frame % lasts % seconds", sample.name, it, delays[it]);
        }
        unload_image(animation);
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
        image, error := load_image_from_memory(sample.file_type, place_before_guard_page(array_view(bytes, 0, size)));
        require(error && !image.data.data, "% cut to % of % bytes gave an image", sample.name, size, bytes.count);
        require(live_allocations == before, "% cut to % bytes leaked", sample.name, size);
        delays: [..] float32;
        animation, frames, animation_error := load_image_anim_from_memory(sample.file_type, place_before_guard_page(array_view(bytes, 0, size)), *delays);
        require(animation_error && !animation.data.data && !frames && !delays.data && live_allocations == before, "% cut to % bytes gave an animation",
            sample.name, size);
        reset_temporary_storage();
    }

    for index: 0..bytes.count-1 for bit: 0..7 {
        damaged := place_before_guard_page(bytes);
        damaged[index] ^= cast(u8) (1 << bit);
        image, error := load_image_from_memory(sample.file_type, damaged);
        if error {
            refused += 1;
            require(!image.data.data, "% with byte % damaged gave an error and an image", sample.name, index);
        } else {
            accepted += 1;
            require(is_image_valid(image), "% with byte % damaged gave an invalid image", sample.name, index);
            unload_image(image);
        }
        if sample.frames > 1 {
            animation, frames, animation_error := load_image_anim_from_memory(sample.file_type, damaged);
            require(!animation_error == (frames > 0), "% with byte % damaged has % frames and the error \"%\"",
                sample.name, index, frames, animation_error);
            unload_image(animation);
        }
        require(live_allocations == before, "% with byte % damaged leaked", sample.name, index);
        reset_temporary_storage();
    }
    return accepted, refused;
}

put_big32 :: (bytes: [] u8, at: s64, value: s64) {
    for 0..3 bytes[at + it] = cast,trunc(u8) (value >> (24 - 8 * it));
}

png_with_header :: (png: [] u8, width: s64, height: s64, depth: u8, color_type: u8, interlaced := false) -> [] u8 {
    HEADER :: 12;
    HEADER_END :: 29;
    bytes := array_copy(png,, temp);
    put_big32(bytes, 16, width);
    put_big32(bytes, 20, height);
    bytes[24] = depth;
    bytes[25] = color_type;
    bytes[28] = xx interlaced;
    put_big32(bytes, HEADER_END, compute_crc32(array_view(bytes, HEADER, HEADER_END - HEADER)));
    return bytes;
}

#scope_file

Win :: #import "Windows";
