#scope_module

load_obj_model :: (file_name: string) -> Model, error: string {
    push_allocator(context.default_allocator);
    bytes, unreadable := read_file_data(file_name);
    if unreadable return .{}, unreadable;
    defer array_free(bytes);

    file: Obj_File;
    defer close_obj(*file);
    model: Model;
    error := open_obj(*file, bytes, file_name);
    if !error model, error = obj_model(*file);
    if !error error = adopt_model(*model);
    if error return .{}, tprint("Could not load %. %", file_name, error);
    show_pictures(*file, model.materials);
    return model, "";
}

load_mtl_materials :: (file_name: string) -> [] Material, error: string {
    caller := context.allocator;
    push_allocator(context.default_allocator);
    bytes, unreadable := read_file_data(file_name);
    if unreadable return .[], unreadable;
    defer array_free(bytes);

    file := Obj_File.{name = file_name};
    defer close_obj(*file);
    error := spend(*file.allowance, bytes.count);
    if !error error = read_materials(*file, cast(string) bytes);
    if !error && !file.materials.count error = "It has no materials.";
    if error return .[], tprint("Could not load %. %", file_name, error);
    materials := make_materials(file.materials);
    defer array_free(materials);
    show_pictures(*file, materials);
    return array_copy(materials,, allocator = caller), "";
}

OBJ_PICTURE_MAPS :: MaterialMapIndex.[.DIFFUSE, .SPECULAR, .NORMAL, .HEIGHT];

Obj_File :: struct {
    name: string;
    text: string;
    positions: [] Vector3;
    texcoords: [] Vector2;
    normals: [] Vector3;
    corners: [] Obj_Corner;
    parts: [] Obj_Part;
    part_count: s64;
    materials: [..] Obj_Material;
    material_numbers: Table(string, s64);
    libraries: [..] Obj_Library;
    failed_pictures: Table(string, string);
    allowance: Allowance;
}

Obj_Corner :: struct {
    position, texcoord, normal: s32;
}

Obj_Part :: struct {
    first_corner, corner_count: s64;
    material: s64;
}

Obj_Material :: struct {
    name: string;
    diffuse, specular, emission: Vector3;
    shininess: float32 = 1;
    pictures: [OBJ_PICTURE_MAPS.count] string;
}

Obj_Library :: struct {
    name: string;
    bytes: [] u8;
}

open_obj :: (file: *Obj_File, bytes: [] u8, file_name: string) -> error: string {
    file.name = file_name;
    file.text = without_byte_order_mark(cast(string) bytes);

    counts, error := count_records(file);
    if !error && !counts.corners error = "It has no faces.";
    if !error file.positions, error = allocate_values(*file.allowance, counts.positions, Vector3);
    if !error file.texcoords, error = allocate_values(*file.allowance, counts.texcoords, Vector2);
    if !error file.normals, error = allocate_values(*file.allowance, counts.normals, Vector3);
    if !error file.corners, error = allocate_values(*file.allowance, counts.corners, Obj_Corner);
    if !error file.parts, error = allocate_values(*file.allowance, counts.changes + 1, Obj_Part);
    if !error error = read_records(file);
    return error;
}

close_obj :: (file: *Obj_File) {
    array_free(file.positions);
    array_free(file.texcoords);
    array_free(file.normals);
    array_free(file.corners);
    array_free(file.parts);
    array_free(file.materials);
    table_reset(*file.material_numbers);
    table_reset(*file.failed_pictures);
    for file.libraries array_free(it.bytes);
    array_free(file.libraries);
    file.* = .{};
}

