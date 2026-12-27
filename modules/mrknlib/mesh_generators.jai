gen_mesh_poly :: (sides: int, radius: float32) -> Mesh, string {
    if sides < 3 return .{}, "gen_mesh_poly() needs at least 3 sides.";
    mesh, error := new_mesh(sides, 3, .{radius, radius, radius}, "gen_mesh_poly");
    if error return mesh, error;
    rim :: (side: int) -> Vector3 #expand {
        angle := TAU * (side % sides) / cast(float32) sides;
        return .{Math.sin(angle), 0, Math.cos(angle)};
    }
    for 0..sides - 1 {
        for corner: Vector3.[.{0, 0, 0}, rim(it), rim(it + 1)] put(*mesh, 3 * it + it_index, corner, UP);
    }
    return finished(mesh, .{radius, radius, radius});
}

gen_mesh_plane :: (width: float32, length: float32, res_x: int, res_z: int) -> Mesh, string {
    if res_x < 1 || res_z < 1 return .{}, "gen_mesh_plane() needs at least 1 part along each side.";
    size := Vector3.{width, 1, length};
    if is_too_fine(res_x, res_z) return .{}, TOO_MANY_CORNERS;
    corners_in_a_row := res_x + 1;
    mesh, error := new_mesh(corners_in_a_row, res_z + 1, size, "gen_mesh_plane");
    if error return mesh, error;
    for z: 0..res_z for x: 0..res_x {
        texcoord := Vector2.{cast(float32) x / res_x, cast(float32) z / res_z};
        put(*mesh, z * corners_in_a_row + x, .{texcoord.x - 0.5, 0, texcoord.y - 0.5}, UP, texcoord);
    }
    mesh.triangle_count = 2 * res_x * res_z;
    mesh.indices = new_array(3 * mesh.triangle_count, u32);
    for z: 0..res_z - 1 for x: 0..res_x - 1 {
        for CELL mesh.indices[6 * (z * res_x + x) + it_index] = xx ((z + it.row) * corners_in_a_row + x + it.column);
    }
    return finished(mesh, size);
}

gen_mesh_cube :: (width: float32, height: float32, length: float32) -> Mesh, string {
    size := Vector3.{width, height, length};
    mesh, error := new_mesh(CUBE_SIDES.count, 4, size, "gen_mesh_cube");
    if error return mesh, error;
    mesh.triangle_count = 2 * CUBE_SIDES.count;
    mesh.indices = new_array(3 * mesh.triangle_count, u32);
    for side, index: CUBE_SIDES {
        for side.corners put(*mesh, 4 * index + it_index, it - 0.5, side.normal, texcoord_of(side.picture, it));
        for u32.[0, 1, 2, 0, 2, 3] mesh.indices[6 * index + it_index] = xx (4 * index + it);
    }
    return finished(mesh, size);
}

gen_mesh_sphere :: (radius: float32, rings: int, slices: int) -> Mesh, string {
    if rings < 3 || slices < 3 return .{}, "gen_mesh_sphere() needs at least 3 rings and 3 slices.";
    grid := Grid.{rows = rings, columns = slices, starts_in_a_point = true, ends_in_a_point = true, columns_close = true, place = on_a_sphere};
    mesh, error := mesh_of(grid, .{radius, radius, radius}, "gen_mesh_sphere");
    return mesh, error;
}

gen_mesh_hemi_sphere :: (radius: float32, rings: int, slices: int) -> Mesh, string {
    if rings < 3 || slices < 3 return .{}, "gen_mesh_hemi_sphere() needs at least 3 rings and 3 slices.";
    if !Math.is_finite(radius) return .{}, "The sizes for gen_mesh_hemi_sphere() must be finite.";
    grid := Grid.{rows = rings, columns = slices, starts_in_a_point = true, ends_in_a_point = true, place = on_a_hemisphere};
    size := ifx radius < 0 then 0.0 else radius;
    mesh, error := mesh_of(grid, .{size, size, size}, "gen_mesh_hemi_sphere");
    return mesh, error;
}

