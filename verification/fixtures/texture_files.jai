#import "Basic";
#import "File_Utilities";
#import "Math";
#import "String";
#import "mrknlib";
#load "image_samples/checks.jai";
#load "texture_samples/samples.jai";
Temporary :: #import "Extensions/File";

Unpacked_Sample :: struct {
    format: PixelFormat;
    width: s32;
    height: s32;
    levels: s32;
    blocks: string;
    colors: string;
}

LARGEST_PEP :: 4096;

folder: Temporary.Temp_Dir;
original_allocator: Allocator;

remove_folder :: () {
    Temporary.remove_temp_dir(*folder);
}

expect_error :: (name: string, error: string, part: string) {
    require(contains(error, part), "% gave the error \"%\" without \"%\"", name, error, part);
}

expect_same_bytes :: (name: string, actual: [] u8, expected: [] u8) {
    require(cast(string) actual == cast(string) expected, "% has % bytes that differ from the % expected ones:\n%\n%",
            name, actual.count, expected.count, actual, expected);
}

sample_named :: (name: string) -> Image_Sample {
    for TEXTURE_SAMPLES if it.name == name return it;
    require(false, "there is no sample %", name);
    return .{};
}

expect_refused :: (name: string, bytes: [] u8, file_type: string, reason: string) {
    MOST_REQUESTED :: 1 << 20;
    before := live_allocations;
    largest_request = 0;
    image, error := load_image_from_memory(file_type, bytes);
    expect_error(name, error, reason);
    require(!image.data.data && live_allocations == before, "% left memory behind", name);
    require(largest_request < MOST_REQUESTED, "% allocated % bytes before it failed", name, largest_request);
}

changed :: (sample: string, at: s64, change: string) -> [] u8 {
    bytes := from_hex(sample_named(sample).bytes,, temp);
    for from_hex(change,, temp) bytes[at + it_index] = it;
    return bytes;
}

check_samples :: () {
    for TEXTURE_SAMPLES check_sample(it);
    print("% files\n", TEXTURE_SAMPLES.count);
}

check_every_damage :: () {
    accepted, refused: s64;
    for TEXTURE_SAMPLES {
        more_accepted, more_refused := check_damage(it);
        accepted += more_accepted;
        refused += more_refused;
    }
    print("Damage: % changed bits refused, % still an image\n", refused, accepted);
}

