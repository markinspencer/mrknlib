#scope_module

explain :: (messages: string, name: string) -> string {
    builder: String_Builder;
    builder.allocator = temp;
    uneven_line := -1;
    for text: lines_of(messages) {
        message, found := read_message(text);
        if !found continue;
        if message.code == GRADIENT_IN_UNEVEN_LOOP && uneven_line < 0 uneven_line = message.line;
        if !message.is_error continue;
        if message.code == LOOP_CANNOT_BE_UNROLLED && uneven_line >= 0 return tprint(
            "%:%: Direct3D 12 cannot run texture() or dFdx() in a loop that takes a different number of steps for each pixel. Use textureLod() or textureGrad() there.",
            name, uneven_line);
        if message.code == PART_WITH_UNKNOWN_INDEX return tprint(
            "%:%: Direct3D 12 cannot write to a part of a vector or matrix whose index is only known while drawing. Write the whole value or use a list.",
            name, message.line);
        if builder_string_length(*builder) append(*builder, "\n");
        print_to_builder(*builder, "%:%: % (%)", name, message.line, String.replace(message.text, MARK_IN_QUOTES, "'",, allocator = temp), message.code);
    }
    if !builder_string_length(*builder) return tprint("%: %", name, messages);
    return builder_to_string(*builder,, temp);
}

with_place_on_every_line :: (hlsl: string) -> string {
    builder: String_Builder;
    builder.allocator = temp;
    place: string;
    for line: lines_of(hlsl) {
        if String.begins_with(line, "#line ") place = line;
        else print_to_builder(*builder, "%\n%\n", place, line);
    }
    return builder_to_string(*builder,, temp);
}

#scope_file

#import "Basic";

GRADIENT_IN_UNEVEN_LOOP :: "X3570";
LOOP_CANNOT_BE_UNROLLED :: "X3511";
PART_WITH_UNKNOWN_INDEX :: "X3500";
MARK_IN_QUOTES :: #run tprint("'%", programs.NAME_MARK);

Message :: struct {
    line: s64;
    code, text: string;
    is_error: bool;
}

read_message :: (text: string) -> Message, found: bool {
    KINDS :: string.["): error X", "): warning X"];
    for KINDS {
        end := String.find_index_from_left(text, it);
        if end < 0 continue;
        place := String.slice(text, 0, end);
        first := String.find_index_from_right(place, #char "(") + 1;
        line := string_to_int(String.slice(place, first, place.count - first));
        code_first := end + it.count - 1;
        rest := String.slice(text, code_first, text.count - code_first);
        code_end := String.find_index_from_left(rest, ": ");
        if code_end < 0 continue;
        return .{line, String.slice(rest, 0, code_end), String.trim(String.slice(rest, code_end + 2, rest.count - code_end - 2)), it_index == 0}, true;
    }
    return .{}, false;
}