gen_mesh_cylinder :: (radius: float32, height: float32, slices: int) -> Mesh, string {
    if slices < 3 return .{}, "gen_mesh_cylinder() needs at least 3 slices.";
    grid := Grid.{rows = STACKS, columns = slices, columns_close = true, place = on_a_cylinder};
    mesh, error := mesh_of(grid, .{radius, height, radius}, "gen_mesh_cylinder", caps = 2);
    return mesh, error;
}

gen_mesh_cone :: (radius: float32, height: float32, slices: int) -> Mesh, string {
    if slices < 3 return .{}, "gen_mesh_cone() needs at least 3 slices.";
    grid := Grid.{rows = STACKS, columns = slices, ends_in_a_point = true, columns_close = true, place = on_a_cone};
    mesh, error := mesh_of(grid, .{radius, height, radius}, "gen_mesh_cone", caps = 1);
    return mesh, error;
}

gen_mesh_torus :: (radius: float32, size: float32, rad_seg: int, sides: int) -> Mesh, string {
    if rad_seg < 3 || sides < 3 return .{}, "gen_mesh_torus() needs at least 3 segments and 3 sides.";
    if !Math.is_finite(radius) return .{}, "The sizes for gen_mesh_torus() must be finite.";
    grid := Grid.{rows = sides, columns = rad_seg, rows_close = true, columns_close = true, thickness = clamp(radius, 0.1, 1.0), place = on_a_torus};
    mesh, error := mesh_of(grid, .{size / 2, size / 2, size / 2}, "gen_mesh_torus");
    return mesh, error;
}

gen_mesh_knot :: (radius: float32, size: float32, rad_seg: int, sides: int) -> Mesh, string {
    if rad_seg < 3 || sides < 3 return .{}, "gen_mesh_knot() needs at least 3 segments and 3 sides.";
    if !Math.is_finite(radius) return .{}, "The sizes for gen_mesh_knot() must be finite.";
    grid := Grid.{rows = sides, columns = rad_seg, rows_close = true, columns_close = true, thickness = clamp(radius, 0.5, 3.0), place = on_a_knot};
    mesh, error := mesh_of(grid, .{size, size, size}, "gen_mesh_knot");
    return mesh, error;
}

gen_mesh_heightmap :: (heightmap: Image, size: Vector3) -> Mesh, string {
    colors, unreadable := load_image_colors(heightmap);
    if unreadable return .{}, unreadable;
    defer array_free(colors);
    columns, rows := cast(s64) heightmap.width - 1, cast(s64) heightmap.height - 1;
    if columns < 1 || rows < 1 return .{}, "gen_mesh_heightmap() needs an image of at least 2 by 2 pixels.";
    step := Vector3.{size.x / columns, size.y / 255, size.z / rows};
    mesh, error := new_mesh(columns * rows, CELL.count, step, "gen_mesh_heightmap");
    if error return mesh, error;
    for row: 0..rows - 1 for column: 0..columns - 1 {
        corners: [6] Vector3;
        for PIXELS_OF_A_CELL {
            x, z := column + it.column, row + it.row;
            color := colors[z * heightmap.width + x];
            corners[it_index] = .{xx x, (cast(float32) color.r + color.g + color.b) / 3, xx z};
        }
        for corners {
            triangle := it_index / 3 * 3;
            normal := normalize(cross(corners[triangle + 1] - corners[triangle], corners[triangle + 2] - corners[triangle]));
            put(*mesh, 6 * (row * columns + column) + it_index, it, normal, .{it.x / columns, it.z / rows});
        }
    }
    return finished(mesh, step);
}