check_wrong_values :: () {
    KTX :: "ktx COMPRESSED_DXT1_RGB";
    expect_refused("KTX 2", changed(KTX, 5, "3230"), "ktx", "KTX 2 files are not supported");
    expect_refused("KTX with the highest byte first", changed(KTX, 12, "04030201"), "ktx", "lowest byte first");
    expect_refused("KTX with depth", changed(KTX, 44, "02000000"), "ktx", "single flat picture");
    expect_refused("KTX with elements", changed(KTX, 48, "02000000"), "ktx", "single flat picture");
    expect_refused("KTX cubemap", changed(KTX, 52, "06000000"), "ktx", "single flat picture");
    expect_refused("KTX with an unknown format", changed(KTX, 28, "ffffffff"), "ktx", "unsupported pixel format");
    expect_refused("KTX without width", changed(KTX, 36, "00000000"), "ktx", "width and height");
    expect_refused("KTX with the largest size", changed(KTX, 36, "ffffffffffffffff"), "ktx", "impossible size");
    expect_refused("KTX above the limit", changed(KTX, 36, "ffffff7fffffff7f"), "ktx", "2147483647");
    expect_refused("wide KTX", changed(KTX, 36, "0010000000100000"), "ktx", "cut short");
    expect_refused("KTX with 4 levels in 7 by 5 pixels", changed(KTX, 56, "04000000"), "ktx", "mip");
    expect_refused("KTX with the most levels", changed(KTX, 56, "ffffffff"), "ktx", "impossible size");
    expect_refused("KTX with a long note", changed(KTX, 60, "ffffffff"), "ktx", "cut short");
    expect_refused("KTX with a wrong level size", changed(KTX, 64, "21000000"), "ktx", "wrong size");
    expect_refused("KTX with the largest level size", changed(KTX, 64, "ffffffff"), "ktx", "wrong size");
    expect_refused("KTX with a wrong second level", changed(KTX, 64 + 4 + 32, "10000000"), "ktx", "wrong size");
    expect_refused("raylib's KTX with a wrong level size", changed("ktx rgba from raylib", 64, "3d000000"), "ktx", "wrong size");

    PKM :: "pkm COMPRESSED_ETC2_RGB";
    expect_refused("PKM with one channel", changed(PKM, 6, "0005"), "pkm", "Only PKM files with");
    expect_refused("PKM without width", changed(PKM, 8, "0000000800000005"), "pkm", "width and height");
    expect_refused("PKM with two sizes", changed(PKM, 12, "0009"), "pkm", "do not fit together");
    expect_refused("PKM with the largest size", changed(PKM, 8, "fffcfffcfffcfffc"), "pkm", "cut short");

    PVR :: "pvr COMPRESSED_DXT1_RGBA";
    expect_refused("PVR with an unknown format", changed(PVR, 8, "63"), "pvr", "unsupported pixel format");
    expect_refused("PVR with unknown channels", changed("pvr UNCOMPRESSED_R5G6B5", 12, "06"), "pvr", "unsupported pixel format");
    expect_refused("PVR without height", changed(PVR, 24, "00000000"), "pvr", "width and height");
    expect_refused("PVR with the largest size", changed(PVR, 24, "ffffffffffffffff"), "pvr", "impossible size");
    expect_refused("PVR above the limit", changed(PVR, 24, "ffffff7fffffff7f"), "pvr", "2147483647");
    expect_refused("PVR with depth", changed(PVR, 32, "02000000"), "pvr", "single flat picture");
    expect_refused("PVR with surfaces", changed(PVR, 36, "02000000"), "pvr", "single flat picture");
    expect_refused("PVR cubemap", changed(PVR, 40, "06000000"), "pvr", "single flat picture");
    expect_refused("PVR with 5 levels in 9 by 6 pixels", changed(PVR, 44, "05000000"), "pvr", "mip");
    expect_refused("PVR with the most levels", changed(PVR, 44, "ffffffff"), "pvr", "impossible size");
    expect_refused("PVR with a long note", changed(PVR, 48, "ffffffff"), "pvr", "cut short");

    expect_refused("ASTC with blocks of 5 by 4", changed("astc 4x4", 4, "05"), "astc", "5 by 4 by 1");
    expect_refused("ASTC with blocks of 0 by 0", changed("astc 4x4", 4, "0000"), "astc", "0 by 0 by 1");
    expect_refused("ASTC with depth", changed("astc 4x4", 13, "02"), "astc", "volume");
    expect_refused("ASTC without width", changed("astc 4x4", 7, "000000"), "astc", "width and height");
    expect_refused("ASTC with the largest size", changed("astc 8x8", 7, "ffffffffffff"), "astc", "2147483647");
    expect_refused("large ASTC", changed("astc 8x8", 7, "002000002000"), "astc", "cut short");

    expect_refused("PEP with an unknown model", changed("pep model 0", 1, "03"), "pep", "unknown model");
    expect_refused("PEP with more pixels than data", changed("pep model 0", 4, "7f"), "pep", "cut short");
    expect_refused("PEP with less data than pixels", changed("pep model 0", 4, "04"), "pep", "cut short");
    expect_refused("PEP with the most data", changed("pep model 0", 4, "ffffffff7f"), "pep", "cut short");
    print("Wrong values in headers\n");
}