obj_model :: (file: *Obj_File) -> Model, error: string {
    model: Model;
    error: string;
    model.meshes, error = allocate_values(*file.allowance, file.part_count, Mesh);
    for * model.meshes it.* = .{};
    if !error model.mesh_material, error = allocate_values(*file.allowance, file.part_count, s64);
    for * model.meshes {
        if error break;
        part := file.parts[it_index];
        model.mesh_material[it_index] = part.material;
        error = fill_mesh(file, part, it);
    }
    if error {
        for * model.meshes free_mesh_arrays(it);
        array_free(model.meshes);
        array_free(model.mesh_material);
        return .{}, error;
    }
    model.materials = make_materials(file.materials);
    return model, "";
}

obj_image :: (file: *Obj_File, name: string) -> Image, error: string {
    failed, reason := table_find(*file.failed_pictures, name);
    if failed return .{}, reason;
    image: Image;
    error := spend_on_pictures(*file.allowance, TEXTURE_BYTES);
    if !error image, error = picture_beside(*file.allowance, file.name, existing_spelling(file, name));
    if error table_add(*file.failed_pictures, name, error);
    return image, error;
}

#scope_file

#import "Basic";
#import "Hash_Table";
Math :: #import "Math";
String :: #import "String";

NONE :: -1;
MOST_LIBRARIES :: 256;
MOST_SPELLINGS :: 64;
NAME_BYTES :: 128;

Reader :: struct {
    rest: string;
    line: s64 = 1;
}

is_blank :: (byte: u8) -> bool {
    return byte == #char " " || byte == #char "\t";
}

line_end :: (text: string, at := 0) -> length: s64 {
    if at >= text.count return 0;
    if text[at] == #char "\n" return 1;
    if text[at] != #char "\r" return 0;
    return ifx at + 1 < text.count && text[at + 1] == #char "\n" then 2 else 1;
}

continuation :: (text: string, at := 0) -> length: s64 {
    if text[at] != #char "\\" return 0;
    end := line_end(text, at + 1);
    return ifx end then end + 1 else 0;
}

ends_word :: (text: string, at: s64) -> bool {
    return is_blank(text[at]) || line_end(text, at) || continuation(text, at);
}

next_word :: (reader: *Reader) -> string {
    while reader.rest {
        joined := continuation(reader.rest);
        if joined reader.line += 1;
        else if is_blank(reader.rest[0]) joined = 1;
        else break;
        advance(*reader.rest, joined);
    }
    if reader.rest && reader.rest[0] == #char "#" return "";
    word := reader.rest;
    word.count = 0;
    for byte: reader.rest {
        if (byte <= #char " " || byte == #char "\\") && ends_word(reader.rest, it_index) break;
        word.count += 1;
    }
    advance(*reader.rest, word.count);
    return word;
}

starts_comment :: (text: string, at: s64) -> bool {
    return text[at] == #char "#" && (at == 0 || is_blank(text[at - 1]));
}

rest_of_one_line :: (reader: *Reader) -> string, continues: bool {
    line := reader.rest;
    for byte: reader.rest if byte == #char "\n" || byte == #char "\r" {
        line.count = it_index;
        break;
    }
    advance(*reader.rest, line.count);
    if !reader.rest || !line || line[line.count - 1] != #char "\\" return line, false;
    for 0..line.count - 1 if starts_comment(line, it) return line, false;
    line.count -= 1;
    return line, true;
}

end_line :: (reader: *Reader) {
    advance(*reader.rest, line_end(reader.rest));
    reader.line += 1;
}

next_line :: (reader: *Reader) {
    continues := true;
    while continues {
        _, continues = rest_of_one_line(reader);
        end_line(reader);
    }
}

rest_of_line :: (reader: *Reader) -> string {
    part, continues := rest_of_one_line(reader);
    part = String.trim(part, " \t");
    if !continues return part;

    push_allocator(temp);
    joined: String_Builder;
    append(*joined, part);
    while continues {
        end_line(reader);
        part, continues = rest_of_one_line(reader);
        part = String.trim(part, " \t");
        if part && builder_string_length(*joined) append(*joined, " ");
        append(*joined, part);
    }
    return builder_to_string(*joined);
}