gen_mesh_cubicmap :: (cubicmap: Image, cube_size: Vector3) -> Mesh, string {
    cells, unreadable := load_image_colors(cubicmap);
    if unreadable return .{}, unreadable;
    defer array_free(cells);
    is_open :: (x: int, z: int) -> bool #expand {
        if x < 0 || z < 0 || x >= cubicmap.width || z >= cubicmap.height return true;
        return cells[z * cubicmap.width + x] == BLACK;
    }
    walls: [..] Wall;
    walls.allocator = context.default_allocator;
    defer array_free(walls);
    for z: 0..cubicmap.height - 1 for x: 0..cubicmap.width - 1 {
        cell := cells[z * cubicmap.width + x];
        if cell == WHITE {
            for BLOCK_SIDES if it.normal.y || is_open(x + cast(int) it.normal.x, z + cast(int) it.normal.z) array_add(*walls, .{x, z, it_index});
        } else if cell == BLACK {
            for BLOCK_SIDES.count..BLOCK_SIDES.count + ROOM_SIDES.count - 1 array_add(*walls, .{x, z, it});
        }
    }
    if !walls.count return .{}, "gen_mesh_cubicmap() needs an image with at least one white or black pixel.";
    mesh, error := new_mesh(walls.count, 6, cube_size, "gen_mesh_cubicmap");
    if error return mesh, error;
    for wall, index: walls {
        side := ifx wall.side < BLOCK_SIDES.count then BLOCK_SIDES[wall.side] else ROOM_SIDES[wall.side - BLOCK_SIDES.count];
        for side.corners {
            place := Vector3.{wall.x + it.x - 0.5, it.y, wall.z + it.z - 0.5};
            put(*mesh, 6 * index + it_index, place, side.normal, texcoord_of(side.picture, it));
        }
    }
    return finished(mesh, cube_size);
}

gen_mesh_tangents :: (mesh: *Mesh) -> bool, string {
    vertex_count := mesh.vertex_count;
    if is_unloaded(mesh.*) return false, MESH_UNLOADED;
    if vertex_count < 1 || mesh.vertices.count != 3 * vertex_count || mesh.normals.count != 3 * vertex_count || mesh.texcoords.count != 2 * vertex_count {
        return false, "gen_mesh_tangents() needs vertices, texture coordinates and normals for each vertex of Mesh.vertex_count.";
    }
    if mesh.tangents.count && mesh.tangents.count != 4 * vertex_count return false, "Mesh.tangents needs 4 numbers for each vertex of Mesh.vertex_count.";
    if !mesh.id && !mesh.tangents.count {
        return false, "Before upload_mesh(), put an array with 4 numbers for each vertex into Mesh.tangents. gen_mesh_tangents() fills it.";
    }
    if mesh.triangle_count < 0 || mesh.triangle_count > (ifx mesh.indices.count then mesh.indices.count else vertex_count) / 3 {
        return false, "Mesh.triangle_count is larger than the arrays of the mesh.";
    }
    for mesh.indices if it >= vertex_count return false, "A mesh index points past the last vertex.";
    #if D3D12 if mesh.id && backend.mesh_facts(mesh.id).array_bytes[MeshBuffer.TANGENT] return false, refused_without_vulkan("gen_mesh_tangents", " on a mesh that was uploaded with tangents");

    along_u := new_array(vertex_count, Vector3);
    along_v := new_array(vertex_count, Vector3);
    tangents := cast([] Vector4) new_array(vertex_count, Vector4);
    defer {
        free(along_u.data, context.default_allocator);
        free(along_v.data, context.default_allocator);
        free(tangents.data, context.default_allocator);
    }
    for * along_u it.* = .{};
    for * along_v it.* = .{};
    points, texcoords, normals := cast(*Vector3) mesh.vertices.data, cast(*Vector2) mesh.texcoords.data, cast(*Vector3) mesh.normals.data;
    for triangle: 0..mesh.triangle_count - 1 {
        corners: [3] s64;
        for * corners it.* = ifx mesh.indices.count then cast(s64) mesh.indices[3 * triangle + it_index] else 3 * triangle + it_index;
        side1, side2 := points[corners[1]] - points[corners[0]], points[corners[2]] - points[corners[0]];
        across1, across2 := texcoords[corners[1]] - texcoords[corners[0]], texcoords[corners[2]] - texcoords[corners[0]];
        area := cross(across1, across2);
        if area == 0 continue;
        for corners {
            along_u[it] += (side1 * across2.y - side2 * across1.y) / area;
            along_v[it] += (side2 * across1.x - side1 * across2.x) / area;
        }
    }
    for * tangents {
        normal := normals[it_index];
        tangent := direction_in_the_surface(along_u[it_index], normal);
        it.* = .{tangent.x, tangent.y, tangent.z, ifx dot(cross(normal, tangent), along_v[it_index]) < 0 then -1.0 else 1.0};
    }
    values := ([] float32).{4 * vertex_count, xx tangents.data};
    #if !D3D12 if mesh.id {
        error := send_tangents(mesh.id, values);
        if error return false, error;
    }
    if !mesh.tangents.count {
        mesh.tangents = new_array(values.count, float32);
        ownership.keep(mesh.id, mesh.tangents.data);
    }
    memcpy(mesh.tangents.data, values.data, values.count * size_of(float32));
    return true, "";
}

