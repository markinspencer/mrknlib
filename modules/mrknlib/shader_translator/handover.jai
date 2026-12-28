#scope_module

finish_vertex_stage :: (vertex: string, fragment: string) -> hlsl: string, reads_draw_start: bool {
    read := inputs_of(fragment);
    unread: [..] string;
    unread.allocator = temp;
    builder: String_Builder;
    in_outputs, reads_draw_start: bool;
    for line: lines_of(vertex) {
        if line == {
            case "struct SPIRV_Cross_Output"; in_outputs = true;
            case "};";                        in_outputs = false;
            case DRAW_START_BLOCK;
                reads_draw_start = true;
                print_to_builder(*builder, "% : register(b%)\n", line, DRAW_START_REGISTER);
                continue;
        }
        if in_outputs {
            varying, found := read_varying(line);
            if found {
                qualifiers, is_read := qualifiers_at(read, varying.place);
                if is_read print_to_builder(*builder, "%1%2%3%4;\n", qualifiers, varying.declaration, SEMANTIC, varying.place);
                else array_add(*unread, varying.name);
                continue;
            }
        }
        if array_find(unread, assigned_output(line)) continue;
        print_to_builder(*builder, "%\n", line);
    }
    return builder_to_string(*builder), reads_draw_start;
}

with_indexable_inputs :: (hlsl: string) -> string {
    indexable := hlsl;
    for inputs_of(hlsl) if is_vector_or_matrix(it) {
        direct := tprint(" = stage_input.%;", it.name);
        copied := tprint(" = asfloat(asuint(stage_input.%));", it.name);
        indexable = String.replace(indexable, direct, copied,, allocator = temp);
    }
    return indexable;
}

lines_of :: (text: string) -> [] string {
    return String.split(text, "\n",, allocator = temp);
}

#scope_file

#import "Basic";

DRAW_START_BLOCK :: "cbuffer SPIRV_Cross_VertexInfo";
SEMANTIC :: #run tprint(" : %", INPUT_SEMANTIC);
QUALIFIERS :: string.["nointerpolation ", "noperspective ", "centroid ", "sample "];

Varying :: struct { qualifiers, declaration, name, place: string; }

inputs_of :: (hlsl: string) -> [] Varying {
    read: [..] Varying;
    read.allocator = temp;
    in_inputs: bool;
    for line: lines_of(hlsl) {
        if line == "struct SPIRV_Cross_Input" in_inputs = true;
        if line == "};" in_inputs = false;
        varying, found := read_varying(line);
        if in_inputs && found array_add(*read, varying);
    }
    return read;
}

read_varying :: (line: string) -> Varying, found: bool {
    end := String.find_index_from_left(line, SEMANTIC);
    if end < 0 return .{}, false;
    varying := Varying.{declaration = String.trim_left(String.slice(line, 0, end))};
    after := end + SEMANTIC.count;
    varying.place = String.slice(line, after, line.count - after - 1);
    for QUALIFIERS if String.begins_with(varying.declaration, it) {
        varying.qualifiers = tprint("%%", varying.qualifiers, it);
        varying.declaration = String.slice(varying.declaration, it.count, varying.declaration.count - it.count);
    }
    first := String.find_index_from_right(varying.declaration, #char " ") + 1;
    varying.name = String.slice(varying.declaration, first, varying.declaration.count - first);
    list := String.find_index_from_left(varying.name, "[");
    if list >= 0 varying.name.count = list;
    return varying, true;
}

is_vector_or_matrix :: (varying: Varying) -> bool {
    return String.begins_with(varying.declaration, "float") && !String.ends_with(varying.declaration, "]");
}

qualifiers_at :: (varyings: [] Varying, place: string) -> qualifiers: string, found: bool {
    for varyings if it.place == place return it.qualifiers, true;
    return "", false;
}

assigned_output :: (line: string) -> name: string {
    ASSIGNED :: "    stage_output.";
    if !String.begins_with(line, ASSIGNED) return "";
    name := String.slice(line, ASSIGNED.count, line.count - ASSIGNED.count);
    name.count = max(String.find_index_from_left(name, " = "), 0);
    return name;
}
