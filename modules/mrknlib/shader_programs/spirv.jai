Module :: struct {
    words: [] u32;
    ids: [] Id;
    members: [..] Member;
    unused: [..] u32;
    uses: [..] Use;
    interface: Range;
    entry: u32;
    code: s64;
}

Id :: struct {
    name: string;
    definition: Range;
    location, binding, set: s64;
    stride: s64;
    built_in, used, live, acts: bool;
}

Range :: struct { first, count: s64; }

Member :: struct {
    structure, index: u32;
    name: string;
    offset, matrix_stride: s64;
}

Operation :: enum u32 {
    NAME             :: 5;
    MEMBER_NAME      :: 6;
    LINE             :: 8;
    EXTENDED_INSTRUCTION :: 12;
    ENTRY_POINT      :: 15;
    TYPE_BOOL        :: 20;
    TYPE_INT         :: 21;
    TYPE_FLOAT       :: 22;
    TYPE_VECTOR      :: 23;
    TYPE_MATRIX      :: 24;
    TYPE_IMAGE       :: 25;
    TYPE_SAMPLED_IMAGE :: 27;
    TYPE_ARRAY       :: 28;
    TYPE_STRUCT      :: 30;
    TYPE_POINTER     :: 32;
    CONSTANT_TRUE    :: 41;
    CONSTANT_FALSE   :: 42;
    CONSTANT         :: 43;
    CONSTANT_COMPOSITE :: 44;
    CONSTANT_NULL    :: 46;
    FUNCTION         :: 54;
    FUNCTION_END     :: 56;
    FUNCTION_CALL    :: 57;
    VARIABLE         :: 59;
    LOAD             :: 61;
    STORE            :: 62;
    COPY_MEMORY      :: 63;
    ACCESS_CHAIN     :: 65;
    IN_BOUNDS_ACCESS_CHAIN :: 66;
    DECORATE         :: 71;
    MEMBER_DECORATE  :: 72;
    VECTOR_SHUFFLE   :: 79;
    COMPOSITE_EXTRACT :: 81;
    COMPOSITE_INSERT :: 82;
    COPY_OBJECT      :: 83;
    LOOP_MERGE       :: 246;
    LABEL            :: 248;
    BRANCH           :: 249;
    BRANCH_CONDITIONAL :: 250;
    SWITCH           :: 251;
    KILL             :: 252;
    RETURN_VALUE     :: 254;
}

Decoration :: enum u32 {
    ARRAY_STRIDE   :: 6;
    MATRIX_STRIDE  :: 7;
    BUILT_IN       :: 11;
    LOCATION       :: 30;
    BINDING        :: 33;
    DESCRIPTOR_SET :: 34;
    OFFSET         :: 35;
}

Storage :: enum u32 {
    UNIFORM_CONSTANT :: 0;
    INPUT            :: 1;
    UNIFORM          :: 2;
    OUTPUT           :: 3;
    FUNCTION         :: 7;
}

read_module :: (words: [] u32) -> Module {
    module := Module.{words = words, ids = NewArray(words[BOUND], Id), code = words.count};
    place := HEADER_WORDS;
    while place < words.count {
        count := cast(s64) (words[place] >> 16);
        operation := operation_in(words[place]);
        if operation == .FUNCTION module.code = min(module.code, place);
        read_instruction(*module, operation, .{place, count});
        place += count;
    }
    return module;
}

release_module :: (module: *Module) {
    array_free(module.words);
    array_free(module.ids);
    array_free(module.members);
    array_free(module.unused);
    for module.uses array_free(it.path);
    array_free(module.uses);
    module.* = .{};
}

operation_in :: (first_word: u32) -> Operation {
    return cast(Operation) (first_word & 0xffff);
}

operation_of :: (module: *Module, id: u32) -> Operation {
    return operation_in(module.words[module.ids[id].definition.first]);
}

operand :: (module: *Module, id: u32, index: s64) -> u32 {
    return module.words[module.ids[id].definition.first + 1 + index];
}

operand_count :: (module: *Module, id: u32) -> s64 {
    return module.ids[id].definition.count - 1;
}

constant_value :: (module: *Module, id: u32) -> u32 {
    if operation_of(module, id) == {
        case .CONSTANT;      return operand(module, id, 2);
        case .CONSTANT_TRUE; return 1;
    }
    return 0;
}

pointed_type :: (module: *Module, variable: u32) -> u32 {
    return operand(module, operand(module, variable, 0), 2);
}

storage_of :: (module: *Module, variable: u32) -> Storage {
    return cast(Storage) operand(module, variable, 2);
}