spellings :: (name: string, cuts: *[MOST_SPELLINGS] string) -> shortest_first: [] string {
    first := MOST_SPELLINGS - 1;
    cuts.*[first] = name;
    for < 1..name.count - 1 if starts_comment(name, it) {
        if !first break;
        first -= 1;
        cuts.*[first] = String.trim(String.slice(name, 0, it), " \t");
    }
    return array_view(cuts.*, first, MOST_SPELLINGS - first);
}

existing_spelling :: (file: *Obj_File, name: string) -> string {
    cuts: [MOST_SPELLINGS] string = ---;
    names := spellings(name, *cuts);
    if names.count > 1 for < names if is_file_beside(file.name, it) return it;
    return name;
}

at_line :: (reader: Reader, error: string) -> string {
    if !error return "";
    return tprint("Line %: %", reader.line, error);
}

shown :: (word: string) -> string {
    MOST_BYTES :: 64;
    return ifx word.count > MOST_BYTES then tprint("%...", String.slice(word, 0, MOST_BYTES)) else word;
}

to_number :: (word: string) -> value: float32, valid: bool {
    LONGEST_NUMBER :: 64;
    if !word || word.count > LONGEST_NUMBER return 0, false;
    value, valid, tail := string_to_float64(word);
    number := cast(float32) value;
    return number, valid && !tail && Math.is_finite(number);
}

read_numbers :: (reader: *Reader, values: [] float32) -> read: s64, error: string {
    for * values {
        word := next_word(reader);
        if !word return it_index, "";
        valid: bool;
        it.*, valid = to_number(word);
        if !valid return it_index, tprint("\"%\" is not a finite number.", shown(word));
    }
    return values.count, "";
}

read_vector :: (reader: *Reader, name: string) -> Vector3, error: string {
    value: Vector3;
    read, error := read_numbers(reader, value.component);
    if !error && read < 3 error = tprint("% needs three numbers.", name);
    return value, error;
}

Counts :: struct {
    positions, texcoords, normals: s64;
    corners: s64;
    changes: s64;
}

count_records :: (file: *Obj_File) -> Counts, error: string {
    counts: Counts;
    reader := Reader.{rest = file.text};
    while reader.rest {
        if next_word(*reader) == {
            case "v";  counts.positions += 1;
            case "vt"; counts.texcoords += 1;
            case "vn"; counts.normals += 1;
            case "o";      #through;
            case "g";      #through;
            case "usemtl"; counts.changes += 1;
            case "mtllib";
                error := add_libraries(file, rest_of_line(*reader));
                if error return counts, at_line(reader, error);
            case "f";
                corners := 0;
                while next_word(*reader) corners += 1;
                if corners < 3 return counts, at_line(reader, "A face needs at least three corners.");
                counts.corners += 3 * (corners - 2);
        }
        next_line(*reader);
    }
    return counts, "";
}

read_records :: (file: *Obj_File) -> error: string {
    seen: Counts;
    material := NONE;
    starts_part := true;
    unnamed := add_names_before_comments(file);
    if unnamed return unnamed;
    reader := Reader.{rest = file.text};
    while reader.rest {
        error: string;
        if next_word(*reader) == {
            case "v";
                file.positions[seen.positions], error = read_vector(*reader, "A position");
                seen.positions += 1;
            case "vn";
                file.normals[seen.normals], error = read_vector(*reader, "A normal");
                seen.normals += 1;
            case "vt";
                uv: Vector2;
                read:, error = read_numbers(*reader, uv.component);
                if !error && !read error = "A texture coordinate needs a number.";
                file.texcoords[seen.texcoords] = .{uv.x, 1 - uv.y};
                seen.texcoords += 1;
            case "o"; #through;
            case "g"; starts_part = true;
            case "usemtl";
                material, error = find_material(file, reader.line, rest_of_line(*reader));
            case "f";
                number := max(material, 0);
                if starts_part || file.parts[file.part_count - 1].material != number {
                    file.parts[file.part_count] = .{first_corner = seen.corners, material = number};
                    file.part_count += 1;
                    starts_part = false;
                }
                before := seen.corners;
                error = read_face(file, *reader, *seen);
                file.parts[file.part_count - 1].corner_count += seen.corners - before;
        }
        if error return at_line(reader, error);
        next_line(*reader);
    }
    return "";
}

