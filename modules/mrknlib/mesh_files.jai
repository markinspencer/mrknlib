export_mesh :: (mesh: Mesh, file_name: string) -> bool, string {
    error := export_error(mesh);
    if !error && !is_file_extension(file_name, ".obj") error = "export_mesh() writes files that end with .obj.";
    if !error && !(are_finite(mesh.vertices) && are_finite(mesh.texcoords) && are_finite(mesh.normals)) error = "An OBJ file needs finite numbers.";
    if error return false, reported(tprint("Could not export %. %", file_name, error));

    source: String_Builder;
    print_to_builder(*source, "# Mesh exported by mrknlib\n# Vertex Count:   %\n# Triangle Count: %\n\ng mesh\n",
                     formatInt(mesh.vertex_count), formatInt(mesh.triangle_count));
    append_vectors(*source, "v", mesh.vertices);
    for 0..mesh.texcoords.count / 2 - 1 {
        from_bottom := cast(float32) (1 - cast(float64) mesh.texcoords[2 * it + 1]);
        append(*source, "vt");
        append_number(*source, mesh.texcoords[2 * it]);
        append_number(*source, from_bottom);
        append(*source, "\n");
    }
    append_vectors(*source, "vn", mesh.normals);
    for 0..3 * mesh.triangle_count - 1 {
        append(*source, ifx it % 3 == 0 then "f " else " ");
        number := formatInt(1 + ifx mesh.indices.count then mesh.indices[it] else it);
        if mesh.texcoords.count && mesh.normals.count print_to_builder(*source, "%1/%1/%1", number);
        else if mesh.texcoords.count print_to_builder(*source, "%1/%1", number);
        else if mesh.normals.count print_to_builder(*source, "%1//%1", number);
        else print_to_builder(*source, "%", number);
        if it % 3 == 2 append(*source, "\n");
    }
    written:, error = save_built_text(file_name, *source);
    return written, error;
}

export_mesh_as_code :: (mesh: Mesh, file_name: string) -> bool, string {
    error := export_error(mesh);
    if error return false, reported(tprint("Could not export %. %", file_name, error));

    source: String_Builder;
    print_to_builder(*source, "% :: Library.Mesh.{vertex_count = %, triangle_count = %, bone_count = %", constant_name(file_name, "_MESH"),
                     formatInt(mesh.vertex_count), formatInt(mesh.triangle_count), formatInt(mesh.bone_count));
    append_numbers(*source, "vertices", mesh.vertices);
    append_numbers(*source, "texcoords", mesh.texcoords);
    append_numbers(*source, "texcoords2", mesh.texcoords2);
    append_numbers(*source, "normals", mesh.normals);
    append_numbers(*source, "tangents", mesh.tangents);
    append_numbers(*source, "colors", mesh.colors);
    append_numbers(*source, "indices", mesh.indices);
    append_numbers(*source, "bone_indices", mesh.bone_indices);
    append_numbers(*source, "bone_weights", mesh.bone_weights);
    append(*source, "};\n\n#scope_file\n\nLibrary :: #import \"mrknlib\";\n");
    written:, error = save_built_text(file_name, *source);
    return written, error;
}

#scope_file

#import "Basic";
Math :: #import "Math";

NUMBERS_PER_LINE :: 12;

export_error :: (mesh: Mesh) -> string {
    if is_unloaded(mesh) return MESH_UNLOADED;
    at_rest := mesh;
    at_rest.anim_vertices, at_rest.anim_normals = .[], .[];
    return error_of_arrays(at_rest);
}

are_finite :: (numbers: [] float32) -> bool {
    for numbers if !Math.is_finite(it) return false;
    return true;
}

append_number :: (source: *String_Builder, number: float32) {
    print_to_builder(source, " %", formatFloat(number, mode = .SHORTEST));
}

append_vectors :: (source: *String_Builder, name: string, numbers: [] float32) {
    for 0..numbers.count / 3 - 1 {
        append(source, name);
        append_number(source, numbers[3 * it]);
        append_number(source, numbers[3 * it + 1]);
        append_number(source, numbers[3 * it + 2]);
        append(source, "\n");
    }
}

append_numbers :: (source: *String_Builder, name: string, numbers: [] $T) {
    if !numbers.count return;
    print_to_builder(source, ",\n    % = .[", name);
    for * numbers {
        append(source, ifx it_index % NUMBERS_PER_LINE == 0 then "\n        " else " ");
        #if T == float32 print_to_builder(source, "0h%,", formatInt((cast(*u32) it).*, base = 16, minimum_digits = 8));
        else print_to_builder(source, "%,", formatInt(it.*));
    }
    append(source, "\n    ]");
}

save_built_text :: (file_name: string, source: *String_Builder) -> bool, string {
    text := builder_to_string(source);
    defer free(text);
    written, error := save_file_text(file_name, text);
    return written, error;
}