#scope_file

#if !D3D12 {
    send_tangents :: (mesh_id: u64, values: [] float32) -> error: string {
        bytes := ([] u8).{values.count * size_of(float32), xx values.data};
        facts := backend.mesh_facts(mesh_id).*;
        if facts.vertex_count * size_of(Vector4) != bytes.count return "Mesh.vertex_count has changed since the upload.";
        if facts.array_bytes[MeshBuffer.TANGENT] return backend.update_mesh(mesh_id, .TANGENT, 0, bytes, facts);
        return backend.add_mesh_array(mesh_id, .TANGENT, bytes);
    }
}

UP :: Vector3.{0, 1, 0};
STACKS :: 8;
MOST_CORNERS :: 0x1000000;
TOO_MANY_CORNERS :: "A generated mesh can have at most 16,777,216 corners. Ask for fewer parts.";
TAU :: Math.TAU;
PI :: Math.PI;

Cell_Corner :: struct {
    row, column: s64;
}

CELL :: Cell_Corner.[.{1, 0}, .{0, 1}, .{0, 0}, .{1, 0}, .{1, 1}, .{0, 1}];
PIXELS_OF_A_CELL :: Cell_Corner.[.{0, 0}, .{1, 0}, .{0, 1}, .{0, 1}, .{1, 0}, .{1, 1}];

Grid :: struct {
    rows, columns: s64;
    rows_close, columns_close: bool;
    starts_in_a_point, ends_in_a_point: bool;
    thickness: float32;
    place: (row: float32, column: float32, thickness: float32) -> Vector3;
}

on_a_sphere :: (row: float32, column: float32, thickness: float32) -> Vector3 {
    return .{Math.cos(TAU * column) * Math.sin(PI * row), Math.sin(TAU * column) * Math.sin(PI * row), Math.cos(PI * row)};
}

on_a_hemisphere :: (row: float32, column: float32, thickness: float32) -> Vector3 {
    return on_a_sphere(row, column / 2, thickness);
}

on_a_cylinder :: (row: float32, column: float32, thickness: float32) -> Vector3 {
    return .{Math.sin(TAU * column), row, -Math.cos(TAU * column)};
}

on_a_cone :: (row: float32, column: float32, thickness: float32) -> Vector3 {
    return .{(row - 1) * Math.cos(TAU * column), row, (row - 1) * Math.sin(TAU * column)};
}

on_a_torus :: (row: float32, column: float32, thickness: float32) -> Vector3 {
    from_the_center := 1 + thickness * Math.cos(TAU * column);
    return .{Math.cos(TAU * row) * from_the_center, Math.sin(TAU * row) * from_the_center, thickness * Math.sin(TAU * column)};
}

