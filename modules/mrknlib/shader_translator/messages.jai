#scope_module

explain :: (messages: string, name: string) -> string {
    builder: String_Builder;
    builder.allocator = temp;
    uneven_place: string;
    for text: lines_of(messages) {
        message, found := read_message(text, name);
        if !found continue;
        if message.code == GRADIENT_IN_UNEVEN_LOOP && !uneven_place uneven_place = message.place;
        if !message.is_error continue;
        if message.code == LOOP_CANNOT_BE_UNROLLED && uneven_place return tprint("%: %", uneven_place, UNEVEN_LOOP);
        if message.code == PART_WITH_UNKNOWN_INDEX return tprint("%: %", message.place, UNKNOWN_PART);
        if is_about_unknown_index_of_input(message) return tprint("%: %", message.place, UNKNOWN_PART_OF_INPUT);
        if message.code == INTEGER_DIVISION_BY_ZERO message.text = "integer division by zero";
        if builder_string_length(*builder) append(*builder, "\n");
        print_to_builder(*builder, "%: % (%)", message.place, String.replace(message.text, MARK_IN_QUOTES, "'",, allocator = temp), message.code);
    }
    if !builder_string_length(*builder) return tprint("%: %", name, messages);
    return builder_to_string(*builder,, temp);
}

with_place_on_every_line :: (hlsl: string) -> string {
    builder: String_Builder;
    builder.allocator = temp;
    place := NO_PLACE;
    for line: lines_of(hlsl) {
        if String.begins_with(line, "#line ") {
            place = tprint("%\"%\"", String.slice(line, 0, String.find_index_from_left(line, "\"")), AUTHORS_FILE);
            continue;
        }
        print_to_builder(*builder, "%\n%\n", place, line);
        if String.begins_with(line, "}") place = NO_PLACE;
    }
    return builder_to_string(*builder,, temp);
}

#scope_file

#import "Basic";

GRADIENT_IN_UNEVEN_LOOP :: "X3570";
LOOP_CANNOT_BE_UNROLLED :: "X3511";
PART_WITH_UNKNOWN_INDEX :: "X3500";
INTEGER_DIVISION_BY_ZERO :: "X4010";
INPUT_WITH_UNKNOWN_INDEX :: "X4576";
INVALID_CODE_FOR_INPUT :: string.["all input registers in an index range must be identical", "undeclared components of input"];
MARK_IN_QUOTES :: #run tprint("'%", programs.NAME_MARK);

UNEVEN_LOOP :: "Direct3D 12 cannot run texture(), dFdx(), dFdy() or fwidth() in a loop that takes a different number of steps for each pixel. Use textureLod() or textureGrad() instead of texture(), and call the others before the loop.";
UNKNOWN_PART :: "Direct3D 12 cannot write to a part of a vector or matrix whose index is only known while drawing. Write the whole value or use a list.";
UNKNOWN_PART_OF_INPUT :: "Direct3D 12 cannot read a part of a matrix inside a struct from the vertex stage if its index is only known while drawing. Hand over the matrix, or the list of matrices, without the struct.";

AUTHORS_FILE :: "glsl";
NO_PLACE :: "#line 1 \"hlsl\"";

Message :: struct {
    place, code, text: string;
    is_error: bool;
}

is_about_unknown_index_of_input :: (message: Message) -> bool {
    for INVALID_CODE_FOR_INPUT if String.contains(message.text, it) return true;
    return message.code == INPUT_WITH_UNKNOWN_INDEX;
}

read_message :: (text: string, name: string) -> Message, found: bool {
    KINDS :: string.["error X", "warning X"];
    for KINDS {
        start := String.find_index_from_left(text, it);
        if start < 0 continue;
        code_first := start + it.count - 1;
        rest := String.slice(text, code_first, text.count - code_first);
        code_end := String.find_index_from_left(rest, ": ");
        if code_end < 0 continue;
        said := String.trim(String.slice(rest, code_end + 2, rest.count - code_end - 2));
        return .{place_in(String.slice(text, 0, start), name), String.slice(rest, 0, code_end), said, it_index == 0}, true;
    }
    return .{}, false;
}

place_in :: (text: string, name: string) -> string {
    BEFORE_LINE :: #run tprint("%(", AUTHORS_FILE);
    if !String.begins_with(text, BEFORE_LINE) return name;
    line := string_to_int(String.slice(text, BEFORE_LINE.count, text.count - BEFORE_LINE.count));
    return tprint("%:%", name, line);
}
