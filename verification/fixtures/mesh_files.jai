#import "Basic"()(MEMORY_DEBUGGER = true);
#import "File";
#import "File_Utilities";
#import "Math";
#import "String";
Library :: #import "mrknlib";

SMALLEST :: #run bits(0x0000_0001);
LARGEST :: #run bits(0x7f7f_ffff);
BELOW_ZERO :: #run bits(0x8000_0000);
THIRD :: #run bits(0x3eaa_aaab);

EVERY_ARRAY :: Library.Mesh.{
    vertex_count = 3,
    triangle_count = 2,
    bone_count = 7,
    vertices = .[0, 1.5, THIRD, SMALLEST, LARGEST, BELOW_ZERO, -0.1, 1.0e-7, 16777215],
    texcoords = .[0, 1, THIRD, 0.1, -2.5, 3],
    texcoords2 = .[0.7, 0.2, 0.3, 0.4, 0.5, 0.6],
    normals = .[0, 0, 1, THIRD, THIRD, THIRD, 0, -1, 0],
    tangents = .[1, 0, 0, 1, 0, 1, 0, -1, THIRD, 0, 0, 1],
    colors = .[255, 0, 1, 2, 3, 4, 5, 6, 7, 8, 9, 10],
    indices = .[0, 1, 2, 2, 1, 0],
    bone_indices = .[0, 1, 2, 3, 4, 5, 6, 0, 1, 2, 3, 255],
    bone_weights = .[1, 0, 0, 0, 0.5, 0.5, 0, 0, THIRD, THIRD, THIRD, 0]
};

SQUARE :: Library.Mesh.{
    vertex_count = 4,
    triangle_count = 2,
    vertices = .[0, 0, 0, 1, 0, 0, 1, 1, 0, 0, 1, 0],
    texcoords = .[0, 1, 1, 1, 1, 0.25, 0, 0],
    normals = .[0, 0, 1, 0, 0, 1, 0, 0, 1, 0, 0, 1],
    indices = .[0, 1, 2, 0, 2, 3]
};

bits :: (pattern: u32) -> float32 {
    return (cast(*float32) *pattern).*;
}

pattern_of :: (number: float32) -> u32 {
    return (cast(*u32) *number).*;
}

require :: (condition: bool, format: string, args: ..Any) {
    if condition return;
    print("FAIL %\n", tprint(format, ..args));
    exit(1);
}

Saved :: struct {
    path: string;
    source: string;
    accepts := true;
}

save :: (path: string, text: string, user_data: *void) -> bool {
    saved := cast(*Saved) user_data;
    if !saved.accepts return false;
    saved.path = copy_string(path);
    saved.source = copy_string(text);
    return true;
}

exported_source :: () -> string {
    saved: Saved;
    Library.set_save_file_text_callback(save, *saved);
    defer Library.set_save_file_text_callback(null);
    Library.export_mesh_as_code(EVERY_ARRAY, "art/all arrays.jai");
    return saved.source;
}

same :: (a: [] $T, b: [] T) -> bool {
    return a.count == b.count && memcmp(a.data, b.data, a.count * size_of(T)) == 0;
}

check_compiled_mesh :: () {
    mesh: Library.Mesh = ALL_ARRAYS_MESH;
    require(mesh.vertex_count == 3 && mesh.triangle_count == 2 && mesh.bone_count == 7, "the compiled mesh has the counts % % %", mesh.vertex_count, mesh.triangle_count, mesh.bone_count);
    require(same(mesh.vertices, EVERY_ARRAY.vertices), "the compiled positions are %", mesh.vertices);
    require(same(mesh.texcoords, EVERY_ARRAY.texcoords), "the compiled texture coordinates are %", mesh.texcoords);
    require(same(mesh.texcoords2, EVERY_ARRAY.texcoords2), "the second compiled texture coordinates are %", mesh.texcoords2);
    require(same(mesh.normals, EVERY_ARRAY.normals), "the compiled normals are %", mesh.normals);
    require(same(mesh.tangents, EVERY_ARRAY.tangents), "the compiled tangents are %", mesh.tangents);
    require(same(mesh.colors, EVERY_ARRAY.colors), "the compiled colors are %", mesh.colors);
    require(same(mesh.indices, EVERY_ARRAY.indices), "the compiled indices are %", mesh.indices);
    require(same(mesh.bone_indices, EVERY_ARRAY.bone_indices), "the compiled bone numbers are %", mesh.bone_indices);
    require(same(mesh.bone_weights, EVERY_ARRAY.bone_weights), "the compiled bone weights are %", mesh.bone_weights);
    print("Compiled mesh\n");
}