on_a_knot :: (row: float32, column: float32, thickness: float32) -> Vector3 {
    turn, wave := 2 * TAU * (1 - row), 1.5 * 2 * TAU * (1 - row);
    outward, sideways := Vector3.{Math.cos(turn), Math.sin(turn), 0}, Vector3.{-Math.sin(turn), Math.cos(turn), 0};
    from_the_center := 0.5 + 0.3 * Math.cos(wave);
    middle := outward * from_the_center + .{0, 0, 0.5 * Math.sin(wave)};
    ahead := normalize(sideways * from_the_center - outward * (0.45 * Math.sin(wave)) + .{0, 0, 0.75 * Math.cos(wave)});
    level := normalize(Vector3.{ahead.y, -ahead.x, 0});
    return middle + (level * Math.cos(TAU * column) + cross(ahead, level) * Math.sin(TAU * column)) * (thickness / 10);
}

shared_corner :: (grid: Grid, row: s64, column: s64) -> s64 {
    shared_row := ifx grid.rows_close then row % grid.rows else row;
    shared_column := ifx grid.columns_close then column % grid.columns else column;
    if row == 0 && grid.starts_in_a_point || row == grid.rows && grid.ends_in_a_point shared_column = 0;
    return shared_row * (grid.columns + 1) + shared_column;
}

is_too_fine :: (rows: s64, columns: s64) -> bool {
    return rows > MOST_CORNERS || columns > MOST_CORNERS || (rows + 1) * (columns + 1) > MOST_CORNERS;
}

mesh_of :: (grid: Grid, size: Vector3, $call: string, caps := 0) -> Mesh, error: string {
    if is_too_fine(grid.rows, grid.columns) return .{}, TOO_MANY_CORNERS;
    cells := grid.rows * grid.columns;
    mesh, error := new_mesh(2 * cells + caps * grid.columns, 3, size, call);
    if error return mesh, error;

    points := new_array((grid.rows + 1) * (grid.columns + 1), Vector3);
    normals := new_array(points.count, Vector3);
    defer {
        free(points.data, context.default_allocator);
        free(normals.data, context.default_allocator);
    }
    for * points {
        row, column := it_index / (grid.columns + 1), it_index % (grid.columns + 1);
        it.* = grid.place(cast(float32) row / grid.rows, cast(float32) column / grid.columns, grid.thickness);
        normals[it_index] = .{};
    }
    for cell: 0..cells - 1 for triangle: 0..1 {
        corners: [3] s64;
        for * corners {
            corner := CELL[3 * triangle + it_index];
            it.* = shared_corner(grid, cell / grid.columns + corner.row, cell % grid.columns + corner.column);
        }
        normal := cross(points[corners[1]] - points[corners[0]], points[corners[2]] - points[corners[0]]);
        for corners normals[it] += normal;
    }
    for cell: 0..cells - 1 for CELL {
        row, column := cell / grid.columns + it.row, cell % grid.columns + it.column;
        corner := shared_corner(grid, row, column);
        put(*mesh, 6 * cell + it_index, points[corner], normalize(normals[corner]), .{cast(float32) row / grid.rows, cast(float32) column / grid.columns});
    }
    if caps > 1 put_cap(*mesh, 6 * cells, points, grid.rows, grid.columns, .{0, 1, 0}, .{0, 0});
    if caps put_cap(*mesh, 6 * cells + 3 * (caps - 1) * grid.columns, points, 0, grid.columns, .{0, -1, 0}, .{0.95, 0.95});
    result, upload_error := finished(mesh, size);
    return result, upload_error;
}

