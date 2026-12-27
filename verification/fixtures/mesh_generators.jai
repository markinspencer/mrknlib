#import "Basic"()(MEMORY_DEBUGGER = true);
#import "Hash";
#import "Hash_Table";
#import "Math";
#import "Random";
#import "mrknlib";
Win :: #import "Windows";
Raylib :: #import "Extensions/Raylib";

TITLE :: "mrknlib generated meshes";
CELL :: 120;
COLUMNS :: 6;
WIDTH :: COLUMNS * CELL;
HEIGHT :: 2 * CELL;
BACKGROUND :: Color.{17, 24, 39, 255};

check :: (ok: bool, reason: string) {
    if ok return;
    print("FAIL %\n", reason);
    close_window();
    exit(1);
}

accept :: (action: Code) #expand {
    ok, error := #insert action;
    check(ok && !error, error);
}

made :: (generator: Code) -> Mesh #expand {
    mesh, error := #insert generator;
    check(!error && is_uploaded(mesh), tprint("% gives the error '%'", #run code_to_string(generator), error));
    return mesh;
}

code_to_string :: (code: Code) -> string {
    Compiler :: #import "Compiler";
    Printer :: #import "Program_Print";
    builder: String_Builder;
    Printer.print_expression(*builder, Compiler.compiler_get_nodes(code));
    return builder_to_string(*builder);
}

is_uploaded :: (mesh: Mesh) -> bool {
    return mesh.id != 0;
}

refuse :: (reason: string, generator: Code) #expand {
    mesh, error := #insert generator;
    check(error == reason, tprint("expected the error '%', got '%'", reason, error));
    check(!mesh.id && !mesh.vertices.count && !mesh.vertex_count, "a refused mesh is empty");
}

points_of :: (mesh: Mesh) -> [] Vector3 { return .{mesh.vertex_count, xx mesh.vertices.data}; }
normals_of :: (mesh: Mesh) -> [] Vector3 { return .{mesh.vertex_count, xx mesh.normals.data}; }
texcoords_of :: (mesh: Mesh) -> [] Vector2 { return .{mesh.vertex_count, xx mesh.texcoords.data}; }

corner_of :: (mesh: Mesh, number: s64) -> s64 {
    return ifx mesh.indices.count then cast(s64) mesh.indices[number] else number;
}

gray_image :: (width: s32, height: s32, values: [] u8) -> Image {
    return .{data = values, width = width, height = height, format = .UNCOMPRESSED_GRAYSCALE};
}

color_image :: (width: s32, height: s32, values: [] Color) -> Image {
    return .{data = .{values.count * size_of(Color), xx values.data}, width = width, height = height};
}

to_raylib :: (image: Image) -> Raylib.Image {
    return .{data = image.data.data, width = image.width, height = image.height, mipmaps = 1, format = xx image.format};
}

to_raylib :: (v: Vector3) -> Raylib.Vector3 { return .{v.x, v.y, v.z}; }
from_raylib :: (v: Raylib.Vector3) -> Vector3 { return .{v.x, v.y, v.z}; }

SLOPE :: u8.[0, 51, 102, 153, 204, 255];
CELLS :: Color.[WHITE, WHITE, BLACK, BLACK, GRAY, WHITE];

compare :: (ours: Code, theirs: Code, size: float32, $mirrored := false) #expand {
    name :: #run code_to_string(ours);
    mesh := made(ours);
    reference := #insert theirs;
    check_like_raylib(name, mesh, reference, size, mirrored);
    accept(#code unload_mesh(mesh));
}

check_like_raylib :: (name: string, ours: Mesh, theirs: Raylib.Mesh, size: float32, mirrored: bool) {
    check(ours.vertex_count == theirs.vertexCount && ours.triangle_count == theirs.triangleCount,
          tprint("% has % corners and % triangles, raylib % and %", name, ours.vertex_count, ours.triangle_count, theirs.vertexCount, theirs.triangleCount));
    points, normals, texcoords := cast(*Vector3) theirs.vertices, cast(*Vector3) theirs.normals, cast(*Vector2) theirs.texcoords;
    for points_of(ours) {
        normal, texcoord := normals_of(ours)[it_index], texcoords_of(ours)[it_index];
        same_normal := distance(normal, normals[it_index]) < 0.0005 || mirrored && distance(normal, -normals[it_index]) < 0.0005;
        if distance(it, points[it_index]) < 0.000002 * abs(size) && same_normal && distance(texcoord, texcoords[it_index]) < 0.000001 continue;
        check(false, tprint("corner % of % is % % %, in raylib % % %", it_index, name, it, normal, texcoord, points[it_index], normals[it_index], texcoords[it_index]));
    }
    check((ours.indices.count != 0) == (theirs.indices != null), tprint("% with or without indices", name));
    for ours.indices check(it == theirs.indices[it_index], tprint("index % of % is %, in raylib %", it_index, name, it, theirs.indices[it_index]));
}

