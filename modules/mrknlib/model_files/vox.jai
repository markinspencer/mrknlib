#scope_module

load_vox :: (file_name: string) -> Model, error: string {
    push_allocator(context.default_allocator);
    bytes, unreadable := read_file_data(file_name);
    if unreadable return .{}, unreadable;
    defer array_free(bytes);

    model: Model;
    file, error := open_vox(bytes, file_name);
    if !error model, error = vox_model(*file);
    if !error error = adopt_model(*model);
    if error return .{}, tprint("Could not load %. %", file_name, error);
    return model, "";
}

Vox_File :: struct {
    name: string;
    size: [3] s64;
    after_size: [] u8;
    colors: [256] Color;
    allowance: Allowance;
}

open_vox :: (bytes: [] u8, file_name: string) -> Vox_File, error: string {
    file := Vox_File.{name = file_name, colors = usual_colors()};
    if !String.begins_with(cast(string) bytes, "VOX ") return file, "It is not a VOX file.";
    if bytes.count < FILE_HEADER_BYTES return file, "It is cut off inside the header.";
    version := number_at(bytes, 4);
    if version != 150 && version != 200 return file, tprint("It has VOX version %. Only versions 150 and 200 can be read.", version);

    models := 0;
    rest := array_view(bytes, FILE_HEADER_BYTES);
    while rest.count >= CHUNK_HEADER_BYTES {
        name, content, error := take_chunk(*rest);
        if !error && name == "SIZE" {
            file.size, error = read_size(content);
            file.after_size = rest;
            models += 1;
        }
        if !error && name == "RGBA" error = read_colors(content, *file.colors);
        if error return file, error;
    }
    if !models return file, "It has no model.";
    if models > 1 logging.warn("%: It has % models. Only the last one is loaded.", file_name, models);
    return file, "";
}

vox_model :: (file: *Vox_File) -> Model, error: string {
    grid, error := fill_grid(file);
    defer array_free(grid.cells);
    if error return .{}, error;
    sides := 0;
    for color, cell: grid.cells if color for grid.neighbors if !grid.cells[cell + it] sides += 1;
    if !sides return .{}, "Its model has no voxels.";

    model: Model;
    error = allocate_meshes(file, sides, *model);
    if error {
        free_parts(*model);
        return .{}, error;
    }
    side := 0;
    for color, cell: grid.cells if color for grid.neighbors if !grid.cells[cell + it] {
        put_side(*model.meshes[side / SIDES_PER_MESH], side % SIDES_PER_MESH, SIDES[it_index], place_of(grid, cell), file.colors[color]);
        side += 1;
    }
    model.materials = NewArray(1, Material);
    model.materials[0] = load_material_default();
    return model, "";
}

#scope_file

#import "Basic";
String :: #import "String";

FILE_HEADER_BYTES :: 8;
CHUNK_HEADER_BYTES :: 12;
MOST_VOXELS_IN_A_ROW :: 256;
SIDES_PER_MESH :: 16383;
VOXEL_SIZE :: 0.25;

Voxel :: struct {
    x, y, z: u8;
    color: u8;
}

Grid :: struct {
    cells: [] u8;
    width, height, depth: s64;
    neighbors: [6] s64;
}

Side :: struct {
    normal: Vector3;
    corners: [4] Vector3;
}

SIDES :: Side.[
    .{.{-1, 0, 0}, .[.{0, 0, 0}, .{0, 1, 0}, .{0, 1, 1}, .{0, 0, 1}]},
    .{.{1, 0, 0},  .[.{1, 0, 1}, .{1, 1, 1}, .{1, 1, 0}, .{1, 0, 0}]},
    .{.{0, -1, 0}, .[.{0, 0, 0}, .{0, 0, 1}, .{1, 0, 1}, .{1, 0, 0}]},
    .{.{0, 1, 0},  .[.{0, 1, 1}, .{0, 1, 0}, .{1, 1, 0}, .{1, 1, 1}]},
    .{.{0, 0, -1}, .[.{1, 0, 0}, .{1, 1, 0}, .{0, 1, 0}, .{0, 0, 0}]},
    .{.{0, 0, 1},  .[.{0, 0, 1}, .{0, 1, 1}, .{1, 1, 1}, .{1, 0, 1}]},
];

take_chunk :: (rest: *[] u8) -> name: string, content: [] u8, error: string {
    name := cast(string) array_view(rest.*, 0, 4);
    size, size_of_children := number_at(rest.*, 4), number_at(rest.*, 8);
    after_header := array_view(rest.*, CHUNK_HEADER_BYTES);
    if size + size_of_children > after_header.count {
        return name, .[], tprint("Its part \"%\" promises % bytes, but only % are left.", name, size + size_of_children, after_header.count);
    }
    rest.* = array_view(after_header, size);
    return name, array_view(after_header, 0, size), "";
}

read_size :: (content: [] u8) -> [3] s64, error: string {
    size: [3] s64;
    if content.count < 3 * size_of(u32) return size, "The size of its model is cut off.";
    for * size it.* = number_at(content, it_index * size_of(u32));
    for size if it < 1 || it > MOST_VOXELS_IN_A_ROW {
        return size, tprint("Its model has % by % by % voxels. Each side can have 1 to %.", size[0], size[1], size[2], MOST_VOXELS_IN_A_ROW);
    }
    return size, "";
}

