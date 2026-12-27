TextureCubemap :: Texture2D;

CubemapLayout :: enum s32 {
    AUTO_DETECT;
    LINE_VERTICAL;
    LINE_HORIZONTAL;
    CROSS_THREE_BY_FOUR;
    CROSS_FOUR_BY_THREE;
}

load_texture_cubemap :: (image: Image, layout: CubemapLayout) -> TextureCubemap, string {
    #if D3D12 {
        return .{}, refused_without_vulkan("load_texture_cubemap");
    } else {
        cubemap, error := upload_cubemap(image, layout);
        if error logging.report_error("%", error);
        return cubemap, error;
    }
}

#scope_file

graphics :: #import "mrknlib/render_state"(Color, Texture2D, FrameStats);
using graphics;
platform :: #import "mrknlib/platform";
using platform;

#if !D3D12 {
    SIDES :: 6;
    PIXEL_BYTES :: 4;

    Arrangement :: struct {
        columns, rows: s64;
        places: [SIDES] [2] s64;
        error: string;
    }

    ARRANGEMENTS :: Arrangement.[
        .{1, 6, .[.[0, 0], .[0, 1], .[0, 2], .[0, 3], .[0, 4], .[0, 5]], "LINE_VERTICAL needs an image of 6 equal squares, one below the other."},
        .{6, 1, .[.[0, 0], .[1, 0], .[2, 0], .[3, 0], .[4, 0], .[5, 0]], "LINE_HORIZONTAL needs an image of 6 equal squares, one beside the other."},
        .{3, 4, .[.[1, 1], .[1, 3], .[1, 0], .[1, 2], .[0, 1], .[2, 1]], "CROSS_THREE_BY_FOUR needs an image of 3 by 4 equal squares."},
        .{4, 3, .[.[2, 1], .[0, 1], .[1, 0], .[1, 2], .[1, 1], .[3, 1]], "CROSS_FOUR_BY_THREE needs an image of 4 by 3 equal squares."}
    ];

    upload_cubemap :: (image: Image, layout: CubemapLayout) -> TextureCubemap, error: string {
        if window.handle == null return .{}, NO_WINDOW;
        valid, error := is_image_valid(image);
        if !valid return .{}, error;
        arrangement:, error = arrangement_of(image, layout);
        if error return .{}, error;
        source:, copied:, error = with_rgba8_pixels(image);
        if error return .{}, error;
        defer if copied unload_image(source);

        size := image.width / arrangement.columns;
        levels := min(image.mipmaps, full_mip_levels(size, size));
        sides:, error = cut_sides(source, arrangement, size, levels);
        if error return .{}, error;
        defer free(sides.data);

        width, height := drawable_size();
        window.stop_renderer = backend.shutdown;
        id:, error = backend.create_cubemap(window.handle, width, height, xx size, sides, levels);
        if error return .{}, error;
        backend.set_texture_filter(id, ifx levels > 1 then .TRILINEAR else .BILINEAR);
        backend.set_texture_wrap(id, .CLAMP);
        return .{id = id, width = xx size, height = xx size, mipmaps = levels}, "";
    }

    arrangement_of :: (image: Image, layout: CubemapLayout) -> Arrangement, error: string {
        fits :: (image: Image, using arrangement: Arrangement) -> bool {
            size := image.width / columns;
            return size > 0 && image.width == size * columns && image.height == size * rows;
        }
        if layout == {
            case .AUTO_DETECT;
                for ARRANGEMENTS if fits(image, it) return it, "";
                return .{}, "The size of this image fits no cubemap. Use 6 equal squares in a line, or a cross of 4 by 3 or 3 by 4 squares.";
            case .LINE_VERTICAL;       #through;
            case .LINE_HORIZONTAL;     #through;
            case .CROSS_THREE_BY_FOUR; #through;
            case .CROSS_FOUR_BY_THREE;
                chosen := ARRANGEMENTS[cast(s64) layout - 1];
                return chosen, ifx fits(image, chosen) then "" else chosen.error;
        }
        return .{}, "Choose one of the CubemapLayout values.";
    }

    cut_sides :: (image: Image, arrangement: Arrangement, size: s64, levels: s64) -> [] u8, error: string {
        bytes := 0;
        for 0..levels - 1 bytes += SIDES * bytes_of_side(max(size >> it, 1));
        sides, error := allocate_bytes(bytes);
        if error return .{}, error;
        larger: Mip_Level;
        start := sides.data;
        for level: 0..levels - 1 {
            edge := max(size >> level, 1);
            picture := image_level(image, level);
            fits := picture.width == edge * arrangement.columns && picture.height == edge * arrangement.rows;
            for arrangement.places {
                side := Mip_Level.{start + it_index * bytes_of_side(edge), edge, edge, edge * PIXEL_BYTES};
                if fits {
                    row := cast(s64) picture.width * PIXEL_BYTES;
                    corner := picture.data.data + it[1] * edge * row + it[0] * side.stride;
                    for y: 0..edge - 1 memcpy(side.pixels + y * side.stride, corner + y * row, side.stride);
                } else {
                    source := larger;
                    source.pixels += it_index * bytes_of_side(larger.width);
                    build_mip_level(source, side);
                }
            }
            larger = .{start, edge, edge, edge * PIXEL_BYTES};
            start += SIDES * bytes_of_side(edge);
        }
        return sides, "";
    }

    bytes_of_side :: (edge: s64) -> s64 {
        return edge * edge * PIXEL_BYTES;
    }
}
