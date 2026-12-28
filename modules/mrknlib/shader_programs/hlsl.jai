NAME_MARK :: "g_";

#scope_module

VALUE_BLOCK :: "gl_DefaultUniformBlock";

pack_values :: (module: *Module) {
    for variables_in(module, .UNIFORM) {
        block := pointed_type(module, it);
        for 1..operand_count(module, block) - 1 pack(module, operand(module, block, it));
    }
    place := HEADER_WORDS;
    while place < module.code {
        words := next_instruction(module.words, *place);
        if operation_in(words[0]) == {
            case .DECORATE;
                if cast(Decoration) words[2] == .ARRAY_STRIDE words[3] = xx module.ids[words[1]].stride;
            case .MEMBER_DECORATE;
                if cast(Decoration) words[3] == .OFFSET words[4] = xx find_member(module, words[1], words[2]).offset;
        }
    }
}

prepared_for_translator :: (words: [] u32) -> [] u32 {
    loops := loops_in(words);
    prepared: [..] u32;
    array_reserve(*prepared, words.count * 2);
    array_add(*prepared, ..array_view(words, 0, HEADER_WORDS));
    value_block: u32;
    line: [] u32;
    place := HEADER_WORDS;
    while place < words.count {
        instruction := next_instruction(words, *place);
        if operation_in(instruction[0]) == {
            case .NAME;
                name := text_at(instruction, 2);
                if name == VALUE_BLOCK value_block = instruction[1];
                if name instruction = named(instruction, 2, tprint("%1%2", NAME_MARK, name));
            case .MEMBER_NAME;
                if instruction[1] == value_block {
                    instruction = named(instruction, 3, tprint("%1%2_%3", NAME_MARK, instruction[2], text_at(instruction, 3)));
                }
            case .LINE;
                line = instruction;
            case .FUNCTION;
                array_add(*prepared, ..instruction);
                instruction = line;
            case .FUNCTION_END;
                line = .[];
            case .BRANCH;
                for * loops {
                    if it.start == instruction[1] && !it.entered {
                        array_add(*prepared, ..it.start_line);
                        it.entered = true;
                    }
                    if it.next == instruction[1] array_add(*prepared, ..it.next_line);
                }
        }
        array_add(*prepared, ..instruction);
    }
    return prepared;
}

#scope_file

REGISTER_BYTES :: 16;

Loop :: struct {
    start, next: u32;
    start_line, next_line: [] u32;
    entered: bool;
}

loops_in :: (words: [] u32) -> [] Loop {
    loops: [..] Loop;
    loops.allocator = temp;
    label: u32;
    line: [] u32;
    place := HEADER_WORDS;
    while place < words.count {
        instruction := next_instruction(words, *place);
        if operation_in(instruction[0]) == {
            case .LABEL;
                label, line = instruction[1], .[];
            case .LINE;
                line = instruction;
                for * loops if it.next == label && !it.next_line.count it.next_line = instruction;
            case .LOOP_MERGE;
                array_add(*loops, .{start = label, next = instruction[2], start_line = line});
        }
    }
    for * loops if !it.next_line.count it.next_line = it.start_line;
    return loops;
}

next_instruction :: (words: [] u32, place: *s64) -> [] u32 {
    instruction := array_view(words, place.*, cast(s64) (words[place.*] >> 16));
    place.* += instruction.count;
    return instruction;
}

named :: (instruction: [] u32, first: s64, name: string) -> [] u32 {
    words := NewArray(first + name.count / size_of(u32) + 1, u32,, temp);
    words[0] = cast(u32) words.count << 16 | (instruction[0] & 0xffff);
    for 1..first - 1 words[it] = instruction[it];
    memcpy(*words[first], name.data, name.count);
    return words;
}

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