check_dds_cubemap :: () {
    HEADER_SIZE :: 128;
    BLOCK_SIZE :: 8;
    header: [HEADER_SIZE / 4] u32;
    memcpy(*header[0], "DDS ".data, 4);
    header[1] = 124;
    header[3] = 4;
    header[4] = 4;
    header[19] = 32;
    header[20] = 0x4;
    memcpy(*header[21], "DXT1".data, 4);
    header[27] = 0x1008;
    header[28] = 0xfe00;
    bytes: [HEADER_SIZE + 6 * BLOCK_SIZE] u8;
    memcpy(bytes.data, header.data, HEADER_SIZE);
    for HEADER_SIZE..bytes.count-1 bytes[it] = xx it;

    image, error := load_image_from_memory("dds", bytes);
    require(!error, "a DDS cubemap gave %", error);
    defer unload_image(image);
    require(image.width == 4 && image.height == 4 && image.format == .COMPRESSED_DXT1_RGB, "the side of a DDS cubemap is %", image);
    expect_same_bytes("a DDS cubemap", image.data, array_view(bytes, HEADER_SIZE, BLOCK_SIZE));
    print("First side of a DDS cubemap\n");
}

check_large_pep_in_few_bytes :: () {
    MOST_BYTES :: 200 << 20;
    BLACK_AND_WHITE_WITHOUT_SMALL_SIZE :: "4c";
    before := live_allocations;
    for model: string.["00", "01", "02"] for data: string.["00000000", "ffffffff", "55aa55aa"] {
        largest_request = 0;
        bytes := from_hex(tprint("%1%2ffffff04%3", BLACK_AND_WHITE_WITHOUT_SMALL_SIZE, model, data),, temp);
        image, error := load_image_from_memory("pep", place_before_guard_page(bytes));
        require(contains(error, "PEP") && !image.data.data, "a large PEP file gave % bytes and \"%\"", image.data.count, error);
        require(live_allocations == before && largest_request < MOST_BYTES, "a large PEP file asked for % bytes", largest_request);
    }
    print("PEP files that claim % by % pixels\n", LARGEST_PEP, LARGEST_PEP);
}

check_budgets :: () {
    refusals := 0;
    for sample: TEXTURE_SAMPLES {
        bytes := from_hex(sample.bytes);
        defer array_free(bytes);
        limit := 0;
        while true {
            budget := Memory_Budget.{context.allocator, limit, 0};
            push_allocator(spend_budget, *budget);
            image, error := load_image_from_memory(sample.file_type, bytes);
            unload_image(image);
            require(budget.used == 0, "% kept % bytes of %", sample.name, budget.used, limit);
            if !error break;
            require(contains(error, "memory"), "% in % bytes gave the error %", sample.name, limit, error);
            limit += ifx limit < 3000 then 24 else 50000;
            refusals += 1;
            reset_temporary_storage();
        }
    }
    print("Memory budgets, % refusals\n", refusals);
}

blocks_of :: (sample: Unpacked_Sample) -> Image {
    return .{data = from_hex(sample.blocks), width = sample.width, height = sample.height, mipmaps = sample.levels,
             format = sample.format, allocator = context.allocator};
}

check_unpacking :: () {
    for sample: UNPACKED_SAMPLES {
        name := tprint("% with % by % pixels", sample.format, sample.width, sample.height);
        colors := from_hex(sample.colors);
        defer array_free(colors);
        image := blocks_of(sample);
        done, error := image_decompress(*image);
        require(done && !error, "% was not unpacked: %", name, error);
        require(image.format == .UNCOMPRESSED_R8G8B8A8 && image.width == sample.width && image.height == sample.height
                && image.mipmaps == sample.levels, "% became %", name, image);
        expect_same_bytes(name, image.data, colors);
        unload_image(image);
        reset_temporary_storage();
    }
    print("% pictures unpacked\n", UNPACKED_SAMPLES.count);
}