read_colors :: (content: [] u8, colors: *[256] Color) -> error: string {
    STORED :: 255;
    if content.count < STORED * size_of(Color) return "Its colors are cut off.";
    memcpy(*(colors.*)[1], content.data, STORED * size_of(Color));
    return "";
}

usual_colors :: () -> [256] Color {
    LEVELS :: u8.[255, 204, 153, 102, 51, 0];
    SHADES :: u8.[238, 221, 187, 170, 136, 119, 85, 68, 34, 17];
    colors: [256] Color;
    for red, r: LEVELS for green, g: LEVELS for blue, b: LEVELS colors[1 + 36 * r + 6 * g + b] = .{red, green, blue, 255};
    for SHADES {
        colors[216 + it_index] = .{it, 0, 0, 255};
        colors[226 + it_index] = .{0, it, 0, 255};
        colors[236 + it_index] = .{0, 0, it, 255};
        colors[246 + it_index] = .{it, it, it, 255};
    }
    return colors;
}

fill_grid :: (file: *Vox_File) -> Grid, error: string {
    whole_blocks :: (voxels: s64) -> s64 { return (voxels + 15) / 16 * 16; }
    grid := Grid.{width = whole_blocks(file.size[0]), height = whole_blocks(file.size[2]), depth = whole_blocks(file.size[1])};
    row := grid.height + 2;
    layer := row * (grid.depth + 2);
    grid.neighbors = .[-layer, layer, -1, 1, -row, row];
    error: string;
    grid.cells, error = allocate_values(*file.allowance, layer * (grid.width + 2), u8);
    if error return grid, error;
    memset(grid.cells.data, 0, grid.cells.count);

    outside := 0;
    rest := file.after_size;
    while rest.count >= CHUNK_HEADER_BYTES {
        name, content := take_chunk(*rest);
        if name != "XYZI" continue;
        voxels:, error = read_voxels(content);
        if error return grid, error;
        for voxels {
            x, y, z := cast(s64) it.x, cast(s64) it.z, grid.depth - 1 - it.y;
            if x >= grid.width || y >= grid.height || z < 0 outside += 1;
            else grid.cells[(x + 1) * layer + (z + 1) * row + y + 1] = it.color;
        }
    }
    if outside logging.warn("%: % voxels outside the size of the model are left out.", file.name, outside);
    return grid, "";
}

read_voxels :: (content: [] u8) -> [] Voxel, error: string {
    if content.count < size_of(u32) return .[], "Its voxels are cut off.";
    count, room := number_at(content, 0), (content.count - size_of(u32)) / size_of(Voxel);
    if count > room return .[], tprint("Its model promises % voxels, but has only %.", count, room);
    return .{count, xx (content.data + size_of(u32))}, "";
}

place_of :: (grid: Grid, cell: s64) -> Vector3 {
    row := grid.height + 2;
    layer := row * (grid.depth + 2);
    return .{xx (cell / layer - 1), xx (cell % row - 1), xx ((cell % layer) / row - 1)};
}

allocate_meshes :: (file: *Vox_File, sides: s64, model: *Model) -> error: string {
    count := (sides + SIDES_PER_MESH - 1) / SIDES_PER_MESH;
    error: string;
    model.meshes, error = allocate_values(*file.allowance, count, Mesh);
    for * model.meshes it.* = .{};
    if !error model.mesh_material, error = allocate_values(*file.allowance, count, s64);
    if !error error = spend(*file.allowance, MATERIAL_BYTES);
    for * model.mesh_material it.* = 0;
    for * mesh, i: model.meshes {
        sides_of_mesh := min(sides - i * SIDES_PER_MESH, SIDES_PER_MESH);
        mesh.vertex_count, mesh.triangle_count = 4 * sides_of_mesh, 2 * sides_of_mesh;
        if !error mesh.vertices, error = allocate_values(*file.allowance, 3 * mesh.vertex_count, float32);
        if !error mesh.normals, error = allocate_values(*file.allowance, 3 * mesh.vertex_count, float32);
        if !error mesh.colors, error = allocate_values(*file.allowance, 4 * mesh.vertex_count, u8);
        if !error mesh.indices, error = allocate_values(*file.allowance, 3 * mesh.triangle_count, u32);
    }
    return error;
}

put_side :: (mesh: *Mesh, number: s64, side: Side, place: Vector3, color: Color) {
    first := 4 * number;
    for corner, i: side.corners {
        (cast(*Vector3) *mesh.vertices[3 * (first + i)]).* = (place + corner) * VOXEL_SIZE;
        (cast(*Vector3) *mesh.normals[3 * (first + i)]).* = side.normal;
        (cast(*Color) *mesh.colors[4 * (first + i)]).* = color;
    }
    for corner: u32.[0, 2, 1, 0, 3, 2] mesh.indices[6 * number + it_index] = xx (first + corner);
}
