NAME_MARK :: "g_";

#scope_module

pack_values :: (module: *Module) {
    for variables_in(module, .UNIFORM) {
        block := pointed_type(module, it);
        for 1..operand_count(module, block) - 1 pack(module, operand(module, block, it));
    }
    place := HEADER_WORDS;
    while place < module.code {
        words := array_view(module.words, place, cast(s64) (module.words[place] >> 16));
        if operation_in(words[0]) == {
            case .DECORATE;
                if cast(Decoration) words[2] == .ARRAY_STRIDE words[3] = xx module.ids[words[1]].stride;
            case .MEMBER_DECORATE;
                if cast(Decoration) words[3] == .OFFSET words[4] = xx find_member(module, words[1], words[2]).offset;
        }
        place += words.count;
    }
}

with_marked_names :: (words: [] u32) -> [] u32 {
    marked: [..] u32;
    array_reserve(*marked, words.count * 2);
    array_add(*marked, ..array_view(words, 0, HEADER_WORDS));
    place := HEADER_WORDS;
    while place < words.count {
        instruction := array_view(words, place, cast(s64) (words[place] >> 16));
        place += instruction.count;
        name := ifx operation_in(instruction[0]) == .NAME then text_at(instruction, 2) else "";
        if !name {
            array_add(*marked, ..instruction);
            continue;
        }
        text: [..] u32;
        text.allocator = temp;
        marked_name := tprint("%%", NAME_MARK, name);
        array_resize(*text, marked_name.count / size_of(u32) + 1);
        memcpy(text.data, marked_name.data, marked_name.count);
        array_add(*marked, cast(u32) (2 + text.count) << 16 | cast(u32) Operation.NAME, instruction[1]);
        array_add(*marked, ..text);
    }
    return marked;
}

#scope_file

REGISTER_BYTES :: 16;

pack :: (module: *Module, type: u32) -> bytes: s64 {
    if operation_of(module, type) == {
        case .TYPE_VECTOR;
            return cast(s64) operand(module, type, 2) * size_of(u32);
        case .TYPE_MATRIX;
            columns := cast(s64) operand(module, type, 2);
            return (columns - 1) * REGISTER_BYTES + pack(module, operand(module, type, 1));
        case .TYPE_ARRAY;
            element := pack(module, operand(module, type, 1));
            stride := next_register(element);
            module.ids[type].stride = stride;
            return (cast(s64) constant_value(module, operand(module, type, 2)) - 1) * stride + element;
        case .TYPE_STRUCT;
            end: s64;
            for 1..operand_count(module, type) - 1 {
                part := operand(module, type, it);
                part_bytes := pack(module, part);
                if starts_a_register(module, part) || (end % REGISTER_BYTES) + part_bytes > REGISTER_BYTES end = next_register(end);
                find_member(module, type, xx (it - 1)).offset = end;
                end += part_bytes;
            }
            return end;
    }
    return size_of(u32);
}

starts_a_register :: (module: *Module, type: u32) -> bool {
    operation := operation_of(module, type);
    return operation == .TYPE_MATRIX || operation == .TYPE_ARRAY || operation == .TYPE_STRUCT;
}

next_register :: (bytes: s64) -> s64 {
    return (bytes + REGISTER_BYTES - 1) / REGISTER_BYTES * REGISTER_BYTES;
}

#import "Basic";
