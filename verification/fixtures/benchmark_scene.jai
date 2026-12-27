WIDTH :: 800;
HEIGHT :: 600;
SEED :: 173;
BACKGROUND :: mrknlib.Color.{17, 24, 39, 255};
CLIP_NEAR :: 0.1;
CLIP_FAR :: 1000;

VERTICES :: mrknlib.Mesh_Vertex.[
    .{.{-1, -1, 0}, .{0, 1}}, .{.{ 1, -1, 0}, .{1, 1}},
    .{.{ 1,  1, 0}, .{1, 0}}, .{.{-1,  1, 0}, .{0, 0}}
];
INDICES :: u32.[0, 1, 2, 0, 2, 3];
PIXELS :: u8.[
    255, 255, 255, 255,    0, 255, 255, 255,
    255,   0, 255, 255,  255, 255,   0, 255
];

set_scene :: (objects: [] mrknlib.Mesh_Instance, sparse: bool) -> mrknlib.Camera3D, s64 {
    grid := grid_for(objects.count);
    reference_grid = grid;
    reference_sparse = sparse;
    reference_count = objects.count;

    half := cast(float32) grid.half_side;
    for *object, index: objects {
        column := index % grid.columns;
        row := index / grid.columns;
        x := (2*column + 1) * WIDTH / (2*grid.columns) - WIDTH/2;
        y := HEIGHT/2 - (2*row + 1) * HEIGHT / (2*grid.rows);
        object.transform = .{offset = .{cast(float32) x, cast(float32) y, -300}};
        if (column + row + SEED) % 2 {
            object.transform.x_axis = .{0, half, 0};
            object.transform.y_axis = .{-half, 0, 0};
        } else {
            object.transform.x_axis = .{half, 0, 0};
            object.transform.y_axis = .{0, half, 0};
        }
        object.tint = object_tint(index);
    }

    camera := mrknlib.Camera3D.{target = .{0, 0, -1}, fovy = 90};
    if sparse {
        camera.position.x = 720;
        camera.target.x = 720;
        return camera, objects.count/10;
    }
    return camera, objects.count;
}

expected_pixel :: (x: s64, y: s64) -> [3] u8 {
    grid := reference_grid;
    cell_width := WIDTH / grid.columns;
    cell_height := HEIGHT / grid.rows;
    column := x / cell_width;
    row := y / cell_height;
    if reference_sparse column += grid.columns * 9/10;

    dx := x % cell_width - cell_width/2;
    dy := y % cell_height - cell_height/2;
    half := grid.half_side;
    index := row * grid.columns + column;
    if column >= grid.columns || index >= reference_count || dx < -half || dx >= half || dy < -half || dy >= half {
        return .[17, 24, 39];
    }

    right := dx >= 0;
    bottom := dy >= 0;
    if (column + row + SEED) % 2 {
        right = dy < 0;
        bottom = dx >= 0;
    }
    tint := object_tint(index);
    if bottom && right return .[tint.r, tint.g, 0];
    if bottom return .[tint.r, 0, tint.b];
    if right return .[0, tint.g, tint.b];
    return .[tint.r, tint.g, tint.b];
}

#scope_file


Grid :: struct {
    columns, rows, half_side: s64;
}

reference_grid: Grid;
reference_sparse: bool;
reference_count: s64;

grid_for :: (count: s64) -> Grid {
    if count == 100 return .{10, 10, 20};
    if count == 1000 return .{40, 25, 6};
    check(count == 10000 || (count >= 1023 && count <= 1025), "unsupported benchmark object count");
    return .{100, 100, 2};
}

object_tint :: (index: s64) -> mrknlib.Color {
    key := SEED + index;
    return .{
        cast(u8) (96 + key * 43 % 157),
        cast(u8) (96 + key * 97 % 151),
        cast(u8) (96 + key * 71 % 149),
        255
    };
}
