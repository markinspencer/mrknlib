VERTICES :: float32.[
    -1, -1,  1,   1, -1,  1,   1,  1,  1,  -1,  1,  1,
     1, -1, -1,  -1, -1, -1,  -1,  1, -1,   1,  1, -1,
     1, -1,  1,   1, -1, -1,   1,  1, -1,   1,  1,  1,
    -1, -1, -1,  -1, -1,  1,  -1,  1,  1,  -1,  1, -1,
    -1,  1,  1,   1,  1,  1,   1,  1, -1,  -1,  1, -1,
    -1, -1, -1,   1, -1, -1,   1, -1,  1,  -1, -1,  1
];
TEXCOORDS :: float32.[
    0, 1,  1, 1,  1, 0,  0, 0,
    0, 1,  1, 1,  1, 0,  0, 0,
    0, 1,  1, 1,  1, 0,  0, 0,
    0, 1,  1, 1,  1, 0,  0, 0,
    0, 1,  1, 1,  1, 0,  0, 0,
    0, 1,  1, 1,  1, 0,  0, 0
];
INDICES :: u32.[
     0,  1,  2,  0,  2,  3,
     4,  5,  6,  4,  6,  7,
     8,  9, 10,  8, 10, 11,
    12, 13, 14, 12, 14, 15,
    16, 17, 18, 16, 18, 19,
    20, 21, 22, 20, 22, 23
];

create_cube :: () -> Mesh, string {
    cube := Mesh.{vertex_count = 24, triangle_count = 12, vertices = VERTICES, texcoords = TEXCOORDS, indices = INDICES};
    _, error := upload_mesh(*cube, dynamic = false);
    return cube, error;
}

#scope_file

#import "mrknlib";
