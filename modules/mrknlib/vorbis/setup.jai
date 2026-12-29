#scope_module

Setup :: struct {
    block_sizes: [2] s64;
    codebooks: [] Codebook;
    floors: [] Floor;
    residues: [] Residue;
    mappings: [] Mapping;
    modes: [] Mode;
    mode_bits: s64;
}

Mapping :: struct {
    couplings: [] Coupling;
    submaps: [] Submap;
    submap_of_channel: [] u8;
}

Coupling :: struct {
    magnitude, angle: s64;
}

Submap :: struct {
    floor: *Floor;
    residue: *Residue;
}

Mode :: struct {
    block_size: s64;
    head_size: s64;
    transform_index: s64;
    mapping: *Mapping;
}

read_setup :: (setup: *Setup, channels: s64, memory: *Memory, bits: *Bits) -> bool {
    setup.codebooks = take_array(memory, Codebook, take(bits, 8) + 1);
    for * setup.codebooks if !read_codebook(it, bits, memory) return false;
    unused_count := take(bits, 6) + 1;
    for 1..unused_count if take(bits, 16) return false;
    setup.floors = take_array(memory, Floor, take(bits, 6) + 1);
    for * setup.floors if !read_floor(it, bits, setup, memory) return false;
    setup.residues = take_array(memory, Residue, take(bits, 6) + 1);
    for * setup.residues if !read_residue(it, bits, setup, memory) return false;
    setup.mappings = take_array(memory, Mapping, take(bits, 6) + 1);
    for * setup.mappings if !read_mapping(it, bits, setup, channels, memory) return false;
    setup.modes = take_array(memory, Mode, take(bits, 6) + 1);
    setup.mode_bits = bits_to_hold(setup.modes.count - 1);
    for * setup.modes if !read_mode(it, bits, setup) return false;
    return !has_run_out(bits.*) && !memory.ran_out;
}

mode_of :: (setup: Setup, packet: Packet) -> *Mode {
    is_sound := packet.size && !(packet.first_byte & 1);
    index := (cast(s64) packet.first_byte >> 1) & ((1 << setup.mode_bits) - 1);
    return ifx is_sound && index < setup.modes.count then *setup.modes[index] else null;
}

take_codebook :: (bits: *Bits, setup: *Setup) -> *Codebook {
    index := take(bits, 8);
    return ifx index < setup.codebooks.count then *setup.codebooks[index] else null;
}

#scope_file

read_mapping :: (mapping: *Mapping, bits: *Bits, setup: *Setup, channels: s64, memory: *Memory) -> bool {
    if take(bits, 16) return false;
    submap_count := ifx take(bits, 1) then take(bits, 4) + 1 else 1;
    coupling_count := ifx take(bits, 1) then take(bits, 8) + 1 else 0;
    mapping.couplings = take_array(memory, Coupling, coupling_count);
    mapping.submaps = take_array(memory, Submap, submap_count);
    mapping.submap_of_channel = take_array(memory, u8, channels);
    if memory.ran_out return false;

    channel_bits := bits_to_hold(channels - 1);
    for * mapping.couplings {
        it.magnitude = take(bits, channel_bits);
        it.angle = take(bits, channel_bits);
        if it.magnitude == it.angle || max(it.magnitude, it.angle) >= channels return false;
    }
    if take(bits, 2) return false;
    if submap_count > 1 for * mapping.submap_of_channel {
        it.* = cast(u8) take(bits, 4);
        if it.* >= submap_count return false;
    }
    for * mapping.submaps {
        take(bits, 8);
        floor, residue := take(bits, 8), take(bits, 8);
        if floor >= setup.floors.count || residue >= setup.residues.count return false;
        it.floor = *setup.floors[floor];
        it.residue = *setup.residues[residue];
    }
    return true;
}

read_mode :: (mode: *Mode, bits: *Bits, setup: *Setup) -> bool {
    NEIGHBOR_BITS :: 2;
    mode.transform_index = take(bits, 1);
    mode.block_size = setup.block_sizes[mode.transform_index];
    mode.head_size = 1 + setup.mode_bits + ifx mode.transform_index then NEIGHBOR_BITS else 0;
    window, transform, mapping := take(bits, 16), take(bits, 16), take(bits, 8);
    if window || transform || mapping >= setup.mappings.count return false;
    mode.mapping = *setup.mappings[mapping];
    return true;
}
