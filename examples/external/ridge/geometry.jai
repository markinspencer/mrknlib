V :: m.Lit_Mesh_Vertex;
LEFT_NORMAL :: m.Vector3.{-0.9, 0, 1};
FRONT_NORMAL :: m.Vector3.{0, 0, 1};
RIGHT_NORMAL :: m.Vector3.{0.9, 0, 1};

RIDGE :: V.[
    .{.{-1.2, -1.5, 0}, .{0, 1}, LEFT_NORMAL},
    .{.{-0.4, -1.5, 0.72}, .{1.0 / 3, 1}, LEFT_NORMAL},
    .{.{-0.4, 1.5, 0.72}, .{1.0 / 3, 0}, LEFT_NORMAL},
    .{.{-1.2, 1.5, 0}, .{0, 0}, LEFT_NORMAL},
    .{.{-0.4, -1.5, 0.72}, .{1.0 / 3, 1}, FRONT_NORMAL},
    .{.{ 0.4, -1.5, 0.72}, .{2.0 / 3, 1}, FRONT_NORMAL},
    .{.{ 0.4, 1.5, 0.72}, .{2.0 / 3, 0}, FRONT_NORMAL},
    .{.{-0.4, 1.5, 0.72}, .{1.0 / 3, 0}, FRONT_NORMAL},
    .{.{0.4, -1.5, 0.72}, .{2.0 / 3, 1}, RIGHT_NORMAL},
    .{.{1.2, -1.5, 0}, .{1, 1}, RIGHT_NORMAL},
    .{.{1.2, 1.5, 0}, .{1, 0}, RIGHT_NORMAL},
    .{.{0.4, 1.5, 0.72}, .{2.0 / 3, 0}, RIGHT_NORMAL}
];
RIDGE_INDICES :: u32.[0, 1, 2, 0, 2, 3, 4, 5, 6, 4, 6, 7, 8, 9, 10, 8, 10, 11];

QUAD :: m.Mesh.{
    vertex_count = 4, triangle_count = 2, indices = u32.[0, 1, 2, 0, 2, 3],
    vertices = float32.[-1, -1, 0, 1, -1, 0, 1, 1, 0, -1, 1, 0],
    texcoords = float32.[0, 1, 1, 1, 1, 0, 0, 0]
};

panel_at :: (x: float32, y: float32, z: float32, half_width: float32,
             half_height: float32) -> m.Matrix {
    return m.matrix_multiply(m.matrix_scale(half_width, half_height, 1), m.matrix_translate(x, y, z));
}

create_checker :: () -> m.Texture2D, string {
    edge :: 128;
    light := u8.[103, 227, 216, 255];
    dark := u8.[23, 61, 82, 255];
    pixels: [edge * edge * 4] u8;
    for y: 0..edge - 1 {
        for x: 0..edge - 1 {
            color := ifx (x + y) % 2 == 0 then light else dark;
            for channel, i: color pixels[(y * edge + x) * 4 + i] = channel;
        }
    }
    image, error := m.image_copy(.{data = pixels, width = edge, height = edge});
    if error return .{}, error;
    defer m.unload_image(image);
    built:, error = m.image_mipmaps(*image);
    if !built return .{}, error;
    return m.load_texture_from_image(image);
}
