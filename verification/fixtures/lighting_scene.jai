#import "Basic";
m :: #import "mrknlib";

SURFACE_COUNT :: 22;
INDICES :: u32.[
     0,  1,  2,   0,  2,  3,
     4,  5,  6,   4,  6,  7,
     8,  9, 10,   8, 10, 11,
    12, 13, 14,  12, 14, 15,
    13, 16, 17,  13, 17, 14,
    18, 20, 19,  18, 21, 20
];

V :: m.Lit_Mesh_Vertex;
FRONT :: m.Vector3.{0, 0, 1};
DARK :: m.Color.{17, 24, 39, 255};
TINT :: m.Color.{255, 170, 255, 255};
TEXEL :: u8.[200, 120, 80, 0];
OPAQUE_TEXEL :: u8.[200, 120, 80, 255];
LIGHT :: m.Directional_Light.{direction = .{0, 0, 3}, intensity = 0.75, ambient = 0.25};
BASE_POSE :: m.Transform3.{offset = .{0, 0, -4}};

surface :: () -> [SURFACE_COUNT] V {
    return V.[
        .{.{-3, -1, 0}, .{0, 1}, FRONT}, .{.{-2, -1, 0}, .{1, 1}, FRONT},
        .{.{-2,  1, 0}, .{1, 0}, FRONT}, .{.{-3,  1, 0}, .{0, 0}, FRONT},

        .{.{-1.5, -1, 0}, .{0, 1}, .{0, 0, -2}}, .{.{-0.5, -1, 0}, .{1, 1}, .{0, 0, -2}},
        .{.{-0.5,  1, 0}, .{1, 0}, .{0, 0, -2}}, .{.{-1.5,  1, 0}, .{0, 0}, .{0, 0, -2}},

        .{.{0, -1, 0}, .{0, 1}, .{3, 0, 4}}, .{.{1, -1, 0}, .{1, 1}, .{3, 0, 4}},
        .{.{1,  1, 0}, .{1, 0}, .{3, 0, 4}}, .{.{0,  1, 0}, .{0, 0}, .{3, 0, 4}},

        .{.{1.25, -1, 0}, .{0, 1}, FRONT}, .{.{2, -1, -0.125}, .{0.5, 1}, .{0.6, 0, 0.8}},
        .{.{2, 1, -0.125}, .{0.5, 0}, .{0.6, 0, 0.8}}, .{.{1.25, 1, 0}, .{0, 0}, FRONT},
        .{.{2.75, -1, -0.5}, .{1, 1}, .{0.8, 0, 0.6}}, .{.{2.75, 1, -0.5}, .{1, 0}, .{0.8, 0, 0.6}},

        .{.{-0.5, -2.5, 0}, .{0, 1}, FRONT}, .{.{0.5, -2.5, 0}, .{1, 1}, FRONT},
        .{.{ 0.5, -1.5, 0}, .{1, 0}, FRONT}, .{.{-0.5, -1.5, 0}, .{0, 0}, FRONT}
    ];
}

unlit_surface :: () -> m.Mesh, string {
    provided := surface();
    vertices: [SURFACE_COUNT] Mesh_Vertex;
    for *vertex, i: provided vertices[i] = .{vertex.position, vertex.uv};
    mesh, error := mesh_from(vertices, INDICES);
    return mesh, error;
}

lit_surface :: () -> m.Lit_Mesh, string {
    vertices := surface();
    return m.create_lit_mesh(vertices, INDICES);
}