check_refused_unpacking :: () {
    image := blocks_of(UNPACKED_SAMPLES[0]);
    defer unload_image(image);
    before := image;
    limit := 0;
    while limit < UNPACKED_SAMPLES[0].colors.count / 2 {
        budget := Memory_Budget.{original_allocator, limit, 0};
        image.allocator = .{spend_budget, *budget};
        done, error := image_decompress(*image);
        require(!done && contains(error, "memory") && image.data.data == before.data.data && image.format == before.format && !budget.used,
                "unpacking in % bytes gave % and \"%\"", limit, image.format, error);
        limit += 500;
    }
    image.allocator = .{};
    done, error := image_decompress(*image);
    expect_error("an image that borrows its pixels", error, "image_copy()");
    require(!done && image.data.data == before.data.data && image.format == before.format, "an image that borrows its pixels changed");
    image.allocator = before.allocator;

    for name: string.["ktx COMPRESSED_ASTC_4x4_RGBA", "ktx COMPRESSED_ASTC_8x8_RGBA", "ktx COMPRESSED_PVRT_RGB", "ktx COMPRESSED_PVRT_RGBA"] {
        kept := load_image_from_memory("ktx", from_hex(sample_named(name).bytes,, temp));
        defer unload_image(kept);
        same := kept;
        done, error := image_decompress(*kept);
        expect_error(name, error, "cannot unpack");
        require(!done && kept.data.data == same.data.data && kept.format == same.format, "% changed", name);
    }

    pixels := gen_image_color(3, 2, RED);
    defer unload_image(pixels);
    same := pixels;
    done, error = image_decompress(*pixels);
    require(done && !error && pixels.data.data == same.data.data && pixels.format == same.format, "an uncompressed image changed");
    nothing: Image;
    done, error = image_decompress(*nothing);
    require(!done && error && !nothing.data.data, "an empty image was unpacked");
    print("Refused unpacking\n");
}

check_ktx_writing :: () {
    WRITTEN_ALIKE :: 24;
    for sample: array_view(TEXTURE_SAMPLES, 0, WRITTEN_ALIKE) {
        expected := from_hex(sample.bytes);
        defer array_free(expected);
        image, error := load_image_from_memory("ktx", expected);
        require(!error, error);
        defer unload_image(image);
        written, write_error := export_image_to_memory(image, "ktx");
        require(!write_error, "% was not written: %", sample.name, write_error);
        defer array_free(written);
        expect_same_bytes(sample.name, written, expected);
        if bytes_per_pixel(image.format) continue;
        for file_type: string.["png", "pep"] {
            refused, reason := export_image_to_memory(image, file_type);
            expect_error(sample.name, reason, "can only be written as ktx files");
            require(!refused.data, "% gave % bytes", sample.name, file_type);
        }
    }
    print("KTX files of % formats\n", WRITTEN_ALIKE);
}

check_same_pixels_in_pep :: (name: string, image: Image) -> [] u8 {
    written, error := export_image_to_memory(image, "pep");
    require(!error, "% was not written: %", name, error);
    colors, copy_error := image_copy(image);
    require(!copy_error, copy_error);
    defer unload_image(colors);
    image_format(*colors, .UNCOMPRESSED_R8G8B8A8);
    read, read_error := load_image_from_memory("pep", written);
    require(!read_error && read.width == image.width && read.height == image.height, "% was not read again: %", name, read_error);
    defer unload_image(read);
    expect_same_bytes(name, read.data, colors.data);
    return written;
}

check_pep_writing :: () {
    for name: string.["one pixel", "black and white", "256 colors", "wide", "model 0", "model 1", "model 2"] {
        sample := sample_named(tprint("pep %", name));
        pixels := from_hex(sample.pixels);
        defer array_free(pixels);
        written := check_same_pixels_in_pep(name, .{data = pixels, width = sample.width, height = sample.height});
        defer array_free(written);
        expect_same_bytes(name, written, from_hex(sample.bytes,, temp));
    }

    WHITE_FIRST :: Color.[WHITE, BLACK, BLACK, WHITE, WHITE, BLACK];
    array_free(check_same_pixels_in_pep("white first", .{data = .{size_of(type_of(WHITE_FIRST)), xx WHITE_FIRST.data}, width = 3, height = 2}));
    for format: PixelFormat.[.UNCOMPRESSED_GRAYSCALE, .UNCOMPRESSED_R5G6B5, .UNCOMPRESSED_R8G8B8] {
        image := gen_image_checked(40, 30, 4, 7, .{10, 20, 30, 255}, .{200, 100, 50, 255});
        image_format(*image, format);
        array_free(check_same_pixels_in_pep(tprint("%", format), image));
        unload_image(image);
    }

    many := gen_image_color(257, 1, BLACK);
    defer unload_image(many);
    for 0..255 image_draw_pixel(*many, xx it, 0, .{cast(u8) it, 1, 2, 255});
    expect_unwritable("257 colors", many, "at most 256 colors");
    for size: ([2] s32).[.[LARGEST_PEP + 1, 1], .[1, LARGEST_PEP + 1]] {
        long := gen_image_color(size[0], size[1], RED);
        defer unload_image(long);
        expect_unwritable("a long image", long, "at most 4096 pixels");
    }
    for size: ([2] s32).[.[LARGEST_PEP, 1], .[1, LARGEST_PEP], .[256, 256], .[257, 1]] {
        long := gen_image_color(size[0], size[1], RED);
        defer unload_image(long);
        array_free(check_same_pixels_in_pep(tprint("% by % pixels", size[0], size[1]), long));
    }
    check_budgets_for_pep(many);
    print("PEP files\n");
}