compare_with_raylib :: () {
    for size: float32.[1, 2.5, 0.001, 1000] {
        for rings: 3..7 for slices: 3..7 {
            across, along := cast(s32) rings, cast(s32) slices;
            compare(#code gen_mesh_sphere(size, rings, slices), #code Raylib.GenMeshSphere(size, across, along), size);
            compare(#code gen_mesh_hemi_sphere(size, rings, slices), #code Raylib.GenMeshHemiSphere(size, across, along), size);
            compare(#code gen_mesh_torus(0.4, size, rings, slices), #code Raylib.GenMeshTorus(0.4, size, across, along), size);
            compare(#code gen_mesh_knot(1.5, size, rings, slices), #code Raylib.GenMeshKnot(1.5, size, across, along), size);
            compare(#code gen_mesh_plane(size, size * 2, rings - 2, slices - 2), #code Raylib.GenMeshPlane(size, size * 2, across - 2, along - 2), size * 2);
        }
        for slices: 3..9 {
            count := cast(s32) slices;
            compare(#code gen_mesh_cylinder(size, size * 3, slices), #code Raylib.GenMeshCylinder(size, size * 3, count), size * 3);
            compare(#code gen_mesh_cone(size, size * 3, slices), #code Raylib.GenMeshCone(size, size * 3, count), size * 3);
            compare(#code gen_mesh_poly(slices, size), #code Raylib.GenMeshPoly(count, size), size);
        }
        compare(#code gen_mesh_cube(size, size * 2, size * 3), #code Raylib.GenMeshCube(size, size * 2, size * 3), size * 3);
        slope, cells := gray_image(3, 2, SLOPE), color_image(3, 2, CELLS);
        box := Vector3.{4 * size, 10 * size, 6 * size};
        compare(#code gen_mesh_heightmap(slope, box), #code Raylib.GenMeshHeightmap(to_raylib(slope), to_raylib(box)), size * 10);
        compare(#code gen_mesh_cubicmap(cells, box), #code Raylib.GenMeshCubicmap(to_raylib(cells), to_raylib(box)), size * 10);
        reset_temporary_storage();
    }
    compare(#code gen_mesh_sphere(1, 64, 64), #code Raylib.GenMeshSphere(1, 64, 64), 1);
    compare(#code gen_mesh_torus(0.25, 4, 16, 32), #code Raylib.GenMeshTorus(0.25, 4, 16, 32), 4);
    compare(#code gen_mesh_knot(1, 2, 16, 128), #code Raylib.GenMeshKnot(1, 2, 16, 128), 2);
    compare(#code gen_mesh_cylinder(1, 2, 300), #code Raylib.GenMeshCylinder(1, 2, 300), 2);

    for radius: float32.[-1, 0.05, 5] {
        if radius != 5 compare(#code gen_mesh_torus(radius, 2, 4, 5), #code Raylib.GenMeshTorus(radius, 2, 4, 5), 2);
        compare(#code gen_mesh_knot(radius, 2, 4, 5), #code Raylib.GenMeshKnot(radius, 2, 4, 5), 2);
    }
    compare(#code gen_mesh_hemi_sphere(-1, 3, 4), #code Raylib.GenMeshHemiSphere(-1, 3, 4), 1);
    compare(#code gen_mesh_sphere(-1, 3, 4), #code Raylib.GenMeshSphere(-1, 3, 4), 1);
    compare(#code gen_mesh_sphere(0, 3, 4), #code Raylib.GenMeshSphere(0, 3, 4), 1);
    compare(#code gen_mesh_cylinder(-1, 2, 4), #code Raylib.GenMeshCylinder(-1, 2, 4), 2);
    compare(#code gen_mesh_poly(5, -2), #code Raylib.GenMeshPoly(5, -2), 2);
    compare(#code gen_mesh_cylinder(1, -2, 4), #code Raylib.GenMeshCylinder(1, -2, 4), 2, mirrored = true);
    compare(#code gen_mesh_cone(1, -2, 4), #code Raylib.GenMeshCone(1, -2, 4), 2, mirrored = true);
    compare(#code gen_mesh_cube(-1, 2, 3), #code Raylib.GenMeshCube(-1, 2, 3), 3, mirrored = true);
    compare(#code gen_mesh_plane(-2, 4, 2, 3), #code Raylib.GenMeshPlane(-2, 4, 2, 3), 4, mirrored = true);
    compare(#code gen_mesh_cubicmap(color_image(3, 2, CELLS), .{-1, 3, 2}), #code Raylib.GenMeshCubicmap(to_raylib(color_image(3, 2, CELLS)), .{-1, 3, 2}), 3, mirrored = true);
    compare(#code gen_mesh_heightmap(gray_image(3, 2, SLOPE), .{-4, 10, 6}), #code Raylib.GenMeshHeightmap(to_raylib(gray_image(3, 2, SLOPE)), .{-4, 10, 6}), 10);
}

volume_of :: (mesh: Mesh) -> float32 {
    points := points_of(mesh);
    sum: float64;
    for 0..mesh.triangle_count - 1 {
        a, b, c := points[corner_of(mesh, 3 * it)], points[corner_of(mesh, 3 * it + 1)], points[corner_of(mesh, 3 * it + 2)];
        sum += dot(a, cross(b, c));
    }
    return cast(float32) (sum / 6);
}

Edge :: struct {
    from, to: Vector3;
}

check_surface :: (name: string, mesh: Mesh, closed: bool, turned := false) {
    points, normals := points_of(mesh), normals_of(mesh);
    for normals check(abs(length(it) - 1) < 0.00001, tprint("normal % of % has the length %", it_index, name, length(it)));
    for texcoords_of(mesh) check(it.x >= 0 && it.x <= 1 && it.y >= 0 && it.y <= 1, tprint("% has the texture coordinates %", name, it));
    edges: Table(Edge, s64, given_hash_function = hash_of_edge, given_compare_function = same_edge);
    defer deinit(*edges);
    for 0..mesh.triangle_count - 1 {
        corners := s64.[corner_of(mesh, 3 * it), corner_of(mesh, 3 * it + 1), corner_of(mesh, 3 * it + 2)];
        a, b, c := points[corners[0]], points[corners[1]], points[corners[2]];
        if a == b || b == c || c == a continue;
        front := cross(b - a, c - a);
        for corners check(dot(normals[it], front) > 0, tprint("a normal of triangle % of % points into it", it_index, name));
        for edge: Edge.[.{a, b}, .{b, c}, .{c, a}] {
            count := find_or_add(*edges, edge);
            count.* += 1;
            back := find_or_add(*edges, .{edge.to, edge.from});
            back.* -= 1;
        }
    }
    if closed for edges check(it == 0, tprint("% is open at %", name, it_index));
    volume := volume_of(mesh);
    if closed check(ifx turned then volume < 0 else volume > 0, tprint("% is inside out, volume %", name, volume));
}

hash_of_edge :: (edge: Edge) -> u32 {
    total := edge.from * .{3, 5, 7} + edge.to * .{11, 13, 17};
    sum := total.x + total.y + total.z + 0.0;
    return get_hash(ifx sum == 0 then cast(float32) 0 else sum);
}

same_edge :: (a: Edge, b: Edge) -> bool { return a.from == b.from && a.to == b.to; }

check_volume :: (name: string, mesh: Mesh, least: float32, most: float32) {
    volume := volume_of(mesh);
    check(volume >= least && volume <= most, tprint("% has the volume %, expected % to %", name, volume, least, most));
    accept(#code unload_mesh(mesh));
}

check_shapes :: () {
    cube := made(#code gen_mesh_cube(2, 3, 5));
    check_surface("cube", cube, closed = true);
    check_volume("cube", cube, 29.9999, 30.0001);
    sphere := made(#code gen_mesh_sphere(2, 32, 32));
    check_surface("sphere", sphere, closed = true);
    check_volume("sphere", sphere, 0.98 * 4.0 / 3 * PI * 8, 4.0 / 3 * PI * 8);
    half := made(#code gen_mesh_hemi_sphere(2, 32, 32));
    check_surface("half sphere", half, closed = false);
    check_volume("half sphere", half, 0.98 * 2.0 / 3 * PI * 8, 2.0 / 3 * PI * 8);
    for slices: 4..12 {
        base := 0.5 * slices * 4 * sin(TAU / slices);
        cylinder := made(#code gen_mesh_cylinder(2, 3, slices));
        check_surface("cylinder", cylinder, closed = true);
        check_volume("cylinder", cylinder, base * 3 * 0.99999, base * 3 * 1.00001);
        cone := made(#code gen_mesh_cone(2, 3, slices));
        check_surface("cone", cone, closed = true);
        check_volume("cone", cone, base * 0.99999, base * 1.00001);
    }
    torus := made(#code gen_mesh_torus(0.25, 4, 32, 32));
    check_surface("torus", torus, closed = true);
    ring := TAU * 2 * PI * 0.25;
    check_volume("torus", torus, 0.98 * ring, ring);
    knot := made(#code gen_mesh_knot(1, 2, 16, 128));
    check_surface("knot", knot, closed = true);
    accept(#code unload_mesh(knot));

    turned := made(#code gen_mesh_cylinder(2, -3, 8));
    check_surface("cylinder of negative height", turned, closed = true, turned = true);
    accept(#code unload_mesh(turned));
    block := made(#code gen_mesh_cubicmap(color_image(1, 1, .[WHITE]), .{2, 3, 5}));
    check_surface("one white pixel", block, closed = true);
    check_volume("one white pixel", block, 29.9999, 30.0001);
    room := made(#code gen_mesh_cubicmap(color_image(1, 1, .[BLACK]), .{2, 3, 5}));
    check_surface("one black pixel", room, closed = false);
    check(room.triangle_count == 4, "a black pixel has a floor and a ceiling");
    accept(#code unload_mesh(room));
    polygon := made(#code gen_mesh_poly(6, 2));
    check_surface("polygon", polygon, closed = false);
    expect_hit("ray at a corner of a polygon", hit_at(polygon, .{0, 3, 1.99}, .{0, -1, 0}), 3, .{0, 0, 1.99}, .{0, 1, 0});
    check(!hit_at(polygon, .{1.99, 3, 0}, .{0, -1, 0}).hit, "a ray beside a polygon");
    accept(#code unload_mesh(polygon));
    flat := made(#code gen_mesh_plane(4, 6, 3, 2));
    check_surface("plane", flat, closed = false);
    check(get_mesh_bounding_box(flat) == .{.{-2, 0, -3}, .{2, 0, 3}}, "plane around its middle");
    accept(#code unload_mesh(flat));
}

operator == :: (a: BoundingBox, b: BoundingBox) -> bool { return a.min == b.min && a.max == b.max; }

hit_at :: (mesh: Mesh, position: Vector3, direction: Vector3) -> RayCollision {
    return get_ray_collision_mesh(.{position, direction}, mesh, matrix_identity());
}

expect_hit :: (name: string, actual: RayCollision, distance: float32, point: Vector3, normal: Vector3) {
    near := abs(actual.distance - distance) < 0.00001 && nearly_equal(actual.point, point, 0.00001) && nearly_equal(actual.normal, normal, 0.00001);
    check(actual.hit && near, tprint("% expected % % %, got %", name, distance, point, normal, actual));
}

check_height_map :: () {
    hill := made(#code gen_mesh_heightmap(gray_image(3, 2, SLOPE), .{4, 10, 6}));
    THIRD :: 0.57735026;
    for points_of(hill) {
        check(abs(it.y - it.x - it.z) < 0.00001, tprint("the slope rises by 1 in both directions, not %", it));
        check(nearly_equal(normals_of(hill)[it_index], .{-THIRD, THIRD, -THIRD}, 0.00001), "the normal of the slope");
        check(nearly_equal(texcoords_of(hill)[it_index], .{it.x / 4, it.z / 6}, 0.000001), "the picture covers the whole slope");
    }
    check(get_mesh_bounding_box(hill) == .{.{0, 0, 0}, .{4, 10, 6}}, "the size of the slope");
    accept(#code unload_mesh(hill));

    colors := Color.[.{30, 60, 90, 0}, .{255, 0, 0, 255}, .{0, 255, 255, 255}, WHITE];
    colored := made(#code gen_mesh_heightmap(color_image(2, 2, colors), .{1, 255, 1}));
    for float32.[60, 85, 170, 255] {
        corner := Vector3.{xx (it_index % 2), 0, xx (it_index / 2)};
        found := false;
        for points_of(colored) if it.x == corner.x && it.z == corner.z && abs(it.y - float32.[60, 85, 170, 255][it_index_of(corner)]) < 0.0001 found = true;
        check(found, tprint("the height of a colored pixel is the mean of red, green and blue, %", it));
    }
    accept(#code unload_mesh(colored));
}

it_index_of :: (corner: Vector3) -> s64 { return cast(s64) (corner.x + 2 * corner.z); }

check_cubic_map :: () {
    map := made(#code gen_mesh_cubicmap(color_image(3, 2, CELLS), .{1, 3, 2}));
    check(map.triangle_count == 36, "18 sides of three blocks and two rooms");
    expect_hit("wall between white and black", hit_at(map, .{2, 1, 0}, .{-1, 0, 0}), 0.5, .{1.5, 1, 0}, .{1, 0, 0});
    expect_hit("wall in front of a block", hit_at(map, .{0, 1, 2}, .{0, 0, -1}), 1, .{0, 1, 1}, .{0, 0, 1});
    expect_hit("wall behind a block", hit_at(map, .{2, 1, 0}, .{0, 0, 1}), 1, .{2, 1, 1}, .{0, 0, -1});
    expect_hit("wall at the border", hit_at(map, .{-9, 1, 0}, .{1, 0, 0}), 8.5, .{-0.5, 1, 0}, .{-1, 0, 0});
    expect_hit("roof of a block", hit_at(map, .{1, 9, 0}, .{0, -1, 0}), 6, .{1, 3, 0}, .{0, 1, 0});
    expect_hit("floor of a room", hit_at(map, .{2, 1, 0}, .{0, -1, 0}), 1, .{2, 0, 0}, .{0, 1, 0});
    expect_hit("ceiling of a room", hit_at(map, .{2, 1, 0}, .{0, 1, 0}), 2, .{2, 3, 0}, .{0, -1, 0});
    check(!hit_at(map, .{1, 9, 2}, .{0, -1, 0}).hit, "a pixel that is neither white nor black stays empty");
    expect_hit("no wall towards an empty pixel", hit_at(map, .{1, 1, 2}, .{0, 0, -1}), 3, .{1, 1, -1}, .{0, 0, -1});
    accept(#code unload_mesh(map));
}

check_tangents :: () {
    for parts: int.[1, 5, 200] {
        flat := made(#code gen_mesh_plane(2, 3, parts, parts));
        accept(#code gen_mesh_tangents(*flat));
        for 0..flat.vertex_count - 1 {
            tangent := (cast(*Vector4) flat.tangents.data)[it];
            check(nearly_equal(tangent, .{1, 0, 0, -1}, 0.00001), tprint("the picture of a plane of % parts runs along X, not %", parts, tangent));
        }
        first := flat.tangents.data;
        first[0] = 9;
        accept(#code gen_mesh_tangents(*flat));
        check(flat.tangents.data == first && nearly_equal(first[0], 1, 0.00001), "new tangents take the place of the old ones");
        accept(#code unload_mesh(flat));
    }
    compare_tangents :: (ours: Code, theirs: Code) #expand {
        mesh, reference := made(ours), #insert theirs;
        accept(#code gen_mesh_tangents(*mesh));
        Raylib.GenMeshTangents(*reference);
        for 0..mesh.vertex_count - 1 {
            tangent, expected := (cast(*Vector4) mesh.tangents.data)[it], (cast(*Vector4) reference.tangents)[it];
            normal, along := normals_of(mesh)[it], Vector3.{tangent.x, tangent.y, tangent.z};
            check(abs(length(along) - 1) < 0.00001 && abs(dot(along, normal)) < 0.00001, tprint("tangent % does not lie in the surface with the normal %", tangent, normal));
            if has_no_area(mesh, it) continue;
            check(nearly_equal(tangent, expected, 0.001), tprint("tangent % of % is %, in raylib %", it, #run code_to_string(ours), tangent, expected));
        }
        accept(#code unload_mesh(mesh));
    }
    compare_tangents(#code gen_mesh_cube(1, 2, 3), #code Raylib.GenMeshCube(1, 2, 3));
    compare_tangents(#code gen_mesh_torus(0.25, 4, 16, 32), #code Raylib.GenMeshTorus(0.25, 4, 16, 32));
    compare_tangents(#code gen_mesh_knot(1, 2, 16, 32), #code Raylib.GenMeshKnot(1, 2, 16, 32));
    compare_tangents(#code gen_mesh_heightmap(gray_image(3, 2, SLOPE), .{4, 10, 6}), #code Raylib.GenMeshHeightmap(to_raylib(gray_image(3, 2, SLOPE)), .{4, 10, 6}));
    compare_tangents(#code gen_mesh_hemi_sphere(2, 9, 9), #code Raylib.GenMeshHemiSphere(2, 9, 9));

    vertices := float32.[0, 0, 0, 1, 0, 0, 0, 1, 0, 0, 0, 0, 1, 0, 0, 0, 1, 0];
    normals := float32.[0, 0, 1, 0, 0, 1, 0, 0, 1, 0, 0, 1, 0, 0, 1, 0, 0, 1];
    texcoords := float32.[0, 0, 1, 0, 0, 1, 0, 0, 1, 0, 0, 1];
    by_hand := Mesh.{vertex_count = 3, triangle_count = 1, vertices = .{9, vertices.data}, normals = .{9, normals.data}, texcoords = .{6, texcoords.data}};
    refuse_tangents("Before upload_mesh(), put an array with 4 numbers for each vertex into Mesh.tangents. gen_mesh_tangents() fills it.", by_hand);
    own: [12] float32;
    by_hand.tangents = own;
    accept(#code gen_mesh_tangents(*by_hand));
    check(by_hand.tangents.data == own.data, "the tangents before the upload stay in the array of the program");
    for own check(it == float32.[1, 0, 0, 1][it_index % 4], tprint("the tangents before the upload are %", own));
    without := by_hand;
    without.texcoords = .[];
    refuse_tangents("gen_mesh_tangents() needs vertices, texture coordinates and normals for each vertex of Mesh.vertex_count.", without);
    without = by_hand;
    without.triangle_count = 2;
    refuse_tangents("Mesh.triangle_count is larger than the arrays of the mesh.", without);
    without = by_hand;
    without.indices = u32.[0, 1, 3];
    refuse_tangents("A mesh index points past the last vertex.", without);

    gone := made(#code gen_mesh_cube(1, 1, 1));
    accept(#code unload_mesh(gone));
    refuse_tangents("This mesh is already unloaded.", gone);

    before := float32.[0, 1, 0, -1, 0, 1, 0, -1, 0, 1, 0, -1];
    uploaded := by_hand;
    uploaded.tangents = before;
    accept(#code upload_mesh(*uploaded, false));
    ON_DIRECT3D12 :: "gen_mesh_tangents() on a mesh that was uploaded with tangents needs the Vulkan renderer. Direct3D 12 does not support it yet.";
    refused := ifx renderer_info().backend == .VULKAN then "The new values must lie inside the array of the mesh." else ON_DIRECT3D12;
    zeros: [24] float32;
    larger := Mesh.{id = uploaded.id, vertex_count = 6, triangle_count = 2, vertices = vertices, normals = normals, texcoords = texcoords, tangents = zeros};
    refuse_tangents(refused, larger);
    larger.tangents = .[];
    refuse_tangents(refused, larger);
    ok, error := gen_mesh_tangents(*uploaded);
    if renderer_info().backend == .VULKAN {
        check(ok && uploaded.tangents[0] == 1 && uploaded.tangents[1] == 0 && uploaded.tangents[3] == 1, "new tangents of an uploaded mesh");
    } else {
        check(error == ON_DIRECT3D12 && uploaded.tangents[1] == 1,
              tprint("the refusal of Direct3D 12 is '%'", error));
    }
    accept(#code unload_mesh(uploaded));
}

has_no_area :: (mesh: Mesh, corner: s64) -> bool {
    if mesh.indices.count return false;
    points := array_view(points_of(mesh), corner / 3 * 3, 3);
    return points[0] == points[1] || points[1] == points[2] || points[2] == points[0];
}

refuse_tangents :: (reason: string, mesh: Mesh) {
    broken := mesh;
    before := array_copy(mesh.tangents,, temp);
    ok, error := gen_mesh_tangents(*broken);
    check(!ok && error == reason, tprint("expected the error '%', got '%'", reason, error));
    check(broken.tangents.count == before.count, "a refused call gives the mesh no new array");
    for before check(broken.tangents[it_index] == it, tprint("a refused call changes the tangents from % to %", before, broken.tangents));
}

RAYS :: 4000;

check_rays :: () {
    ball := made(#code gen_mesh_sphere(1, 24, 24));
    for 1..RAYS {
        start, target := random_vector(3), random_vector(0.5);
        if length(start) < 1.5 continue;
        check(hit_at(ball, start, target - start).hit, tprint("a ray from % to % passes through a sphere", start, target));
    }
    accept(#code unload_mesh(ball));

    cube := made(#code gen_mesh_cube(2, 2, 2));
    moved := matrix_multiply(matrix_scale(3, 1, 1), matrix_translate(10, 0, 0));
    expect_hit("moved and stretched cube", get_ray_collision_mesh(.{.{0, 0, 0}, .{2, 0, 0}}, cube, moved), 3.5, .{7, 0, 0}, .{-1, 0, 0});
    check(!get_ray_collision_mesh(.{.{0, 1.001, 0}, .{1, 0, 0}}, cube, moved).hit, "a ray above the moved cube");
    expect_hit("ray from inside", get_ray_collision_mesh(.{.{10, 0, 0}, .{0, 1, 0}}, cube, moved), 1, .{10, 1, 0}, .{0, 1, 0});
    broken := cube;
    broken.triangle_count = 1000;
    check(hit_at(broken, .{0, 0, 9}, .{0, 0, -1}).distance == 8, "a wrong number of triangles does no harm");
    broken = cube;
    broken.vertex_count = 20;
    check(hit_at(broken, .{-9, 0, 0}, .{1, 0, 0}).distance == 10, "a ray passes the side with missing corners and meets the one behind it");
    apart := float32.[1, -2, 3, 4, -5, 6];
    check(get_mesh_bounding_box(.{vertex_count = 2, vertices = apart}) == .{.{1, -5, 3}, .{4, -2, 6}}, "the box around two corners");
    empty: Mesh;
    check(!hit_at(empty, .{0, 0, 9}, .{0, 0, -1}).hit && get_mesh_bounding_box(empty) == .{}, "an empty mesh");
    accept(#code unload_mesh(cube));

    corners := float32.[1, 1, 1, 3, 1, 1, 1, 3, 1];
    triangle := Mesh.{vertex_count = 3, triangle_count = 1, vertices = corners};
    FRONT :: BoundingBox.{.{1, 1, 1}, .{3, 3, 1}};
    for 1..2 {
        expect_hit("ray at a triangle", hit_at(triangle, .{1.5, 1.5, 4}, .{0, 0, -1}), 3, .{1.5, 1.5, 1}, .{0, 0, 1});
        check(get_mesh_bounding_box(triangle) == FRONT, "the box of a triangle");
        if it == 1 accept(#code upload_mesh(*triangle, false));
    }
    accept(#code unload_mesh(triangle));
    check(!hit_at(triangle, .{1.5, 1.5, 4}, .{0, 0, -1}).hit, "a ray meets an unloaded mesh");
    check(get_mesh_bounding_box(triangle) == .{}, "an unloaded mesh has a box");

    ring := made(#code gen_mesh_torus(0.25, 4, 16, 32));
    reference := Raylib.GenMeshTorus(0.25, 4, 16, 32);
    hits, only_ours := 0, 0;
    for 1..RAYS {
        axis := random_vector(1);
        if length(axis) < 0.1 continue;
        pose := matrix_multiply(quaternion_to_matrix(quaternion_from_axis_angle(axis, random_get_within_range(-3, 3))), matrix_translate(random_get_within_range(-2, 2), 0, 0));
        start, target := random_vector(6), vector3_transform(random_vector(1.5), pose);
        ray := Ray.{start, target - start};
        ours := get_ray_collision_mesh(ray, ring, pose);
        theirs := Raylib.GetRayCollisionMesh(.{to_raylib(ray.position), to_raylib(ray.direction)}, reference, (cast(*Raylib.Matrix) *pose).*);
        if theirs.hit check(ours.hit && abs(ours.distance - theirs.distance) < 0.0005 && nearly_equal(ours.point, from_raylib(theirs.point), 0.001),
                            tprint("ray % at a torus % gives %, in raylib %", ray, pose, ours, theirs));
        hits += cast(int) ours.hit;
        if ours.hit && !theirs.hit only_ours += 1;
    }
    check(hits > RAYS / 4 && only_ours <= RAYS / 1000, tprint("% rays hit the torus, raylib misses % of them", hits, only_ours));
    print("% of % rays hit the torus, raylib misses % of them\n", hits, RAYS, only_ours);
    accept(#code unload_mesh(ring));
}

random_vector :: (reach: float32) -> Vector3 {
    return .{random_get_within_range(-reach, reach), random_get_within_range(-reach, reach), random_get_within_range(-reach, reach)};
}

check_refusals :: () {
    TOO_MANY :: "A generated mesh can have at most 16,777,216 corners. Ask for fewer parts.";
    for few: int.[2, 1, 0, -1, -9223372036854775807] {
        refuse("gen_mesh_poly() needs at least 3 sides.", #code gen_mesh_poly(few, 1));
        refuse("gen_mesh_sphere() needs at least 3 rings and 3 slices.", #code gen_mesh_sphere(1, few, 9));
        refuse("gen_mesh_sphere() needs at least 3 rings and 3 slices.", #code gen_mesh_sphere(1, 9, few));
        refuse("gen_mesh_hemi_sphere() needs at least 3 rings and 3 slices.", #code gen_mesh_hemi_sphere(1, few, 9));
        refuse("gen_mesh_hemi_sphere() needs at least 3 rings and 3 slices.", #code gen_mesh_hemi_sphere(1, 9, few));
        refuse("gen_mesh_cylinder() needs at least 3 slices.", #code gen_mesh_cylinder(1, 1, few));
        refuse("gen_mesh_cone() needs at least 3 slices.", #code gen_mesh_cone(1, 1, few));
        refuse("gen_mesh_torus() needs at least 3 segments and 3 sides.", #code gen_mesh_torus(1, 1, few, 9));
        refuse("gen_mesh_torus() needs at least 3 segments and 3 sides.", #code gen_mesh_torus(1, 1, 9, few));
        refuse("gen_mesh_knot() needs at least 3 segments and 3 sides.", #code gen_mesh_knot(1, 1, few, 9));
        refuse("gen_mesh_knot() needs at least 3 segments and 3 sides.", #code gen_mesh_knot(1, 1, 9, few));
        if few > 0 continue;
        refuse("gen_mesh_plane() needs at least 1 part along each side.", #code gen_mesh_plane(1, 1, few, 9));
        refuse("gen_mesh_plane() needs at least 1 part along each side.", #code gen_mesh_plane(1, 1, 9, few));
    }
    for many: int.[4096, 0x1000000, 0x7fffffffffffffff] {
        refuse(TOO_MANY, #code gen_mesh_sphere(1, many, 4096));
        refuse(TOO_MANY, #code gen_mesh_hemi_sphere(1, 4096, many));
        refuse(TOO_MANY, #code gen_mesh_torus(1, 1, many, many));
        refuse(TOO_MANY, #code gen_mesh_knot(1, 1, many, many));
        refuse(TOO_MANY, #code gen_mesh_plane(1, 1, many, 4096));
        if many == 4096 continue;
        refuse(TOO_MANY, #code gen_mesh_cylinder(1, 1, many));
        refuse(TOO_MANY, #code gen_mesh_cone(1, 1, many));
        refuse(TOO_MANY, #code gen_mesh_poly(many, 1));
    }
    for bad: float32.[FLOAT32_NAN, FLOAT32_INFINITY, -FLOAT32_INFINITY] {
        refuse("The sizes for gen_mesh_poly() must be finite.", #code gen_mesh_poly(3, bad));
        refuse("The sizes for gen_mesh_plane() must be finite.", #code gen_mesh_plane(1, bad, 1, 1));
        refuse("The sizes for gen_mesh_cube() must be finite.", #code gen_mesh_cube(1, 1, bad));
        refuse("The sizes for gen_mesh_sphere() must be finite.", #code gen_mesh_sphere(bad, 3, 3));
        refuse("The sizes for gen_mesh_hemi_sphere() must be finite.", #code gen_mesh_hemi_sphere(bad, 3, 3));
        refuse("The sizes for gen_mesh_cylinder() must be finite.", #code gen_mesh_cylinder(1, bad, 3));
        refuse("The sizes for gen_mesh_cone() must be finite.", #code gen_mesh_cone(bad, 1, 3));
        refuse("The sizes for gen_mesh_torus() must be finite.", #code gen_mesh_torus(bad, 1, 3, 3));
        refuse("The sizes for gen_mesh_torus() must be finite.", #code gen_mesh_torus(1, bad, 3, 3));
        refuse("The sizes for gen_mesh_knot() must be finite.", #code gen_mesh_knot(bad, 1, 3, 3));
        refuse("The sizes for gen_mesh_heightmap() must be finite.", #code gen_mesh_heightmap(gray_image(3, 2, SLOPE), .{1, 1, bad}));
        refuse("The sizes for gen_mesh_cubicmap() must be finite.", #code gen_mesh_cubicmap(color_image(3, 2, CELLS), .{bad, 1, 1}));
    }
    for size: ([2] s32).[.[1, 1], .[2, 1], .[1, 2]] {
        refuse("gen_mesh_heightmap() needs an image of at least 2 by 2 pixels.", #code gen_mesh_heightmap(gray_image(size[0], size[1], .{cast(s64) size[0] * size[1], SLOPE.data}), .{1, 1, 1}));
    }
    refuse("gen_mesh_cubicmap() needs an image with at least one white or black pixel.", #code gen_mesh_cubicmap(color_image(1, 1, .[GRAY]), .{1, 1, 1}));
    _, no_image := is_image_valid(.{});
    refuse(no_image, #code gen_mesh_heightmap(.{}, .{1, 1, 1}));
    refuse(no_image, #code gen_mesh_cubicmap(.{}, .{1, 1, 1}));
}

check_more_than_65535_corners :: () {
    wide := made(#code gen_mesh_plane(300, 300, 300, 300));
    check(wide.vertex_count == 301 * 301 && wide.indices[wide.indices.count - 2] == 301 * 301 - 1, "a plane with 90,601 corners");
    for 1..10 {
        x, z := random_get_within_range(-149, 149), random_get_within_range(-149, 149);
        expect_hit("ray at a large plane", hit_at(wide, .{x, 1, z}, .{0, -1, 0}), 1, .{x, 0, z}, .{0, 1, 0});
    }
    accept(#code unload_mesh(wide));
    ball := made(#code gen_mesh_sphere(1, 300, 300));
    check(ball.triangle_count == 180000, "a sphere with 540,000 corners");
    check_volume("large sphere", ball, 0.9995 * 4.0 / 3 * PI, 4.0 / 3 * PI);
}

check_memory :: () {
    allocations_before_this_call_will_not_be_considered_leaks();
    {
        auto_release_temp();
        check_shapes();
        check_height_map();
        check_cubic_map();
        check_tangents();
        check_refusals();
    }
    report := make_leak_report();
    defer deinit(*report);
    for report.sorted_summaries check(false, tprint("% arrays with % bytes were never released", it.count, it.bytes));
}

SAMPLES :: Vector2.[.{0, 0}, .{0.02, 0}, .{-0.02, 0}, .{0, 0.02}, .{0, -0.02}];
PICTURE :: Color.[RED, ORANGE, YELLOW, GREEN, DARKGREEN, SKYBLUE, BLUE, PURPLE, PINK, WHITE, LIGHTGRAY, BROWN, MAROON, GOLD, LIME, DARKBLUE];

Sample :: struct {
    color: Color = BACKGROUND;
    depth: float64 = FLOAT64_INFINITY;
}

quarter :: (part: float64) -> s64 {
    column := cast(s64) floor(part * 4);
    return column % 4;
}

paint_mesh :: (samples: [] Sample, mesh: Mesh, pose: Matrix) {
    points, texcoords := points_of(mesh), texcoords_of(mesh);
    for triangle: 0..mesh.triangle_count - 1 {
        corners: [3] Vector3;
        places: [3] Vector2;
        for * corners {
            corner := corner_of(mesh, 3 * triangle + it_index);
            it.* = vector3_transform(points[corner], pose);
            it.y = -it.y;
            places[it_index] = texcoords[corner];
        }
        a, b, c := corners[0], corners[1], corners[2];
        side :: (from: Vector3, to: Vector3, x: float64, y: float64) -> float64 { return (cast(float64) to.x - from.x) * (y - from.y) - (cast(float64) to.y - from.y) * (x - from.x); }
        area := side(a, b, c.x, c.y);
        if area >= 0 continue;
        for y: max(0, cast(s64) min(a.y, b.y, c.y) - 1)..min(HEIGHT - 1, cast(s64) max(a.y, b.y, c.y) + 1)
        for x: max(0, cast(s64) min(a.x, b.x, c.x) - 1)..min(WIDTH - 1, cast(s64) max(a.x, b.x, c.x) + 1) {
            for offset, number: SAMPLES {
                px, py := x + 0.5 + cast(float64) offset.x, y + 0.5 + cast(float64) offset.y;
                share_a, share_b, share_c := side(b, c, px, py) / area, side(c, a, px, py) / area, side(a, b, px, py) / area;
                if share_a < 0 || share_b < 0 || share_c < 0 continue;
                depth := -(share_a * a.z + share_b * b.z + share_c * c.z);
                sample := *samples[(y * WIDTH + x) * SAMPLES.count + number];
                if depth >= sample.depth continue;
                u := share_a * places[0].x + share_b * places[1].x + share_c * places[2].x;
                v := share_a * places[0].y + share_b * places[1].y + share_c * places[2].y;
                sample.* = .{PICTURE[quarter(v) * 4 + quarter(u)], depth};
            }
        }
    }
}

first_wrong_pixel :: (colors: [] Color, samples: [] Sample) -> string {
    for color, index: colors {
        around := array_view(samples, index * SAMPLES.count, SAMPLES.count);
        for around if it.color == color continue color;
        return tprint("pixel %, % is %, expected %", index % WIDTH, index / WIDTH, color, around[0].color);
    }
    return "";
}

read_window :: (colors: [] Color) {
    window := Win.FindWindowA(null, to_c_string(TITLE,, temp));
    process: u32;
    check(Win.GetWindowThreadProcessId(window, *process) != 0 && process == Win.GetCurrentProcessId(), "find the window");
    dc := Win.CreateCompatibleDC(null);
    defer Win.DeleteDC(dc);
    info: Win.BITMAPINFO;
    info.bmiHeader = .{biSize = size_of(Win.BITMAPINFOHEADER), biWidth = WIDTH, biHeight = -HEIGHT, biPlanes = 1, biBitCount = 32, biCompression = Win.BI_RGB};
    bits: *void;
    bitmap := Win.CreateDIBSection(dc, *info, .DIB_RGB_COLORS, *bits, null, 0);
    check(bitmap != null, "create a bitmap for the window");
    defer Win.DeleteObject(bitmap);
    previous := Win.SelectObject(dc, bitmap);
    defer Win.SelectObject(dc, previous);
    check(Win.PrintWindow(window, dc, xx (Win.PW_CLIENTONLY | Win.PW_RENDERFULLCONTENT)) && Win.GdiFlush(), "read the window");
    pixels := cast(*Win.RGBQUAD) bits;
    for * colors it.* = .{pixels[it_index].rgbRed, pixels[it_index].rgbGreen, pixels[it_index].rgbBlue, 255};
}

check_pictures :: (output: string) {
    slope: [64] u8;
    for * slope it.* = cast(u8) (127 + 120 * sin(cast(float32) (it_index % 8)) * cos(cast(float32) (it_index / 8)));
    B, W :: BLACK, WHITE;
    maze := Color.[W, W, W, W, W, B, B, W, W, B, W, W, W, B, B, B];
    meshes := Mesh.[
        made(#code gen_mesh_poly(7, 1)), made(#code gen_mesh_plane(2, 2, 4, 3)), made(#code gen_mesh_cube(1.4, 1.2, 1)),
        made(#code gen_mesh_sphere(1, 12, 16)), made(#code gen_mesh_hemi_sphere(1, 12, 16)), made(#code gen_mesh_cylinder(0.7, 1.4, 14)),
        made(#code gen_mesh_cone(0.8, 1.4, 14)), made(#code gen_mesh_torus(0.4, 1.4, 14, 20)), made(#code gen_mesh_knot(1, 1.1, 12, 96)),
        made(#code gen_mesh_heightmap(gray_image(8, 8, slope), .{1.8, 0.6, 1.8})), made(#code gen_mesh_cubicmap(color_image(4, 4, maze), .{0.4, 0.4, 0.4})),
        made(#code gen_mesh_plane(1.8, 1.8, 299, 299))];
    texture, error := load_texture_from_image(color_image(4, 4, PICTURE));
    check(!error, error);
    material := load_material_default();
    accept(#code set_material_texture(*material, .DIFFUSE, texture));
    samples := NewArray(WIDTH * HEIGHT * SAMPLES.count, Sample);
    defer array_free(samples);

    middle := Vector3.{WIDTH / 2, -HEIGHT / 2, 0};
    camera := Camera3D.{position = middle + .{0, 0, 500}, target = middle, fovy = HEIGHT, projection = .ORTHOGRAPHIC};
    accept(#code begin_drawing());
    accept(#code clear_background(BACKGROUND));
    accept(#code begin_mode_3d(camera));
    tilt := matrix_multiply(quaternion_to_matrix(quaternion_from_axis_angle(.{0, 1, 0}, 0.5)), quaternion_to_matrix(quaternion_from_axis_angle(.{1, 0, 0}, 0.6)));
    for meshes {
        box := get_mesh_bounding_box(it);
        center := (box.min + box.max) / -2;
        pose := matrix_multiply(matrix_translate(center.x, center.y, center.z), matrix_multiply(tilt, matrix_scale(50, 50, 50)));
        pose = matrix_multiply(pose, matrix_translate(CELL * (0.5 + it_index % COLUMNS), -CELL * (0.5 + it_index / COLUMNS), 0));
        accept(#code draw_mesh(it, material, pose));
        paint_mesh(samples, it, pose);
    }
    accept(#code end_mode_3d());
    accept(#code end_drawing());

    colors := NewArray(WIDTH * HEIGHT, Color, initialize = false);
    defer array_free(colors);
    deadline := Win.GetTickCount64() + 5000;
    wrong: string;
    while true {
        read_window(colors);
        wrong = first_wrong_pixel(colors, samples);
        if !wrong || Win.GetTickCount64() >= deadline break;
        sleep_milliseconds(16);
    }
    accept(#code export_image(.{data = .{colors.count * size_of(Color), xx colors.data}, width = WIDTH, height = HEIGHT}, tprint("%/generated.png", output)));
    check(!wrong, wrong);
    covered := 0;
    for colors if it != BACKGROUND covered += 1;
    print("% pixels show the generated meshes\n", covered);
    check(covered > 40000, "the meshes cover too little of the window");
    for meshes accept(#code unload_mesh(it));
    accept(#code unload_material(material));
}

main :: () {
    args := get_command_line_arguments();
    defer free(args.data);
    check(args.count == 2, "usage: mesh_generators.exe OUTPUT_DIRECTORY");
    check(Win.SetEnvironmentVariableA("SDL_WINDOW_ACTIVATE_WHEN_SHOWN", "0") != 0, "disable window activation");
    random_seed(20261226);
    refuse("Call init_window() before gen_mesh_cube().", #code gen_mesh_cube(1, 1, 1));
    refuse("Call init_window() before gen_mesh_sphere().", #code gen_mesh_sphere(1, 3, 3));

    Raylib.SetTraceLogLevel(xx Raylib.LOG_WARNING);
    Raylib.SetConfigFlags(xx Raylib.FLAG_WINDOW_HIDDEN);
    Raylib.InitWindow(64, 64, "raylib reference");
    check(Raylib.IsWindowReady(), "open raylib's hidden window");
    accept(#code init_window(WIDTH, HEIGHT, TITLE));
    compare_with_raylib();
    check_memory();
    check_rays();
    check_more_than_65535_corners();
    check_pictures(args[1]);
    close_window();
    print("PASS generated meshes\n");
}
