#import "Basic";
#import "Math";
#import "String";
#import "mrknlib";
#load "model_checks.jai";
mrknlib :: #import "mrknlib";

Voxel :: struct {
    x, y, z, color: u8;
}

SIZE :: 0.25;
CORNERS_OF_A_SIDE :: 4;
SIDES_OF_A_MESH :: 16383;
BRICK :: Color.{180, 60, 20, 255};
GLASS :: Color.{20, 120, 220, 90};

part :: (name: string, content: [] u8, children: [] u8 = .[]) -> [] u8 {
    push_allocator(temp);
    bytes: [..] u8;
    array_add(*bytes, ..cast([] u8) name);
    array_add(*bytes, ..as_bytes(u32.[xx content.count, xx children.count]));
    array_add(*bytes, ..content);
    array_add(*bytes, ..children);
    return bytes;
}

joined :: (parts: .. [] u8) -> [] u8 {
    push_allocator(temp);
    bytes: [..] u8;
    for parts array_add(*bytes, ..it);
    return bytes;
}

vox :: (version: u32, parts: .. [] u8) -> [] u8 {
    return joined(cast([] u8) "VOX ", as_bytes(u32.[version]), part("MAIN", .[], joined(..parts)));
}

size_part :: (x: u32, y: u32, z: u32) -> [] u8 {
    return part("SIZE", as_bytes(u32.[x, y, z]));
}

voxels_part :: (voxels: .. Voxel) -> [] u8 {
    return part("XYZI", joined(as_bytes(u32.[xx voxels.count]), as_bytes(voxels)));
}

colors_part :: () -> [] u8 {
    colors: [256] Color;
    for * colors it.* = .{xx it_index, xx (255 - it_index), 7, 255};
    colors[6], colors[8] = BRICK, GLASS;
    return part("RGBA", as_bytes(colors));
}

sample :: () -> [] u8 {
    return vox(150, size_part(4, 5, 6), voxels_part(.{1, 2, 3, 7}, .{2, 2, 3, 9}), colors_part());
}

model_from :: (bytes: [] u8, bytes_allowed := 1 << 30) -> Model, error: string {
    push_allocator(counting);
    file, error := mrknlib.open_vox(bytes, "sample.vox");
    file.allowance.bytes = bytes_allowed;
    if error return .{}, error;
    model:, error = mrknlib.vox_model(*file);
    return model, error;
}

expect_model :: (name: string, bytes: [] u8) -> Model {
    model, error := model_from(place_before_guard_page(bytes));
    require(!error, "%: %", name, error);
    return model;
}

expect_error :: (name: string, bytes: [] u8, expected: string) {
    before := live_allocations;
    model, error := model_from(place_before_guard_page(bytes));
    require(contains(error, expected) && !model.meshes, "%: the error is \"%\" instead of \"%\"", name, error, expected);
    require(live_allocations == before, "% left % allocations", name, live_allocations - before);
}

vector :: (numbers: [] float32, index: s64) -> Vector3 {
    return .{numbers[3 * index], numbers[3 * index + 1], numbers[3 * index + 2]};
}

color_of :: (mesh: Mesh, vertex: s64) -> Color {
    return (cast(*Color) *mesh.colors[4 * vertex]).*;
}

side_facing :: (mesh: Mesh, normal: Vector3, first := 0) -> side: s64 {
    for first..mesh.vertex_count / CORNERS_OF_A_SIDE - 1 if vector(mesh.normals, CORNERS_OF_A_SIDE * it) == normal return it;
    return -1;
}

expect_side :: (name: string, mesh: Mesh, normal: Vector3, low: Vector3, high: Vector3, color: Color) {
    side := side_facing(mesh, normal);
    require(side >= 0, "% has no side that faces %", name, normal);
    box := BoundingBox.{vector(mesh.vertices, CORNERS_OF_A_SIDE * side), vector(mesh.vertices, CORNERS_OF_A_SIDE * side)};
    for CORNERS_OF_A_SIDE * side..CORNERS_OF_A_SIDE * side + CORNERS_OF_A_SIDE - 1 {
        corner := vector(mesh.vertices, it);
        box.min, box.max = min_of(box.min, corner), max_of(box.max, corner);
        require(vector(mesh.normals, it) == normal, "a corner of the side of % that faces % has the normal %", name, normal, vector(mesh.normals, it));
        require(color_of(mesh, it) == color, "the side of % that faces % has the color % instead of %", name, normal, color_of(mesh, it), color);
    }
    require(box.min == low && box.max == high, "the side of % that faces % reaches from % to % instead of % to %", name, normal, box.min, box.max, low, high);
}

