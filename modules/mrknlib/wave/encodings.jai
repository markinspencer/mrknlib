#scope_module

convert :: (encoding: Encoding, sample_size: s64, source: *u8, target: [] s16) {
    if encoding == {
        case .FLOAT;
            if sample_size == 4 convert_floats(cast(*float32) source, target);
            else convert_floats(cast(*float64) source, target);
        case .A_LAW;
            for * target it.* = A_LAW_SAMPLES[source[it_index]];
        case .MU_LAW;
            for * target it.* = MU_LAW_SAMPLES[source[it_index]];
        case;
            if sample_size == {
                case 1; for * target it.* = cast(s16) ((cast(s64) source[it_index] - 128) * 256);
                case 2; memcpy(target.data, source, target.count * size_of(s16));
                case 3; keep_highest_bytes(source, target, 3);
                case 4; keep_highest_bytes(source, target, 4);
                case;   keep_highest_bytes(source, target, sample_size);
            }
    }
}

#scope_file

A_LAW_SAMPLES :: #run decoded_bytes(decode_a_law);
MU_LAW_SAMPLES :: #run decoded_bytes(decode_mu_law);

keep_highest_bytes :: inline (source: *u8, target: [] s16, sample_size: s64) {
    highest := source + sample_size - 2;
    for * target it.* = (cast(*s16) (highest + it_index * sample_size)).*;
}

convert_floats :: (source: *$Float, target: [] s16) {
    for * target {
        value := source[it_index];
        if !(value > -1) value = -1;
        if value > 1 value = 1;
        it.* = cast(s16) (cast(s32) ((value + 1) * 32767.5) - 32768);
    }
}

decoded_bytes :: (decode: (byte: u8) -> s16) -> [256] s16 {
    samples: [256] s16;
    for * samples it.* = decode(xx it_index);
    return samples;
}

decode_a_law :: (byte: u8) -> s16 {
    code := cast(s64) (byte ^ 0x55);
    segment := (code >> 4) & 7;
    magnitude := ((code & 15) << 4) + 8;
    if segment magnitude = (magnitude + 0x100) << (segment - 1);
    return xx ifx code & 0x80 then magnitude else -magnitude;
}

decode_mu_law :: (byte: u8) -> s16 {
    BIAS :: 0x84;
    code := cast(s64) ~byte;
    magnitude := ((((code & 15) << 3) + BIAS) << ((code >> 4) & 7)) - BIAS;
    return xx ifx code & 0x80 then -magnitude else magnitude;
}
