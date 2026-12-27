Kind :: enum u8 {
    MESH;
    MATERIAL;
    MODEL;
    ANIMATIONS;
    SHADER;
}

own :: (id: u64, kind: Kind, items := 0) {
    if !records.allocator.proc records.allocator = context.default_allocator;
    table_set(*records, id, .{kind = kind, items = items});
}

keep :: (id: u64, memory: *void) {
    if !memory return;
    record := table_find_pointer(*records, id);
    if !record.memory.data record.memory.allocator = context.default_allocator;
    array_add(*record.memory, memory);
}

keep_part :: (id: u64, part: u64) {
    record := table_find_pointer(*records, id);
    if !record.parts.data record.parts.allocator = context.default_allocator;
    array_add(*record.parts, part);
}

is_live :: (id: u64, kind: Kind) -> bool {
    if id && id == last_live && kind == last_kind return true;
    record := table_find_pointer(*records, id);
    if !record || record.kind != kind return false;
    last_live, last_kind = id, kind;
    return true;
}

items_of :: (id: u64) -> s64 {
    record := table_find_pointer(*records, id);
    return ifx record then record.items else 0;
}

parts_of :: (id: u64) -> [] u64 {
    return table_find_pointer(*records, id).parts;
}

owner_of :: (memory: *void) -> id: u64 {
    if !memory return 0;
    for record, id: records if record.memory.count && record.memory[0] == memory return id;
    return 0;
}

release :: (id: u64, kind: Kind) -> bool {
    if !is_live(id, kind) return false;
    release_memory(table_find_pointer(*records, id));
    table_remove(*records, id);
    last_live = 0;
    return true;
}

release_all :: () {
    for * records release_memory(it);
    deinit(*records);
    records = .{};
    last_live = 0;
}

#scope_file

Record :: struct {
    memory: [..] *void;
    parts: [..] u64;
    kind: Kind;
    items: s64;
}

records: Table(u64, Record);
last_live: u64;
last_kind: Kind;

release_memory :: (record: *Record) {
    for record.memory free(it, context.default_allocator);
    array_free(record.memory);
    array_free(record.parts);
}

#import "Basic";
#import "Hash_Table";