min_of :: (a: Vector3, b: Vector3) -> Vector3 { return .{min(a.x, b.x), min(a.y, b.y), min(a.z, b.z)}; }
max_of :: (a: Vector3, b: Vector3) -> Vector3 { return .{max(a.x, b.x), max(a.y, b.y), max(a.z, b.z)}; }

expect_fronts_outside :: (name: string, mesh: Mesh) {
    area := 0.0;
    for triangle: 0..mesh.triangle_count - 1 {
        a, b, c := vector(mesh.vertices, mesh.indices[3 * triangle]), vector(mesh.vertices, mesh.indices[3 * triangle + 1]), vector(mesh.vertices, mesh.indices[3 * triangle + 2]);
        facing := cross(b - a, c - a);
        normal := vector(mesh.normals, mesh.indices[3 * triangle]);
        require(dot(facing, normal) > 0, "triangle % of % shows its back", triangle, name);
        area += length(facing) / 2;
    }
    expected := cast(float64) (mesh.vertex_count / CORNERS_OF_A_SIDE) * SIZE * SIZE;
    require(abs(area - expected) < 0.0001, "the triangles of % cover % instead of %", name, area, expected);
}

check_two_voxels :: () {
    name :: "the sample";
    model := expect_model(name, sample());
    require(model.meshes.count == 1 && model.materials.count == 1 && !model.id, "the sample has % meshes and % materials", model.meshes.count, model.materials.count);
    expect_same("the materials", model.mesh_material, 0);
    mesh := model.meshes[0];
    require(mesh.vertex_count == 10 * CORNERS_OF_A_SIDE && mesh.triangle_count == 20, "two voxels that touch have % vertices and % triangles", mesh.vertex_count, mesh.triangle_count);
    require(!mesh.texcoords && !mesh.tangents && !mesh.bone_indices, "the voxels have more arrays than expected");
    expect_floats("the first corners", array_view(mesh.vertices, 0, 12), 0.25, 0.75, 3.25, 0.25, 1, 3.25, 0.25, 1, 3.5, 0.25, 0.75, 3.5);
    expect_same("the first triangles", array_view(mesh.indices, 0, 6), 0, 2, 1, 0, 3, 2);
    expect_side(name, mesh, .{-1, 0, 0}, .{0.25, 0.75, 3.25}, .{0.25, 1, 3.5}, BRICK);
    expect_side(name, mesh, .{1, 0, 0}, .{0.75, 0.75, 3.25}, .{0.75, 1, 3.5}, GLASS);
    expect_side(name, mesh, .{0, -1, 0}, .{0.25, 0.75, 3.25}, .{0.5, 0.75, 3.5}, BRICK);
    expect_side(name, mesh, .{0, 1, 0}, .{0.25, 1, 3.25}, .{0.5, 1, 3.5}, BRICK);
    expect_side(name, mesh, .{0, 0, -1}, .{0.25, 0.75, 3.25}, .{0.5, 1, 3.25}, BRICK);
    expect_side(name, mesh, .{0, 0, 1}, .{0.25, 0.75, 3.5}, .{0.5, 1, 3.5}, BRICK);
    expect_fronts_outside(name, mesh);
    free_model(model);
}

Rounded_Size :: struct {
    y: u32;
    z: float32;
}

check_size_of_the_model :: () {
    for Rounded_Size.[.{1, 3.75}, .{16, 3.75}, .{17, 7.75}, .{33, 11.75}] {
        model := expect_model("one voxel", vox(200, size_part(1, it.y, 1), voxels_part(.{0, 0, 0, 1})));
        z := vector(model.meshes[0].vertices, 0).z;
        require(z == it.z, "the voxel at y = 0 of % stands at z = % instead of %", it.y, z, it.z);
        free_model(model);
    }
    model := expect_model("the largest size", vox(150, size_part(256, 256, 256), voxels_part(.{255, 0, 255, 1})));
    expect_side("the farthest voxel", model.meshes[0], .{1, 0, 0}, .{64, 63.75, 63.75}, .{64, 64, 64}, WHITE);
    free_model(model);
}

