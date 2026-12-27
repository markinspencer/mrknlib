TRIANGLE :: float32.[0, 0, 0, 2, 0, 0, 0, 3, 0];

Sample :: struct {
    bytes: [..] u8;
    views: [..] string;
    accessors: [..] string;
    text: string;
}

json :: (text: string) -> string {
    copy := copy_string(text,, temp);
    for * cast([] u8) copy if it.* == #char "'" it.* = #char "\"";
    return copy;
}

joined :: (parts: [] string) -> string {
    return join(..parts, separator = ",",, temp);
}

add_view :: (sample: *Sample, bytes: [] u8, more := "") -> s64 {
    while sample.bytes.count % 4 array_add(*sample.bytes, 0);
    offset := sample.bytes.count;
    array_add(*sample.bytes, ..bytes);
    array_add(*sample.views, tprint("{'buffer':0,'byteOffset':%,'byteLength':% %}", offset, bytes.count, more));
    return sample.views.count - 1;
}

add_accessor :: (sample: *Sample, text: string) -> s64 {
    array_add(*sample.accessors, tprint("{%}", text));
    return sample.accessors.count - 1;
}

component_type_of :: ($T: Type) -> s64 {
    #if T == s8      return 5120;
    #if T == u8      return 5121;
    #if T == s16     return 5122;
    #if T == u16     return 5123;
    #if T == u32     return 5125;
    #if T == float32 return 5126;
}

add_values :: (sample: *Sample, values: [] $T, type: string, count: s64, more := "") -> s64 {
    view := add_view(sample, as_bytes(values));
    return add_accessor(sample, tprint("'bufferView':%,'componentType':%,'count':%,'type':'%'%", view, component_type_of(T), count, type, more));
}

glb :: (sample: Sample, rest: string) -> [] u8 {
    push_allocator(temp);
    binary := sample.bytes;
    while binary.count % 4 array_add(*binary, 0);
    text := json(tprint("{'asset':{'version':'2.0'},'buffers':[{'byteLength':%}],'bufferViews':[%],'accessors':[%],%}",
        sample.bytes.count, joined(sample.views), joined(sample.accessors), rest));
    while text.count % 4 text = tprint("% ", text);

    bytes: [..] u8;
    add_text :: (bytes: *[..] u8, text: string) { array_add(bytes, ..cast([] u8) text); }
    add_number :: (bytes: *[..] u8, number: s64) { small := cast(u32) number; array_add(bytes, ..as_bytes(u32.[small])); }
    add_text(*bytes, "glTF");
    add_number(*bytes, 2);
    add_number(*bytes, 12 + 8 + text.count + 8 + binary.count);
    add_number(*bytes, text.count);
    add_text(*bytes, "JSON");
    add_text(*bytes, text);
    add_number(*bytes, binary.count);
    add_text(*bytes, "BIN\0");
    array_add(*bytes, ..binary);
    return bytes;
}

model_from :: (bytes: [] u8, file_name := "sample.glb", allowance := mrknlib.Allowance.{}) -> Model, error: string {
    push_allocator(counting);
    file := mrknlib.Gltf_File.{allowance = allowance};
    defer mrknlib.close_gltf(*file);
    error := mrknlib.open_gltf(*file, bytes, file_name);
    if error return .{}, error;
    model:, error = mrknlib.gltf_model(*file);
    return model, error;
}

expect_model :: (name: string, bytes: [] u8, meshes: s64) -> Model {
    model, error := model_from(place_before_guard_page(bytes));
    require(!error, "%: %", name, error);
    require(model.meshes.count == meshes && model.mesh_material.count == meshes, "% has % meshes and % material numbers instead of %",
        name, model.meshes.count, model.mesh_material.count, meshes);
    return model;
}

Damage :: struct {
    healthy: string;
    damaged: string;
    reason: string;
}

number_in :: (bytes: [] u8, offset: s64) -> s64 {
    return (cast(*u32) *bytes[offset]).*;
}

#load "model_checks.jai";
mrknlib :: #import "mrknlib";

#scope_file

#import "Basic";
#import "String";
#import "mrknlib";