text_of :: (mesh: Library.Mesh, file_name: string) -> string {
    saved: Saved;
    Library.set_save_file_text_callback(save, *saved);
    defer Library.set_save_file_text_callback(null);
    ok, error := Library.export_mesh(mesh, file_name);
    require(ok && !error && saved.path == file_name, "% failed: %", file_name, error);
    return saved.source;
}

faces_of :: (mesh: Library.Mesh) -> string {
    text := text_of(mesh, "square.OBJ");
    return slice(text, find_index_from_left(text, "f "), text.count);
}

check_faces :: () {
    square := SQUARE;
    require(faces_of(square) == "f 1/1/1 2/2/2 3/3/3\nf 1/1/1 3/3/3 4/4/4\n", "every array gave the faces %", faces_of(square));
    square.texcoords = .[];
    require(faces_of(square) == "f 1//1 2//2 3//3\nf 1//1 3//3 4//4\n", "no texture coordinates gave the faces %", faces_of(square));
    square.normals = .[];
    require(faces_of(square) == "f 1 2 3\nf 1 3 4\n", "only positions gave the faces %", faces_of(square));
    square.texcoords = SQUARE.texcoords;
    require(faces_of(square) == "f 1/1 2/2 3/3\nf 1/1 3/3 4/4\n", "no normals gave the faces %", faces_of(square));

    loose := Library.Mesh.{vertex_count = 6, triangle_count = 2, vertices = .[0, 0, 0, 1, 0, 0, 1, 1, 0, 0, 0, 0, 1, 1, 0, 0, 1, 0]};
    require(faces_of(loose) == "f 1 2 3\nf 4 5 6\n", "a mesh without indices gave the faces %", faces_of(loose));
    print("Faces\n");
}

check_numbers :: () {
    mesh := Library.Mesh.{vertex_count = 3, triangle_count = 1, vertices = EVERY_ARRAY.vertices, texcoords = .[0, 0, 1, 0.25, -2.5, 3]};
    lines := split(text_of(mesh, "numbers.obj"), "\n",, temp);
    count: int;
    for lines {
        if !begins_with(it, "v ") continue;
        words := split(slice(it, 2, it.count - 2), " ",, temp);
        require(words.count == 3, "the line '%' has % numbers", it, words.count);
        for word, axis: words {
            value, valid := string_to_float64(word);
            number := cast(float32) value;
            require(valid && pattern_of(number) == pattern_of(mesh.vertices[3 * count + axis]), "position % is '%'", 3 * count + axis, word);
        }
        count += 1;
    }
    require(count == 3, "the file has % positions", count);
    pictures: [..] string;
    for lines if begins_with(it, "vt ") array_add(*pictures, it);
    require(join(..pictures, ", ") == "vt 0 1, vt 1 0.75, vt -2.5 -2", "the texture coordinates are %", pictures);
    print("Numbers\n");
}

expect_loaded :: (name: string, mesh: Library.Mesh, file_name: string) {
    ok, error := Library.export_mesh(mesh, file_name);
    require(ok && !error, "%: %", name, error);
    file: Library.Obj_File;
    defer Library.close_obj(*file);
    bytes:, error = Library.load_file_data(file_name);
    require(!error, "%: %", name, error);
    defer array_free(bytes);
    error = Library.open_obj(*file, bytes, file_name);
    require(!error, "%: %", name, error);
    model:, error = Library.obj_model(*file);
    require(!error && model.meshes.count == 1, "% has % meshes. %", name, model.meshes.count, error);
    loaded := model.meshes[0];
    require(loaded.triangle_count == mesh.triangle_count, "% has % triangles", name, loaded.triangle_count);

    corner :: (mesh: Library.Mesh, number: int) -> int {
        return ifx mesh.indices.count then cast(int) mesh.indices[number] else number;
    }
    for 0..3 * mesh.triangle_count - 1 {
        before, after := corner(mesh, it), corner(loaded, it);
        for 0..2 {
            require(mesh.vertices[3 * before + it] == loaded.vertices[3 * after + it], "% has another position", name);
            if mesh.normals.count require(mesh.normals[3 * before + it] == loaded.normals[3 * after + it], "% has another normal", name);
        }
        if mesh.texcoords.count for 0..1 {
            difference := abs(mesh.texcoords[2 * before + it] - loaded.texcoords[2 * after + it]);
            require(difference < 1.0e-7, "% has other texture coordinates", name);
        }
    }
}

check_loaded_again :: (directory: string) {
    file_name := tprint("%/square.obj", directory);
    expect_loaded("a square", SQUARE, file_name);
    square := SQUARE;
    square.normals = .[];
    expect_loaded("a square without normals", square, file_name);
    square.texcoords = .[];
    expect_loaded("a square with positions only", square, file_name);
    print("Loaded again\n");
}

