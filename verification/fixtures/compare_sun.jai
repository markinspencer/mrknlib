#load "sunlight.jai";

SUN_CAMERA :: mrknlib.Camera3D.{target = .{0, 0, -1}, fovy = 90};
SUN_LIGHT :: Sunlight.{intensity = 0.6, ambient = 0.2};

Sun_Scene :: struct {
    mesh: mrknlib.Mesh;
    shader: mrknlib.Shader;
    objects: Copies;
}

sun: Sun_Scene;

prepare_sun :: (cases: *[..] Queue_Case, pixels: [] u8) {
    vertices: [4] Lit_Vertex;
    for VERTICES vertices[it_index] = .{it.position, it.uv, .{0, 0, 1}};
    error: string;
    sun.mesh, error = lit_mesh_from(vertices, INDICES);
    check(sun.mesh.id && !error, error);
    sun.shader, error = load_sunlight();
    check(sun.shader.id && !error, error);
    accept(#code set_sunlight(sun.shader, SUN_LIGHT));

    sun.objects = .{NewArray(10000, mrknlib.Matrix), NewArray(10000, mrknlib.Color)};
    for *matrix, i: sun.objects.transforms {
        matrix._11, matrix._22, matrix._33, matrix._44 = 2, 2, 1, 1;
        matrix._14, matrix._24, matrix._34 = xx (8 * (i % 100) - 397), xx (297 - 6 * (i / 100)), -300;
        sun.objects.tints[i] = .{xx (255 * (i % 2)), xx (255 * ((i / 2) % 2)), 255, 255};
    }
    numbers := camera_numbers(SUN_CAMERA, CLIP_NEAR, CLIP_FAR);
    camera := Benchmark_Hash.fnv1a_hash(numbers.data, size_of(type_of(numbers)));
    mesh := Benchmark_Hash.fnv1a_hash(vertices.data, size_of(type_of(vertices)));
    indices := Benchmark_Hash.fnv1a_hash(INDICES.data, size_of(type_of(INDICES)));
    texture := Benchmark_Hash.fnv1a_hash(pixels.data, pixels.count);
    for count: s64.[1000, 10000] {
        matrices := Benchmark_Hash.fnv1a_hash(sun.objects.transforms.data, count * size_of(mrknlib.Matrix));
        colors := Benchmark_Hash.fnv1a_hash(sun.objects.tints.data, count * size_of(mrknlib.Color));
        fingerprint := sprint("%:%:%:%:%:%", mesh, indices, texture, camera, matrices, colors);
        if count == 1000 {
            array_add(cases, .{"sun-1000", 20, fingerprint, sun_1000});
        } else {
            array_add(cases, .{"sun-10000", 21, fingerprint, sun_10000});
            array_add(cases, .{"sun-copies-10000", 22, copy_string(fingerprint), sun_copies});
        }
    }
}

release_sun :: () {
    free_copies(sun.objects);
    check(mrknlib.unload_mesh(sun.mesh), "release shaded mesh");
    accept(#code mrknlib.unload_shader(sun.shader));
}

prime_sun :: (texture: mrknlib.Texture2D) { draw_sun(texture, 1, false); }
sun_1000 :: (texture: mrknlib.Texture2D) { draw_sun(texture, 1000, false); }
sun_10000 :: (texture: mrknlib.Texture2D) { draw_sun(texture, 10000, false); }
sun_copies :: (texture: mrknlib.Texture2D) { draw_sun(texture, 10000, true); }

draw_sun :: (texture: mrknlib.Texture2D, count: s64, instanced: bool) {
    material := showing(texture);
    material.shader = sun.shader;
    accept(#code mrknlib.begin_mode_3d(SUN_CAMERA));
    if instanced {
        accept(#code mrknlib.draw_mesh_instanced(sun.mesh, material, sun.objects.transforms, sun.objects.tints));
    } else {
        for i: 0..count - 1 {
            material.maps[0].color = sun.objects.tints[i];
            accept(#code mrknlib.draw_mesh(sun.mesh, material, sun.objects.transforms[i]));
        }
    }
    accept(#code mrknlib.end_mode_3d());
}
