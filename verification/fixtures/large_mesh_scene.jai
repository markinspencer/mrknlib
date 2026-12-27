WIDTH :: 1280;
HEIGHT :: 720;
CAMERA :: mrknlib.Camera3D.{target = .{0, 0, -1}, fovy = 90};
CLIP_NEAR :: 1;
CLIP_FAR :: 1000;
BACKGROUND :: mrknlib.Color.{17, 24, 39, 255};
LATER_BACKGROUND :: mrknlib.Color.{39, 17, 24, 255};

Grid :: struct {
    columns, rows: s64;
}

LARGE :: Grid.{1536, 1008};
SMALL :: Grid.{192, 126};

Mesh_Source :: struct {
    vertices: [] mrknlib.Mesh_Vertex;
    indices: [] u32;
    pixels: [24] u8 = .[
        221, 65, 46, 255,   28, 175, 117, 255,   44, 105, 231, 255,
         67, 46, 98, 255,  253, 205,  54, 255,   31, 194, 205, 255
    ];
}

make_grid :: (grid: Grid) -> Mesh_Source {
    source: Mesh_Source;
    columns := grid.columns;
    rows := grid.rows;
    stride := columns + 1;
    source.vertices = NewArray(8 + stride * (rows + 1), mrknlib.Mesh_Vertex);
    source.indices = NewArray(12 + 6 * columns * rows, u32);

    for vertex, i: MARKERS source.vertices[i] = vertex;
    for index, i: MARKER_INDICES source.indices[i] = index;
    for row: 0..rows {
        v := cast(float32) row / cast(float32) rows;
        y := 315 - cast(float32) (630 * row) / cast(float32) rows;
        for column: 0..columns {
            u := cast(float32) column / cast(float32) columns;
            x := cast(float32) (1152 * column) / cast(float32) columns - 576;
            source.vertices[8 + row * stride + column] = .{.{x, y, -360}, .{u, v}};
        }
    }
    next := 12;
    for row: 0..rows-1 {
        for column: 0..columns-1 {
            top := cast(u32) (8 + row * stride + column);
            bottom := top + cast(u32) stride;
            source.indices[next + 0] = top;
            source.indices[next + 1] = bottom;
            source.indices[next + 2] = bottom + 1;
            source.indices[next + 3] = top;
            source.indices[next + 4] = bottom + 1;
            source.indices[next + 5] = top + 1;
            next += 6;
        }
    }
    return source;
}

expected_pixel :: (x: s64, y: s64) -> [3] u8 {
    if x < 64 || x >= 1216 || y < 45 || y >= 675 return .[17, 24, 39];
    if 144 <= x && x < 304 && 130 <= y && y < 290 return .[253, 205, 54];
    if y < 360 {
        if x < 448 return .[221, 65, 46];
        if x < 832 return .[28, 175, 117];
        return .[44, 105, 231];
    }
    if x < 448 return .[67, 46, 98];
    if x < 832 return .[253, 205, 54];
    return .[31, 194, 205];
}

later_pixel :: (x: s64, y: s64) -> [3] u8 {
    if x < 64 || x >= 1216 || y < 45 || y >= 675 return .[39, 17, 24];
    return expected_pixel(x, y);
}

#scope_file


MARKERS :: mrknlib.Mesh_Vertex.[
    .{.{-248, 115, -180}, .{0.5, 0.75}}, .{.{-248, 35, -180}, .{0.5, 0.75}},
    .{.{-168,  35, -180}, .{0.5, 0.75}}, .{.{-168,115, -180}, .{0.5, 0.75}},
    .{.{ 168, 115, -180}, .{0.5, 0.75}}, .{.{ 168, 35, -180}, .{0.5, 0.75}},
    .{.{ 248,  35, -180}, .{0.5, 0.75}}, .{.{ 248,115, -180}, .{0.5, 0.75}}
];
MARKER_INDICES :: u32.[0, 1, 2, 0, 2, 3, 4, 6, 5, 4, 7, 6];