Usual_Color :: struct {
    number: u8;
    color: Color;
}

check_colors :: () {
    for Usual_Color.[.{1, .{255, 255, 255, 255}}, .{2, .{255, 255, 204, 255}}, .{7, .{255, 204, 255, 255}}, .{37, .{204, 255, 255, 255}},
                      .{215, .{0, 0, 51, 255}}, .{216, .{238, 0, 0, 255}}, .{226, .{0, 238, 0, 255}}, .{236, .{0, 0, 238, 255}},
                      .{246, .{238, 238, 238, 255}}, .{255, .{17, 17, 17, 255}}] {
        model := expect_model("a file without colors", vox(150, size_part(1, 1, 1), voxels_part(.{0, 0, 0, it.number})));
        color := color_of(model.meshes[0], 0);
        require(color == it.color, "color % of a file without colors is % instead of %", it.number, color, it.color);
        free_model(model);
    }
    size, voxel := size_part(1, 1, 1), voxels_part(.{0, 0, 0, 7});
    for order: ([] u8).[joined(size, voxel, colors_part()), joined(colors_part(), size, voxel), joined(size, colors_part(), voxel), joined(size, part("nTRN", .[1, 2, 3]), voxel, colors_part(), part("NOTE", .[]))] {
        model := expect_model("another order of the parts", vox(150, order));
        color := color_of(model.meshes[0], 0);
        require(color == BRICK, "order % of the parts gives the color %", it_index, color);
        free_model(model);
    }
}

check_several_models :: () {
    first := joined(size_part(2, 1, 1), voxels_part(.{0, 0, 0, 1}, .{1, 0, 0, 1}));
    second := joined(size_part(20, 1, 1), voxels_part(.{17, 0, 0, 3}));
    model := expect_model("two models", vox(150, part("PACK", as_bytes(u32.[2])), first, second));
    mesh := model.meshes[0];
    require(mesh.vertex_count == 24 && vector(mesh.vertices, 0).x == 4.25, "two models give % vertices from %", mesh.vertex_count, vector(mesh.vertices, 0));
    require(messages.count == 1 && contains(messages[0], "sample.vox: It has 2 models. Only the last one is loaded."), "the messages are %", messages);
    free_model(model);
    forget_messages();

    model = expect_model("two lists of voxels", vox(150, size_part(3, 1, 1), voxels_part(.{0, 0, 0, 1}), voxels_part(.{2, 0, 0, 3})));
    require(model.meshes[0].vertex_count == 48 && !messages.count, "two lists of voxels give % vertices and the messages %", model.meshes[0].vertex_count, messages);
    free_model(model);
}

check_left_out_voxels :: () {
    model := expect_model("a voxel outside the size", vox(150, size_part(2, 2, 2), voxels_part(.{0, 0, 0, 1}, .{15, 15, 15, 1}, .{16, 0, 0, 1}, .{0, 16, 0, 1}, .{0, 0, 16, 1}, .{255, 255, 255, 1})));
    require(model.meshes[0].vertex_count == 48, "voxels outside the size give % vertices", model.meshes[0].vertex_count);
    require(messages.count == 1 && contains(messages[0], "4 voxels outside the size of the model are left out"), "the messages are %", messages);
    free_model(model);
    forget_messages();
    expect_error("a file with an empty voxel", vox(150, size_part(2, 2, 2), voxels_part(.{0, 0, 0, 0})), "has no voxels");
    expect_error("a file without voxels", vox(150, size_part(2, 2, 2), voxels_part()), "has no voxels");
    expect_error("a file without a list of voxels", vox(150, size_part(2, 2, 2)), "has no voxels");
    expect_error("a list of voxels without a whole count", vox(150, size_part(2, 2, 2), part("XYZI", .[1, 0, 0])), "voxels are cut off");
    expect_error("a file without a size", vox(150, voxels_part(.{0, 0, 0, 1})), "has no model");
}