variables_in :: (module: *Module, storage: Storage) -> [] u32 {
    found: [..] u32;
    found.allocator = temp;
    for id, index: module.ids {
        if !id.definition.count || operation_of(module, xx index) != .VARIABLE || id.built_in continue;
        if storage_of(module, xx index) == storage array_add(*found, xx index);
    }
    return found;
}

find_member :: (module: *Module, structure: u32, index: u32) -> *Member {
    for * module.members if it.structure == structure && it.index == index return it;
    member := array_add(*module.members);
    member.structure, member.index = structure, index;
    return member;
}

remove_unused :: (module: *Module) {
    removed := module.unused;
    if !removed.count return;
    kept := HEADER_WORDS;
    place := HEADER_WORDS;
    words := module.words;
    while place < words.count {
        count := cast(s64) (words[place] >> 16);
        next := place + count;
        operation := operation_in(words[place]);
        dropped: bool;
        if operation == {
            case .NAME; #through;
            case .DECORATE; dropped = array_find(removed, words[place + 1]);
            case .VARIABLE; dropped = array_find(removed, words[place + 2]);
        }
        if !dropped {
            start := kept;
            for place..next - 1 {
                in_interface := operation == .ENTRY_POINT && it >= module.interface.first;
                if in_interface && array_find(removed, words[it]) continue;
                words[kept] = words[it];
                kept += 1;
            }
            words[start] = cast(u32) (kept - start) << 16 | cast(u32) operation;
        }
        place = next;
    }
    module.words.count = kept;
}

#scope_module

HEADER_WORDS :: 5;

text_at :: (words: [] u32, first: s64) -> string {
    text := string.{(words.count - first) * size_of(u32), xx (words.data + first)};
    for 0..text.count - 1 if !text[it] {
        text.count = it;
        break;
    }
    return text;
}

#scope_file

BOUND :: 3;

read_instruction :: (module: *Module, operation: Operation, range: Range) {
    words := array_view(module.words, range.first, range.count);
    if operation == {
        case .NAME;
            module.ids[words[1]].name = name_in_source(text_at(words, 2));
        case .MEMBER_NAME;
            find_member(module, words[1], words[2]).name = name_in_source(text_at(words, 3));
        case .ENTRY_POINT;
            NAME :: 3;
            module.entry = words[2];
            after_name := NAME + text_at(words, NAME).count / size_of(u32) + 1;
            module.interface = .{range.first + after_name, range.count - after_name};
        case .DECORATE;
            id := *module.ids[words[1]];
            if cast(Decoration) words[2] == {
                case .ARRAY_STRIDE;   id.stride = words[3];
                case .BUILT_IN;       id.built_in = true;
                case .LOCATION;       id.location = range.first + 3;
                case .BINDING;        id.binding = range.first + 3;
                case .DESCRIPTOR_SET; id.set = range.first + 3;
            }
        case .MEMBER_DECORATE;
            member := find_member(module, words[1], words[2]);
            if cast(Decoration) words[3] == {
                case .OFFSET;        member.offset = words[4];
                case .MATRIX_STRIDE; member.matrix_stride = words[4];
                case .BUILT_IN;      module.ids[words[1]].built_in = true;
            }
        case .TYPE_BOOL;          #through;
        case .TYPE_INT;           #through;
        case .TYPE_FLOAT;         #through;
        case .TYPE_VECTOR;        #through;
        case .TYPE_MATRIX;        #through;
        case .TYPE_IMAGE;         #through;
        case .TYPE_SAMPLED_IMAGE; #through;
        case .TYPE_ARRAY;         #through;
        case .TYPE_STRUCT;        #through;
        case .TYPE_POINTER;
            module.ids[words[1]].definition = range;
        case .CONSTANT_TRUE;      #through;
        case .CONSTANT_FALSE;     #through;
        case .CONSTANT;           #through;
        case .CONSTANT_COMPOSITE; #through;
        case .CONSTANT_NULL;
            module.ids[words[2]].definition = range;
        case .VARIABLE;
            module.ids[words[2]].definition = range;
            pointer := module.ids[words[1]].definition;
            if module.ids[module.words[pointer.first + 3]].built_in module.ids[words[2]].built_in = true;
        case .LOAD;                   #through;
        case .COPY_OBJECT;
            use(module, words[3]);
        case .STORE;
            use(module, words[1]);
        case .COPY_MEMORY;
            use(module, words[1]);
            use(module, words[2]);
        case .FUNCTION_CALL;
            for 4..words.count - 1 use(module, words[it]);
        case .ACCESS_CHAIN;           #through;
        case .IN_BOUNDS_ACCESS_CHAIN;
            use(module, words[3]);
            module.ids[words[2]].definition = range;
    }
}

use :: (module: *Module, id: u32) {
    module.ids[id].used = true;
}

#import "Basic";