put_cap :: (mesh: *Mesh, first: s64, points: [] Vector3, row: s64, columns: s64, normal: Vector3, texcoord: Vector2) {
    rim :: (step: s64) -> Vector3 #expand {
        column := ifx normal.y > 0 then columns - step else step;
        return points[row * (columns + 1) + column % columns];
    }
    for 0..columns - 1 {
        for corner: Vector3.[.{0, max(normal.y, 0), 0}, rim(it), rim(it + 1)] put(mesh, first + 3 * it + it_index, corner, normal, texcoord);
    }
}

Picture_Place :: struct {
    start: Vector2;
    across, down: Vector3;
}

texcoord_of :: (picture: Picture_Place, corner: Vector3) -> Vector2 {
    return picture.start + .{dot(picture.across, corner), dot(picture.down, corner)};
}

Side :: struct (CORNERS: s64) {
    normal: Vector3;
    picture: Picture_Place;
    corners: [CORNERS] Vector3;
}

CUBE_SIDES :: Side(4).[
    .{.{0, 0, 1},  .{.{0, 0}, .{1, 0, 0}, .{0, 1, 0}},   .[.{0, 0, 1}, .{1, 0, 1}, .{1, 1, 1}, .{0, 1, 1}]},
    .{.{0, 0, -1}, .{.{1, 0}, .{-1, 0, 0}, .{0, 1, 0}},  .[.{0, 0, 0}, .{0, 1, 0}, .{1, 1, 0}, .{1, 0, 0}]},
    .{.{0, 1, 0},  .{.{0, 1}, .{1, 0, 0}, .{0, 0, -1}},  .[.{0, 1, 0}, .{0, 1, 1}, .{1, 1, 1}, .{1, 1, 0}]},
    .{.{0, -1, 0}, .{.{1, 1}, .{-1, 0, 0}, .{0, 0, -1}}, .[.{0, 0, 0}, .{1, 0, 0}, .{1, 0, 1}, .{0, 0, 1}]},
    .{.{1, 0, 0},  .{.{1, 0}, .{0, 0, -1}, .{0, 1, 0}},  .[.{1, 0, 0}, .{1, 1, 0}, .{1, 1, 1}, .{1, 0, 1}]},
    .{.{-1, 0, 0}, .{.{0, 0}, .{0, 0, 1}, .{0, 1, 0}},   .[.{0, 0, 0}, .{0, 0, 1}, .{0, 1, 1}, .{0, 1, 0}]},
];

TOP_PICTURE    :: Picture_Place.{.{0, 0.5}, .{0.5, 0, 0}, .{0, 0, 0.5}};
BOTTOM_PICTURE :: Picture_Place.{.{1, 0.5}, .{-0.5, 0, 0}, .{0, 0, 0.5}};

BLOCK_SIDES :: Side(6).[
    .{.{0, 1, 0},  TOP_PICTURE,    .[.{0, 1, 0}, .{0, 1, 1}, .{1, 1, 1}, .{0, 1, 0}, .{1, 1, 1}, .{1, 1, 0}]},
    .{.{0, -1, 0}, BOTTOM_PICTURE, .[.{0, 0, 0}, .{1, 0, 1}, .{0, 0, 1}, .{0, 0, 0}, .{1, 0, 0}, .{1, 0, 1}]},
    .{.{0, 0, 1},  .{.{0, 0.5}, .{0.5, 0, 0}, .{0, -0.5, 0}},   .[.{0, 1, 1}, .{0, 0, 1}, .{1, 1, 1}, .{1, 1, 1}, .{0, 0, 1}, .{1, 0, 1}]},
    .{.{0, 0, -1}, .{.{1, 0.5}, .{-0.5, 0, 0}, .{0, -0.5, 0}},  .[.{0, 1, 0}, .{1, 0, 0}, .{0, 0, 0}, .{0, 1, 0}, .{1, 1, 0}, .{1, 0, 0}]},
    .{.{1, 0, 0},  .{.{0.5, 0.5}, .{0, 0, -0.5}, .{0, -0.5, 0}}, .[.{1, 1, 1}, .{1, 0, 1}, .{1, 1, 0}, .{1, 1, 0}, .{1, 0, 1}, .{1, 0, 0}]},
    .{.{-1, 0, 0}, .{.{0.5, 0.5}, .{0, 0, 0.5}, .{0, -0.5, 0}},  .[.{0, 1, 0}, .{0, 0, 1}, .{0, 1, 1}, .{0, 1, 0}, .{0, 0, 0}, .{0, 0, 1}]},
];