apart :: (count: s64) -> [] Voxel {
    push_allocator(temp);
    voxels := NewArray(count, Voxel);
    for * voxels it.* = .{xx (2 * (it_index % 128)), xx (2 * ((it_index / 128) % 128)), xx (2 * (it_index / 16384)), 1};
    return voxels;
}

last_side :: () -> [] u8 {
    SINGLE_VOXELS :: 8190;
    voxels: [..] Voxel;
    array_add(*voxels, ..apart(SINGLE_VOXELS));
    array_add(*voxels, .{0, 200, 0, 1}, .{1, 200, 0, 1});
    return vox(150, size_part(256, 256, 1), voxels_part(..voxels));
}

check_large_models :: () {
    Split :: struct { voxels: s64; meshes: s64; vertices_of_last: s64; }
    for Split.[.{2730, 1, 65520}, .{2731, 2, 12}, .{16383, 6, 65532}, .{16384, 7, 24}] {
        model, error := model_from(vox(150, size_part(256, 256, 256), voxels_part(..apart(it.voxels))));
        require(!error, "% single voxels: %", it.voxels, error);
        expect_split(tprint("% single voxels", it.voxels), model, 6 * it.voxels, it.meshes, it.vertices_of_last);
        free_model(model);
        reset_temporary_storage();
        forget_messages();
    }
    model, error := model_from(last_side());
    require(!error, "49150 sides: %", error);
    expect_split("49150 sides", model, 49150, 4, 4);
    free_model(model);
}

expect_split :: (name: string, model: Model, sides: s64, meshes: s64, vertices_of_last: s64) {
    require(model.meshes.count == meshes && model.mesh_material.count == meshes, "% have % meshes instead of %", name, model.meshes.count, meshes);
    count := 0;
    for model.meshes {
        count += it.vertex_count;
        require(it.vertex_count == 4 * SIDES_OF_A_MESH || it_index == meshes - 1, "mesh % of % has % vertices", it_index, name, it.vertex_count);
        expect_fronts_outside(tprint("mesh % of %", it_index, name), it);
    }
    require(count == 4 * sides, "% have % vertices instead of %", name, count, 4 * sides);
    require(model.meshes[meshes - 1].vertex_count == vertices_of_last, "the last mesh of % has % vertices instead of %", name, model.meshes[meshes - 1].vertex_count, vertices_of_last);
}

Damage :: struct {
    place: s64;
    value: u32;
    error: string;
}

VERSION         :: 4;
MAIN_SIZE       :: 12;
MAIN_CHILDREN   :: 16;
SIZE_LENGTH     :: 24;
WIDTH           :: 32;
HEIGHT          :: 40;
VOXELS_LENGTH   :: 48;
VOXEL_COUNT     :: 56;
COLORS_LENGTH   :: 72;
COLORS_CHILDREN :: 76;

DAMAGES :: Damage.[
    .{0, 0x20584f57, "not a VOX file"},
    .{VERSION, 151, "VOX version 151"},
    .{VERSION, 0, "VOX version 0"},
    .{MAIN_SIZE, 0xffff_ffff, "part \"MAIN\" promises"},
    .{MAIN_CHILDREN, 0xffff_ffff, "part \"MAIN\" promises"},
    .{SIZE_LENGTH, 0xffff_ffff, "part \"SIZE\" promises 4294967295 bytes, but only"},
    .{SIZE_LENGTH, 8, "size of its model is cut off"},
    .{WIDTH, 0, "0 by 5 by 6 voxels. Each side can have 1 to 256"},
    .{WIDTH, 257, "257 by 5 by 6 voxels"},
    .{HEIGHT, 0xffff_ffff, "4 by 5 by 4294967295 voxels"},
    .{VOXELS_LENGTH, 0xffff_fff0, "part \"XYZI\" promises"},
    .{VOXEL_COUNT, 3, "promises 3 voxels, but has only 2"},
    .{VOXEL_COUNT, 0xffff_ffff, "promises 4294967295 voxels, but has only 2"},
    .{VOXEL_COUNT, 0, "has no voxels"},
    .{COLORS_LENGTH, 1019, "colors are cut off"},
    .{COLORS_LENGTH, 0x7fff_ffff, "part \"RGBA\" promises"},
    .{COLORS_CHILDREN, 0xffff_ffff, "part \"RGBA\" promises"},
];