read_face :: (file: *Obj_File, reader: *Reader, seen: *Counts) -> error: string {
    first, last: Obj_Corner;
    for read: 0..S64_MAX {
        word := next_word(reader);
        if !word break;
        corner, error := read_corner(file, word, seen);
        if error return error;
        if read == 0 first = corner;
        if read >= 2 {
            triangle := *file.corners[seen.corners];
            triangle[0], triangle[1], triangle[2] = first, last, corner;
            seen.corners += 3;
        }
        last = corner;
    }
    return "";
}

read_corner :: (file: *Obj_File, word: string, seen: Counts) -> Obj_Corner, error: string {
    _, position, others := String.split_from_left(word, #char "/");
    _, texcoord, normal := String.split_from_left(others, #char "/");
    corner := Obj_Corner.{texcoord = NONE, normal = NONE};
    error: string;
    corner.position, error = find_value(position, "position", file.positions.count, seen.positions);
    if !error && texcoord corner.texcoord, error = find_value(texcoord, "texture coordinate", file.texcoords.count, seen.texcoords);
    if !error && normal corner.normal, error = find_value(normal, "normal", file.normals.count, seen.normals);
    return corner, error;
}

find_value :: (text: string, name: string, count: s64, seen: s64) -> s32, error: string {
    number, valid, tail := string_to_int(text, 10, s64);
    if !valid || tail return 0, tprint("\"%\" is not the number of a %.", shown(text), name);
    index := ifx number < 0 then seen + number else number - 1;
    if index < 0 || index >= count return 0, tprint("A corner uses the % %, but there are only %.", name, number, ifx number < 0 then seen else count);
    return cast(s32) index, "";
}

find_material :: (file: *Obj_File, line: s64, name: string) -> number: s64, error: string {
    if !name return NONE, "";
    cuts: [MOST_SPELLINGS] string = ---;
    for < spellings(name, *cuts) {
        known, number := table_find(*file.material_numbers, it);
        if known return number, "";
    }
    error := spend(*file.allowance, NAME_BYTES);
    if error return NONE, error;
    table_add(*file.material_numbers, name, NONE);
    place := tprint(" in its % material files", file.libraries.count);
    if file.libraries.count == 1 place = tprint(" in \"%\"", file.libraries[0].name);
    if file.libraries.count == 0 place = ", because the file names no material file";
    logging.warn("%: Line %: There is no material \"%\"%. These faces get the first material.", file.name, line, name, place);
    return NONE, "";
}

add_names_before_comments :: (file: *Obj_File) -> error: string {
    cuts: [MOST_SPELLINGS] string = ---;
    for material, number: file.materials for name: spellings(material.name, *cuts) {
        if table_contains(*file.material_numbers, name) continue;
        error := spend(*file.allowance, NAME_BYTES);
        if error return error;
        table_add(*file.material_numbers, name, number);
    }
    return "";
}

add_libraries :: (file: *Obj_File, names: string) -> error: string {
    cuts: [MOST_SPELLINGS] string = ---;
    for < spellings(names, *cuts) if is_library(file, it) return add_library(file, it);

    if !lists_a_library(file, names) return add_library(file, names);
    words := Reader.{rest = names};
    while true {
        name := next_word(*words);
        if !name return "";
        error := add_library(file, name);
        if error return error;
    }
    return "";
}

lists_a_library :: (file: *Obj_File, names: string) -> bool {
    words := Reader.{rest = names};
    for 1..MOST_LIBRARIES {
        name := next_word(*words);
        if !name return false;
        if is_library(file, name) return true;
    }
    return false;
}

is_library :: (file: *Obj_File, name: string) -> bool {
    for file.libraries if it.name == name return true;
    return is_file_beside(file.name, name);
}

add_library :: (file: *Obj_File, name: string) -> error: string {
    for file.libraries if it.name == name return "";
    if file.libraries.count == MOST_LIBRARIES return "It names more than 256 material files.";
    library := array_add(*file.libraries);
    library.* = .{name = name};
    bytes_left := file.allowance.bytes;

    path, unusable := path_beside(file.name, name);
    before_reading := file.allowance;
    if !unusable unusable = spend_on_text(*before_reading, size_on_disk(path));
    if !unusable library.bytes, unusable = read_file_data(path);
    if !unusable unusable = spend_on_text(*file.allowance, library.bytes.count);
    if !unusable unusable = read_materials(file, cast(string) library.bytes);
    if unusable {
        logging.warn("%: The materials of \"%\" are left out. %", file.name, name, unusable);
        array_free(library.bytes);
        library.bytes = .[];
        file.allowance.bytes = bytes_left;
    }
    return "";
}

spend_on_text :: (allowance: *Allowance, bytes: s64) -> error: string {
    refused := spend_steps(allowance, bytes);
    return ifx refused then refused else spend(allowance, bytes);
}

read_materials :: (file: *Obj_File, text: string) -> error: string {
    known := file.materials.count;
    reader := Reader.{rest = without_byte_order_mark(text)};
    while reader.rest {
        error := read_material_record(file, *reader, known);
        if error {
            file.materials.count = known;
            return at_line(reader, error);
        }
        next_line(*reader);
    }
    for number: known..file.materials.count - 1 {
        name := file.materials[number].name;
        if !table_contains(*file.material_numbers, name) table_add(*file.material_numbers, name, number);
    }
    return "";
}

without_byte_order_mark :: (text: string) -> string {
    BYTE_ORDER_MARK :: "\uFEFF";
    rest := text;
    if String.begins_with(rest, BYTE_ORDER_MARK) advance(*rest, BYTE_ORDER_MARK.count);
    return rest;
}

read_material_record :: (file: *Obj_File, reader: *Reader, known: s64) -> error: string {
    is :: String.equal_nocase;
    key := next_word(reader);
    if is(key, "newmtl") {
        error := spend(*file.allowance, size_of(Obj_Material) + MATERIAL_BYTES + NAME_BYTES);
        if !error array_add(*file.materials, .{name = rest_of_line(reader)});
        return error;
    }
    if file.materials.count == known return "";
    material := *file.materials[file.materials.count - 1];
    error: string;
    if      is(key, "Kd") material.diffuse, error = read_color(reader);
    else if is(key, "Ks") material.specular, error = read_color(reader);
    else if is(key, "Ke") material.emission, error = read_color(reader);
    else if is(key, "Ns") _, error = read_numbers(reader, .{1, *material.shininess});
    else if is(key, "map_Kd") material.pictures[0] = picture_name(reader);
    else if is(key, "map_Ks") material.pictures[1] = picture_name(reader);
    else if is(key, "map_bump") || is(key, "bump") material.pictures[2] = picture_name(reader);
    else if is(key, "disp") material.pictures[3] = picture_name(reader);
    return error;
}

read_color :: (reader: *Reader) -> Vector3, error: string {
    color: Vector3;
    read, error := read_numbers(reader, color.component);
    if error return color, error;
    if read == 1 return .{color.x, color.x, color.x}, "";
    if read < 3 return color, "A color needs one or three numbers.";
    return color, "";
}

picture_name :: (reader: *Reader) -> string {
    Option :: struct { name: string; numbers: s64; words: s64; }
    OPTIONS :: Option.[
        .{"-o", 3, 0}, .{"-s", 3, 0}, .{"-t", 3, 0}, .{"-mm", 2, 0},
        .{"-bm", 1, 0}, .{"-boost", 1, 0}, .{"-texres", 1, 0},
        .{"-blendu", 0, 1}, .{"-blendv", 0, 1}, .{"-clamp", 0, 1},
        .{"-cc", 0, 1}, .{"-imfchan", 0, 1}, .{"-type", 0, 1},
    ];
    while true {
        before := reader.*;
        word := next_word(reader);
        option: Option;
        for OPTIONS if String.equal_nocase(it.name, word) option = it;
        if !option.name {
            reader.* = before;
            return rest_of_line(reader);
        }
        for 1..option.words next_word(reader);
        for 1..option.numbers {
            before = reader.*;
            _, valid := to_number(next_word(reader));
            if valid continue;
            reader.* = before;
            break;
        }
    }
    return "";
}

fill_mesh :: (file: *Obj_File, part: Obj_Part, mesh: *Mesh) -> error: string {
    corners := array_view(file.corners, part.first_corner, part.corner_count);
    has_texcoords, has_normals: bool;
    for corners {
        if it.texcoord != NONE has_texcoords = true;
        if it.normal != NONE has_normals = true;
    }
    mesh.vertex_count = corners.count;
    mesh.triangle_count = corners.count / 3;

    positions, error := allocate_values(*file.allowance, corners.count, Vector3);
    if error return error;
    mesh.vertices = as_numbers(positions);
    for corners positions[it_index] = file.positions[it.position];

    if has_texcoords {
        texcoords:, error = allocate_values(*file.allowance, corners.count, Vector2);
        if error return error;
        mesh.texcoords = as_numbers(texcoords);
        for corners texcoords[it_index] = ifx it.texcoord == NONE then Vector2.{} else file.texcoords[it.texcoord];
    }
    if has_normals {
        normals:, error = allocate_values(*file.allowance, corners.count, Vector3);
        if error return error;
        mesh.normals = as_numbers(normals);
        for corners normals[it_index] = ifx it.normal == NONE then Vector3.{0, 1, 0} else file.normals[it.normal];
    }
    return "";
}

as_numbers :: (vectors: [] $T) -> [] float32 {
    return .{vectors.count * size_of(T) / size_of(float32), xx vectors.data};
}

make_materials :: (stored: [] Obj_Material) -> [] Material {
    materials := NewArray(max(stored.count, 1), Material);
    for * materials it.* = load_material_default();
    for stored {
        maps := materials[it_index].maps;
        if !it.pictures[0] maps[MaterialMapIndex.DIFFUSE].color = color_from_normalized(.{it.diffuse.x, it.diffuse.y, it.diffuse.z, 1});
        maps[MaterialMapIndex.SPECULAR].color = color_from_normalized(.{it.specular.x, it.specular.y, it.specular.z, 1});
        maps[MaterialMapIndex.NORMAL].color = WHITE;
        maps[MaterialMapIndex.NORMAL].value = it.shininess;
        maps[MaterialMapIndex.EMISSION].color = color_from_normalized(.{it.emission.x, it.emission.y, it.emission.z, 1});
    }
    return materials;
}

show_pictures :: (file: *Obj_File, materials: [] Material) {
    for material, i: file.materials for name: material.pictures {
        if !name continue;
        map := OBJ_PICTURE_MAPS[it_index];
        texture, missing := load_picture(file, name);
        if missing logging.warn("%: The % picture of the material \"%\" is left out. %", file.name, map, material.name, missing);
        else materials[i].maps[map].texture = texture;
    }
}

load_picture :: (file: *Obj_File, name: string) -> Texture2D, error: string {
    image, error := obj_image(file, name);
    if error return .{}, error;
    defer unload_image(image);
    texture, refused := upload_image(image);
    return texture, refused;
}