ROOM_SIDES :: Side(6).[
    .{.{0, -1, 0}, TOP_PICTURE,    .[.{0, 1, 0}, .{1, 1, 1}, .{0, 1, 1}, .{0, 1, 0}, .{1, 1, 0}, .{1, 1, 1}]},
    .{.{0, 1, 0},  BOTTOM_PICTURE, .[.{0, 0, 0}, .{0, 0, 1}, .{1, 0, 1}, .{0, 0, 0}, .{1, 0, 1}, .{1, 0, 0}]},
];

Wall :: struct {
    x, z: s64;
    side: s64;
}

new_array :: (count: s64, $T: Type) -> [] T {
    return NewArray(count, T, initialize = false, allocator = context.default_allocator);
}

new_mesh :: (parts: s64, corners_of_a_part: s64, size: Vector3, $call: string) -> Mesh, error: string {
    if window.handle == null return .{}, #run tprint("Call init_window() before %().", call);
    if !Math.is_finite(size.x) || !Math.is_finite(size.y) || !Math.is_finite(size.z) return .{}, #run tprint("The sizes for %() must be finite.", call);
    if parts > MOST_CORNERS / corners_of_a_part return .{}, TOO_MANY_CORNERS;
    corners := parts * corners_of_a_part;
    return .{
        vertex_count = corners, triangle_count = corners / 3, vertices = new_array(3 * corners, float32),
        texcoords = new_array(2 * corners, float32), normals = new_array(3 * corners, float32)
    }, "";
}

put :: (mesh: *Mesh, corner: s64, position: Vector3, normal: Vector3, texcoord := Vector2.{0, 0}) {
    (cast(*Vector3) mesh.vertices.data)[corner] = position;
    (cast(*Vector3) mesh.normals.data)[corner] = normal;
    (cast(*Vector2) mesh.texcoords.data)[corner] = texcoord;
}

finished :: (mesh: Mesh, size: Vector3) -> Mesh, string {
    result := mesh;
    for corner: 0..mesh.vertex_count - 1 {
        position, normal := cast(*Vector3) mesh.vertices.data + corner, cast(*Vector3) mesh.normals.data + corner;
        position.* = .{position.x * size.x, position.y * size.y, position.z * size.z};
        normal.* = normal_after(normal.*, size);
    }
    error := adopt_mesh(*result);
    return result, error;
}

normal_after :: (normal: Vector3, size: Vector3) -> Vector3 {
    x := cast(float64) normal.x * size.y * size.z;
    y := cast(float64) normal.y * size.z * size.x;
    z := cast(float64) normal.z * size.x * size.y;
    length := Math.sqrt(x * x + y * y + z * z);
    if length == 0 return normal;
    return .{xx (x / length), xx (y / length), xx (z / length)};
}

direction_in_the_surface :: (along: Vector3, normal: Vector3) -> Vector3 {
    tangent := along - normal * dot(normal, along);
    if length(tangent) > 0.0001 * length(along) return normalize(tangent);
    if Math.abs(normal.z) > 0.707 return normalize(Vector3.{1, 0, 0} - normal * normal.x);
    return normalize(Vector3.{-normal.y, normal.x, 0});
}

ownership :: #import "mrknlib/ownership";
#import "Basic";
Math :: #import "Math";
graphics :: #import "mrknlib/render_state"(Color, Texture2D, FrameStats);
using graphics;
platform :: #import "mrknlib/platform";
using platform;
