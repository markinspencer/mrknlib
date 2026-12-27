Model :: struct {
    vertices: [] Mesh_Vertex;
    indices: [] u32;
    min, max: Vector3;
}

load_obj :: (path: string) -> Model, string {
    if !path return .{}, "Provide an OBJ file path.";
    for byte: path if !byte return .{}, "Model path cannot contain a null byte.";

    file := SDL_IOFromFile(temp_c_string(path), "rb");
    if !file return .{}, tprint("Could not open % (%).", path, to_string(SDL_GetError()));
    defer SDL_CloseIO(file);

    size := SDL_GetIOSize(file);
    if size <= 0 || size > 1024*1024 return .{}, "Expected a nonempty OBJ file up to 1 MiB.";

    push_allocator(context.default_allocator);
    data := cast(*u8) alloc(size);
    if !data return .{}, "Could not allocate memory for the OBJ file.";
    defer free(data);
    bytes := cast(u64) size;
    if SDL_ReadIO(file, data, bytes) != bytes return .{}, "Incomplete OBJ file.";

    obj: Obj;
    defer array_free(obj.positions);
    defer array_free(obj.uvs);
    defer table_reset(*obj.pairs);

    error := decode_obj(*obj, .{size, data});
    if error {
        array_free(obj.vertices);
        array_free(obj.indices);
        return .{}, tprint("Could not load %. %", path, error);
    }

    low := obj.vertices[0].position;
    high := low;
    for vertex: obj.vertices {
        p := vertex.position;
        low = .{min(low.x, p.x), min(low.y, p.y), min(low.z, p.z)};
        high = .{max(high.x, p.x), max(high.y, p.y), max(high.z, p.z)};
    }
    return .{obj.vertices, obj.indices, low, high}, "";
}

release_model :: (model: *Model) {
    if model.vertices.data free(model.vertices.data, context.default_allocator);
    if model.indices.data free(model.indices.data, context.default_allocator);
    model.* = .{};
}

#scope_file

#import "Basic";
#import "Extensions/SDL3";
#import "Hash_Table";
Str :: #import "String";
Math :: #import "Math";

Obj :: struct {
    positions: [..] Vector3;
    uvs: [..] Vector2;
    pairs: Table(u64, u32);
    vertices: [..] Mesh_Vertex;
    indices: [..] u32;
}

decode_obj :: (obj: *Obj, contents: string) -> string {
    source := contents;
    line_number := 0;
    while source {
        line_number += 1;
        _, line, rest := Str.split_from_left(source, #char "\n");
        source = rest;
        _, record, _ := Str.split_from_left(line, #char "#");
        key, found := Str.parse_token(*record, "");
        if !found continue;
        error := obj_record(obj, key, record);
        if error return tprint("OBJ line %: %", line_number, error);
    }
    if !obj.indices.count return "Expected at least one triangular OBJ face.";
    return "";
}

obj_record :: (obj: *Obj, key: string, fields: string) -> string {
    LIMIT :: 65536;
    if key == "v" {
        if obj.positions.count >= LIMIT return "too many positions.";
        p: Vector3;
        if !coordinates(fields, *p.x, *p.y, *p.z) return "expected three finite position coordinates.";
        array_add(*obj.positions, p);
    } else if key == "vt" {
        if obj.uvs.count >= LIMIT return "too many texture coordinates.";
        uv: Vector2;
        if !coordinates(fields, *uv.x, *uv.y) return "expected two finite UV coordinates.";
        uv.y = 1 - uv.y;
        array_add(*obj.uvs, uv);
    } else if key == "f" {
        if obj.indices.count >= 3 * LIMIT return "too many faces.";
        rest := fields;
        for 0..2 {
            corner, found := Str.parse_token(*rest, "");
            if !found return "expected three position/UV pairs.";
            error := obj_corner(obj, corner);
            if error return error;
        }
        if Str.trim(rest) return "only triangular faces are supported.";
    } else {
        return "unsupported OBJ record. Expected v, vt or f.";
    }
    return "";
}

coordinates :: (fields: string, values: ..*float32) -> bool {
    rest := fields;
    for value: values {
        token, found := Str.parse_token(*rest, "");
        if !found || token.count > 64 return false;
        for byte: token if !is_digit(byte) && !Str.is_any(byte, ".+-eE") return false;
        number, valid, tail := string_to_float(token);
        if !valid || tail || !Math.is_finite(number) return false;
        value.* = number;
    }
    return !Str.trim(rest);
}

obj_index :: (token: string) -> u32 {
    if !token || !is_digit(token[0]) return 0;
    index, valid, tail := string_to_int(token, 10, u32);
    if !valid || tail return 0;
    return index;
}

obj_corner :: (obj: *Obj, corner: string) -> string {
    _, position_text, uv_text := Str.split_from_left(corner, #char "/");
    position := obj_index(position_text);
    uv := obj_index(uv_text);
    if !position || !uv return "expected positive position/UV indices.";
    if position > obj.positions.count return "position index out of range.";
    if uv > obj.uvs.count return "UV index out of range.";

    key := ((cast(u64) position) << 32) | uv;
    found, index := table_find(*obj.pairs, key);
    if !found {
        index = cast(u32) obj.vertices.count;
        table_add(*obj.pairs, key, index);
        array_add(*obj.vertices, Mesh_Vertex.{obj.positions[position-1], obj.uvs[uv-1]});
    }
    array_add(*obj.indices, index);
    return "";
}
