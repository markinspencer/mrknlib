#scope_module

add_m3d_voxels :: (file: *M3d_File, faces: *[..] M3d_Face) -> error: string {
    blocks: [..] M3d_Block;
    types, error := read_voxel_types(file);
    if error return error;
    for file.parts if it.name == "VOXD" {
        error = spend(*file.allowance, size_of(M3d_Block));
        block: M3d_Block;
        if !error block, error = read_block(file, it.content, types.count);
        if error return error;
        if block.cells array_add(*blocks, block);
    }
    if !blocks.count return "";

    farthest := 1;
    for blocks for axis: 0..2 farthest = max(farthest, -it.place[axis], it.place[axis] + it.size[axis]);
    first_normal := file.vertices.count;
    error = spend(*file.allowance, SIDES.count * size_of(M3d_Vertex));
    for SIDES array_add(*file.vertices, .{place = .{xyz = it.normal}});
    for blocks {
        if error break;
        error = add_block(file, it, types, 1 / cast(float32) farthest, first_normal, faces);
    }
    return error;
}

#scope_file

#import "Basic";

M3d_Voxel_Type :: struct {
    color: Color;
    skin: s32;
}

M3d_Block :: struct {
    place: [3] s64;
    size: [3] s64;
    cells: [] u16;
}

M3d_Side :: struct {
    normal: Vector3;
    corners: [6] u8;
}

EMPTY :: 0xFFFF;
CELLS_OF_A_RUN :: 128;

SIDES :: M3d_Side.[
    .{.{0, -1, 0}, .[0, 1, 2, 2, 1, 3]},
    .{.{0, 0, -1}, .[0, 4, 1, 1, 4, 5]},
    .{.{-1, 0, 0}, .[0, 2, 4, 2, 6, 4]},
    .{.{0, 1, 0},  .[4, 6, 5, 5, 6, 7]},
    .{.{0, 0, 1},  .[2, 7, 6, 7, 2, 3]},
    .{.{1, 0, 0},  .[1, 5, 7, 1, 7, 3]},
];

read_voxel_types :: (file: *M3d_File) -> [] M3d_Voxel_Type, error: string {
    _, reader := first_m3d_part(file, "VOXT");
    types: [..] M3d_Voxel_Type;
    while reader.rest {
        type: M3d_Voxel_Type;
        error: string;
        type.color, error = read_m3d_color(file, *reader);
        if !error _, error = read_m3d_name(file, *reader);
        read_m3d(*reader, [2] u8);
        items := read_m3d(*reader, u8);
        type.skin = read_m3d_index(*reader, file.sizes.skin);
        for 1..items if !error {
            read_m3d(*reader, u16);
            _, error = read_m3d_name(file, *reader);
        }
        if !error && reader.cut error = cut_off("VOXT");
        if !error error = spend(*file.allowance, size_of(M3d_Voxel_Type));
        if error return .[], error;
        array_add(*types, type);
    }
    return types, "";
}

read_block :: (file: *M3d_File, content: [] u8, types: s64) -> M3d_Block, error: string {
    if !file.sizes.block || !file.sizes.voxel return .{}, "It has voxels, but its header names no size for their numbers.";
    reader := M3d_Reader.{rest = content};
    block: M3d_Block;
    _, error := read_m3d_name(file, *reader);
    if error return block, error;
    for * block.place it.* = read_place(*reader, file.sizes.block);
    for * block.size it.* = read_m3d_count(*reader, file.sizes.block);
    read_m3d(*reader, [2] u8);
    if reader.cut return block, cut_off("VOXD");
    for block.size if !it return block, "";
    count := 1;
    for block.size {
        if count > MOST_STEPS / it return block, spend_steps(*file.allowance, MOST_STEPS + 1);
        count *= it;
    }
    most_runs := reader.rest.count / (1 + file.sizes.voxel);
    if count > most_runs * CELLS_OF_A_RUN return block, cut_off("VOXD");
    error = spend_steps(*file.allowance, count);
    if !error block.cells, error = allocate_values(*file.allowance, count, u16);
    if error return block, error;

    rest := block.cells;
    while rest {
        header := cast(s64) read_m3d(*reader, u8);
        repeated, run := (header & 0x80) != 0, min((header & 0x7F) + 1, rest.count);
        type: s64;
        for * array_view(rest, 0, run) {
            if !repeated || !it_index type = read_m3d_count(*reader, file.sizes.voxel);
            it.* = xx ifx type < types then type else EMPTY;
        }
        if reader.cut return block, cut_off("VOXD");
        rest = array_view(rest, run);
    }
    return block, "";
}

read_place :: (reader: *M3d_Reader, size: s64) -> s64 {
    if size == {
        case 1; return read_m3d(reader, s8);
        case 2; return read_m3d(reader, s16);
    }
    return read_m3d(reader, s32);
}

add_block :: (file: *M3d_File, block: M3d_Block, types: [] M3d_Voxel_Type, size: float32, first_normal: s64, faces: *[..] M3d_Face) -> error: string {
    width, height, depth := block.size[0], block.size[1], block.size[2];
    layer := width * depth;
    for y: 0..height - 1 for z: 0..depth - 1 for x: 0..width - 1 {
        cell := y * layer + z * width + x;
        type := block.cells[cell];
        if type == EMPTY continue;
        at_border := bool.[y == 0, z == 0, x == 0, y == height - 1, z == depth - 1, x == width - 1];
        neighbors := s64.[-layer, -width, -1, layer, width, 1];
        corners: [8] s32;
        for * corners it.* = M3D_NONE;
        for side, s: SIDES if at_border[s] || block.cells[cell + neighbors[s]] == EMPTY {
            error := spend(*file.allowance, 4 * size_of(M3d_Vertex) + 2 * size_of(M3d_Face));
            if error return error;
            for corner: side.corners if corners[corner] < 0 {
                corners[corner] = xx file.vertices.count;
                place := Vector3.{xx (block.place[0] + x + (corner & 1)), xx (block.place[1] + y + (corner >> 2)), xx (block.place[2] + z + ((corner >> 1) & 1))};
                array_add(*file.vertices, .{place = .{xyz = place * size}, color = types[type].color, skin = types[type].skin});
            }
            for first: s64.[0, 3] {
                face: M3d_Face;
                for * face.corners it.* = .{vertex = corners[side.corners[first + it_index]], normal = xx (first_normal + s)};
                array_add(faces, face);
            }
        }
    }
    return "";
}