expect_unwritable :: (name: string, image: Image, reason: string) {
    before := live_allocations;
    bytes, error := export_image_to_memory(image, "pep");
    expect_error(name, error, reason);
    require(!bytes.data && live_allocations == before, "% left memory behind", name);
}

check_budgets_for_pep :: (image: Image) {
    first := image;
    first.width -= 1;
    first.data.count -= size_of(Color);
    whole, whole_error := export_image_to_memory(first, "pep");
    require(!whole_error, whole_error);
    defer array_free(whole);
    limit := 0;
    while true {
        budget := Memory_Budget.{context.allocator, limit, 0};
        push_allocator(spend_budget, *budget);
        bytes, error := export_image_to_memory(first, "pep");
        require((bytes.data != null) == !error, "PEP in % bytes gave \"%\"", limit, error);
        if !error {
            array_free(bytes);
            require(budget.used == 0, "PEP left % bytes", budget.used);
            break;
        }
        require(budget.used == 0, "PEP left % bytes of %", budget.used, limit);
        limit += 20011;
        reset_temporary_storage();
    }
}

check_paths :: () {
    sample := sample_named("ktx COMPRESSED_ETC2_RGB");
    image := load_image_from_memory("ktx", from_hex(sample.bytes,, temp));
    defer unload_image(image);
    path := tprint("%/Moss.KTX", folder.path);
    ok, error := export_image(image, path);
    require(ok, "% was not written: %", path, error);
    read, read_error := load_image(path);
    require(!read_error && read.format == image.format && read.mipmaps == image.mipmaps, "% became % (%)", path, read, read_error);
    expect_same_bytes(path, read.data, image.data);
    unload_image(read);

    path = tprint("%/moss.png", folder.path);
    ok, error = export_image(image, path);
    require(!ok, "blocks were written as PNG");
    expect_error(path, error, "can only be written as ktx files");
    require(!file_exists(path), "a refused export left a file");
    print("Files\n");
}

check_types :: () {
    for TEXTURE_SAMPLES if it.file_type != "pep" {
        image, error := load_image_from_memory("png", from_hex(it.bytes,, temp));
        require(!error && image.format == it.format, "% was not recognized: %", it.name, error);
        unload_image(image);
        reset_temporary_storage();
    }
    bytes := from_hex(sample_named("pep model 0").bytes,, temp);
    image, error := load_image_from_memory("", bytes);
    require(error && !image.data.data, "a PEP file has no signature and was still recognized");
    print("Types\n");
}

main :: () {
    original_allocator = context.allocator;
    context.allocator = .{count_allocations, *original_allocator};
    failure: Temporary.Fs_Failure;
    folder, failure = Temporary.make_temp_dir("mrknlib-textures-");
    require(!Temporary.failed(failure), "the fixture could not make a folder");
    before_exit = remove_folder;
    before := live_allocations;

    check_samples();
    check_every_damage();
    check_wrong_values();
    check_dds_cubemap();
    check_large_pep_in_few_bytes();
    check_budgets();
    check_unpacking();
    check_refused_unpacking();
    check_ktx_writing();
    check_pep_writing();
    check_paths();
    check_types();

    require(live_allocations == before, "% allocations are left", live_allocations - before);
    remove_folder();
    print("PASS texture files\n");
}
