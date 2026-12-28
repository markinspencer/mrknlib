Use :: struct {
    variable: u32;
    path: [] s64;
}

find_live :: (module: *Module, ignored_outputs: [] u32) {
    code := function_code(module);
    module.ids[module.entry].live = true;
    again := true;
    while again {
        again = false;
        for < code {
            words := words_of(module, it);
            function := *module.ids[it.function];
            if !function.acts && acts(module, words, ignored_outputs) {
                function.acts = true;
                again = true;
            }
            if !function.live || !matters(module, words, ignored_outputs) continue;
            for operands_of(words) if it < module.ids.count && !module.ids[it].live {
                module.ids[it].live = true;
                again = true;
            }
        }
    }
    for code {
        words := words_of(module, it);
        if module.ids[it.function].live && matters(module, words, ignored_outputs) add_uses(module, words);
    }
}

paths_into :: (module: *Module, variable: u32) -> [] [] s64 {
    paths: [..] [] s64;
    paths.allocator = temp;
    for module.uses if it.variable == variable array_add(*paths, it.path);
    return paths;
}

through :: (paths: [] [] s64, depth: s64, part: s64) -> [] [] s64 {
    kept: [..] [] s64;
    kept.allocator = temp;
    for paths if it.count <= depth || it[depth] == part || it[depth] == ANY_PART array_add(*kept, it);
    return kept;
}

#scope_file

ANY_PART :: -1;

Instruction :: struct {
    range: Range;
    function: u32;
}

function_code :: (module: *Module) -> [] Instruction {
    code: [..] Instruction;
    code.allocator = temp;
    function: u32;
    place := module.code;
    while place < module.words.count {
        range := Range.{place, cast(s64) (module.words[place] >> 16)};
        if operation_in(module.words[place]) == .FUNCTION function = module.words[place + 2];
        array_add(*code, .{range, function});
        place += range.count;
    }
    return code;
}

words_of :: (module: *Module, instruction: Instruction) -> [] u32 {
    return array_view(module.words, instruction.range.first, instruction.range.count);
}

acts :: (module: *Module, words: [] u32, ignored_outputs: [] u32) -> bool {
    if operation_in(words[0]) == {
        case .KILL;          return true;
        case .FUNCTION_CALL; return module.ids[words[3]].acts;
        case .STORE;         #through;
        case .COPY_MEMORY;
            variable, known := variable_behind(module, words[1]);
            return !known || (storage_of(module, variable) != .FUNCTION && is_read(module, variable, ignored_outputs));
    }
    return false;
}

matters :: (module: *Module, words: [] u32, ignored_outputs: [] u32) -> bool {
    if operation_in(words[0]) == {
        case .LINE;               return false;
        case .BRANCH_CONDITIONAL; #through;
        case .SWITCH;             #through;
        case .RETURN_VALUE;       return true;
        case .FUNCTION_CALL;      return module.ids[words[2]].live || module.ids[words[3]].acts;
        case .STORE;              #through;
        case .COPY_MEMORY;
            variable, known := variable_behind(module, words[1]);
            return !known || is_read(module, variable, ignored_outputs);
    }
    return words.count > 3 && words[2] < module.ids.count && module.ids[words[2]].live;
}

is_read :: (module: *Module, variable: u32, ignored_outputs: [] u32) -> bool {
    return module.ids[variable].live || (storage_of(module, variable) == .OUTPUT && !array_find(ignored_outputs, variable));
}

variable_behind :: (module: *Module, pointer: u32) -> variable: u32, known: bool {
    BASE :: 2;
    id := pointer;
    while module.ids[id].definition.count {
        operation := operation_of(module, id);
        if operation == .VARIABLE return id, true;
        if operation != .ACCESS_CHAIN && operation != .IN_BOUNDS_ACCESS_CHAIN break;
        id = operand(module, id, BASE);
    }
    return id, false;
}

operands_of :: (words: [] u32) -> [] u32 {
    if operation_in(words[0]) == {
        case .STORE;                #through;
        case .COPY_MEMORY;          return array_view(words, 1, 2);
        case .BRANCH_CONDITIONAL;   #through;
        case .SWITCH;               #through;
        case .RETURN_VALUE;         return array_view(words, 1, 1);
        case .LOAD;                 #through;
        case .COMPOSITE_EXTRACT;    return array_view(words, 3, 1);
        case .COMPOSITE_INSERT;     #through;
        case .VECTOR_SHUFFLE;       return array_view(words, 3, 2);
        case .VARIABLE;             return array_view(words, 4);
        case .EXTENDED_INSTRUCTION; return array_view(words, 5);
    }
    return array_view(words, 3);
}

add_uses :: (module: *Module, words: [] u32) {
    operation := operation_in(words[0]);
    if operation == .ACCESS_CHAIN || operation == .IN_BOUNDS_ACCESS_CHAIN {
        if !is_block(module, words[3]) return;
        path := NewArray(words.count - 4, s64);
        for * path it.* = part_named(module, words[4 + it_index]);
        array_add(*module.uses, .{words[3], path});
        return;
    }
    for operands_of(words) if it < module.ids.count && is_block(module, it) array_add(*module.uses, .{variable = it});
}

is_block :: (module: *Module, id: u32) -> bool {
    return module.ids[id].definition.count && operation_of(module, id) == .VARIABLE && storage_of(module, id) == .UNIFORM;
}

part_named :: (module: *Module, id: u32) -> s64 {
    if !module.ids[id].definition.count || operation_of(module, id) != .CONSTANT return ANY_PART;
    return constant_value(module, id);
}

#import "Basic";
