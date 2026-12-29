#scope_module

checksum :: (first_sum: u32, bytes: [] u8) -> u32 {
    sum := first_sum;
    at := 0;
    while at + 8 <= bytes.count {
        part := (cast(*u64) (bytes.data + at)).* ^ byte_swap(sum);
        sum = TABLES[7][part & 0xff] ^ TABLES[6][(part >> 8) & 0xff] ^
              TABLES[5][(part >> 16) & 0xff] ^ TABLES[4][(part >> 24) & 0xff] ^
              TABLES[3][(part >> 32) & 0xff] ^ TABLES[2][(part >> 40) & 0xff] ^
              TABLES[1][(part >> 48) & 0xff] ^ TABLES[0][part >> 56];
        at += 8;
    }
    for at..bytes.count - 1 sum = (sum << 8) ^ TABLES[0][(sum >> 24) ^ bytes[it]];
    return sum;
}

#scope_file

#import "Bit_Operations";

TABLES :: #run make_tables();

make_tables :: () -> [8][256] u32 {
    POLYNOMIAL: u32 : 0x04c11db7;
    tables: [8][256] u32;
    for * tables[0] {
        sum := cast(u32) it_index << 24;
        for 1..8 sum = ifx sum & 0x8000_0000 then (sum << 1) ^ POLYNOMIAL else sum << 1;
        it.* = sum;
    }
    for table: 1..7 for * tables[table] {
        sum := tables[table - 1][it_index];
        it.* = (sum << 8) ^ tables[0][sum >> 24];
    }
    return tables;
}
