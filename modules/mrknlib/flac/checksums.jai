#scope_module

checksum8 :: (bytes: [] u8) -> u8 {
    sum: u8;
    for bytes sum = TABLE8[sum ^ it];
    return sum;
}

checksum16 :: (bytes: [] u8) -> u16 {
    sum: u16;
    at := 0;
    while at + 8 <= bytes.count {
        part := bytes.data + at;
        sum = TABLES16[7][part[0] ^ cast(u8) (sum >> 8)] ^ TABLES16[6][part[1] ^ cast(u8) (sum & 0xff)] ^
              TABLES16[5][part[2]] ^ TABLES16[4][part[3]] ^ TABLES16[3][part[4]] ^ TABLES16[2][part[5]] ^
              TABLES16[1][part[6]] ^ TABLES16[0][part[7]];
        at += 8;
    }
    for at..bytes.count - 1 sum = next_sum16(sum, bytes[it]);
    return sum;
}

#scope_file

TABLE8 :: #run make_table8();
TABLES16 :: #run make_tables16();

make_table8 :: () -> [256] u8 {
    POLYNOMIAL :: 0x07;
    table: [256] u8;
    for * table {
        sum := it_index;
        for 1..8 sum = ifx sum & 0x80 then (sum << 1) ^ POLYNOMIAL else sum << 1;
        it.* = cast(u8) (sum & 0xff);
    }
    return table;
}

make_tables16 :: () -> [8][256] u16 {
    POLYNOMIAL :: 0x8005;
    tables: [8][256] u16;
    for * tables[0] {
        sum := it_index << 8;
        for 1..8 sum = ifx sum & 0x8000 then (sum << 1) ^ POLYNOMIAL else sum << 1;
        it.* = cast(u16) (sum & 0xffff);
    }
    for table: 1..7 for * tables[table] {
        sum := tables[table - 1][it_index];
        it.* = cast(u16) (((cast(s64) sum) << 8) & 0xffff) ^ tables[0][sum >> 8];
    }
    return tables;
}

next_sum16 :: inline (sum: u16, byte: u8) -> u16 {
    return cast(u16) (((cast(s64) sum) << 8) & 0xffff) ^ TABLES16[0][cast(u8) (sum >> 8) ^ byte];
}