refuse_both :: (mesh: Library.Mesh, reason: string) {
    saved: Saved;
    Library.set_save_file_text_callback(save, *saved);
    defer Library.set_save_file_text_callback(null);
    ok, error := Library.export_mesh(mesh, "bad.obj");
    require(!ok && error == tprint("Could not export bad.obj. %", reason), "export_mesh gave %, '%'", ok, error);
    ok, error = Library.export_mesh_as_code(mesh, "bad.jai");
    require(!ok && error == tprint("Could not export bad.jai. %", reason), "export_mesh_as_code gave %, '%'", ok, error);
    require(!saved.source, "a refused mesh wrote a file");
}

check_refused_meshes :: () {
    refuse_both(.{}, "Mesh.vertex_count must be between 1 and 16,777,216.");
    refuse_both(.{vertex_count = 3, triangle_count = 1}, "Mesh.vertices needs 3 numbers for each vertex of Mesh.vertex_count.");
    square := SQUARE;
    square.texcoords.count -= 1;
    refuse_both(square, "Mesh.texcoords needs 2 numbers for each vertex of Mesh.vertex_count.");
    square = SQUARE;
    square.normals.count -= 3;
    refuse_both(square, "Mesh.normals needs 3 numbers for each vertex of Mesh.vertex_count.");
    square = SQUARE;
    square.indices = .[0, 1, 2, 0, 2, 4];
    refuse_both(square, "A mesh index points past the last vertex.");
    square = SQUARE;
    square.indices = .[];
    refuse_both(square, "A mesh without indices needs three vertices for each triangle of Mesh.triangle_count.");
    square = SQUARE;
    square.vertices = .[0, 0, 0, 1, 0, 0, 1, 1, 0, 0, FLOAT32_INFINITY, 0];
    refuse_both(square, "Mesh positions and texture coordinates must be finite.");

    square = SQUARE;
    square.normals = .[0, 0, 1, 0, 0, 1, 0, 0, 1, 0, 0, FLOAT32_NAN];
    ok, error := Library.export_mesh(square, "bad.obj");
    require(!ok && error == "Could not export bad.obj. An OBJ file needs finite numbers.", "a broken normal gave %, '%'", ok, error);
    print("Refused meshes\n");
}

check_refused_files :: (directory: string) {
    old := tprint("%/old.obj", directory);
    require(write_entire_file(old, "old"), "could not write %", old);
    ok, error := Library.export_mesh(.{}, old);
    require(!ok && read_entire_file(old) == "old", "a refused mesh changed the old file");
    for string.["mesh.gltf", "mesh", "", "mesh.obj.txt"] {
        path := ifx it then tprint("%/%", directory, it) else "";
        ok, error = Library.export_mesh(SQUARE, path);
        require(!ok && error == tprint("Could not export %. export_mesh() writes files that end with .obj.", path), "'%' gave %, '%'", it, ok, error);
        require(!it || !file_exists(path), "'%' was written", it);
    }
    missing := tprint("%/no such folder/mesh.obj", directory);
    ok, error = Library.export_mesh(SQUARE, missing);
    require(!ok && contains(error, missing), "a missing folder gave %, '%'", ok, error);
    missing = tprint("%/no such folder/mesh.jai", directory);
    ok, error = Library.export_mesh_as_code(SQUARE, missing);
    require(!ok && contains(error, missing), "a missing folder gave %, '%'", ok, error);
    print("Refused files\n");
}

check_released_memory :: (directory: string) {
    exports :: (directory: string) {
        auto_release_temp();
        Library.export_mesh(SQUARE, tprint("%/again.obj", directory));
        Library.export_mesh_as_code(EVERY_ARRAY, tprint("%/again.jai", directory));
        Library.export_mesh(.{}, tprint("%/again.obj", directory));
    }
    exports(directory);
    allocations_before_this_call_will_not_be_considered_leaks();
    exports(directory);
    report := make_leak_report();
    defer deinit(*report);
    for report.sorted_summaries require(false, "% arrays with % bytes were never released", it.count, it.bytes);
    print("Released memory\n");
}

main :: () {
    args := get_command_line_arguments();
    require(args.count == 2, "usage: mesh_files.exe OUTPUT_DIRECTORY");
    Library.set_trace_log_level(.NONE);
    check_compiled_mesh();
    check_faces();
    check_numbers();
    check_loaded_again(args[1]);
    check_refused_meshes();
    check_refused_files(args[1]);
    check_released_memory(args[1]);
    print("PASS mesh files\n");
}

#insert #run exported_source();