check_damaged_numbers :: () {
    for DAMAGES {
        damaged := sample();
        memcpy(*damaged[it.place], *it.value, size_of(u32));
        largest_request = 0;
        expect_error(tprint("byte % set to %", it.place, it.value), damaged, it.error);
        require(largest_request < 1 << 16, "byte % set to % allocated % bytes", it.place, it.value, largest_request);
        reset_temporary_storage();
        forget_messages();
    }
}

check_cut_files :: () {
    size := sample().count;
    for 0..size - 1 {
        expected := ifx it < 4 then "not a VOX file" else ifx it < 8 then "cut off inside the header" else ifx it < 20 then "has no model" else "part \"MAIN\" promises";
        expect_error(tprint("a file cut to % bytes", it), array_view(sample(), 0, it), expected);
        reset_temporary_storage();
        forget_messages();
    }
}

check_changed_bits :: () {
    MOST_CELLS :: 258 * 258 * 258;
    accepted, refused: s64;
    before := live_allocations;
    for index: 0..sample().count - 1 for bit: 0..7 {
        damaged := place_before_guard_page(sample());
        damaged[index] ^= cast(u8) (1 << bit);
        largest_request = 0;
        model, error := model_from(damaged);
        for model.meshes for corner: it.indices require(corner < it.vertex_count, "byte % gave an index past the last vertex", index);
        if error refused += 1; else accepted += 1;
        if !error free_model(model);
        require(live_allocations == before, "a file with byte % damaged left memory behind", index);
        require(largest_request <= MOST_CELLS, "a file with byte % damaged allocated % bytes", index, largest_request);
        reset_temporary_storage();
        forget_messages();
    }
    print("% changed bits refused, % still a model\n", refused, accepted);
}

check_limit_of_memory :: () {
    ROOM_FOR_ALIGNMENT :: 256;
    before := live_allocations;
    room := 0;
    limited := true;
    while limited {
        requested_before := requested_bytes;
        model, error := model_from(sample(), room);
        require(requested_bytes - requested_before <= room + ROOM_FOR_ALIGNMENT, "% bytes allowed, % requested", room, requested_bytes - requested_before);
        require(!error || contains(error, "1 GiB"), "% bytes give the error \"%\"", room, error);
        if !error free_model(model);
        require(live_allocations == before, "% bytes leave % allocations", room, live_allocations - before);
        limited = !!error;
        room += 4;
        reset_temporary_storage();
    }
}

write_samples :: (folder: string) {
    write :: (folder: string, name: string, bytes: [] u8) {
        ok, error := save_file_data(tprint("%/%.vox", folder, name), bytes);
        require(ok, "%", error);
    }
    write(folder, "two-voxels", sample());
    write(folder, "usual-colors", vox(200, size_part(3, 17, 40), voxels_part(.{0, 0, 0, 1}, .{2, 16, 39, 216}, .{1, 3, 20, 80})));
    write(folder, "two-models", vox(150, size_part(2, 2, 2), voxels_part(.{0, 0, 0, 1}), size_part(20, 9, 3), voxels_part(.{17, 5, 2, 7}), colors_part()));
    write(folder, "16384-voxels", vox(150, size_part(256, 256, 256), voxels_part(..apart(16384)), colors_part()));
    write(folder, "last-side", joined(last_side()));
}

main :: () {
    heap := context.default_allocator;
    counting = .{count_allocations, *heap};
    context.allocator = temp;
    forget_messages();
    set_trace_log_callback(keep_message);
    args := get_command_line_arguments();
    if args.count > 1 {
        write_samples(args[1]);
        return;
    }

    check_two_voxels();
    check_size_of_the_model();
    check_colors();
    check_several_models();
    check_left_out_voxels();
    check_large_models();
    check_damaged_numbers();
    check_cut_files();
    check_changed_bits();
    check_limit_of_memory();
    require(!live_allocations, "% allocations are left", live_allocations);
    print("PASS VOX models\n");
}
