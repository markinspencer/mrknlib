#scope_module

Song :: struct {
    path: rows.Path;
    loops: [] Pattern_Loop;

    order, row: s64;
    tick: s64;
    ticks_per_row: s64;
    extra_ticks: s64;
    beats: s64;
    volume: float32 = 1;
    tick_time: float32;

    has_jump, has_break: bool;
    jump_order, jump_row: s64;
    repeats: bool;
}

Pattern_Loop :: struct {
    first_row: s64;
    passes: s64;
}

restart_song :: (song: *Song, module: *Module) {
    for * song.loops it.* = .{};
    rows.restart(*song.path);
    song.* = .{path = song.path, loops = song.loops, ticks_per_row = module.ticks_per_row, beats = module.beats};
}

count_frames :: (song: *Song, module: *Module, sample_rate: s32) -> frames: s64, error: string {
    for 1..MOST_TICKS {
        if !song.tick {
            frames := song.path.frame;
            _, has_returned := next_row(song, module);
            if has_returned return frames, "";
        }
        end_tick(song, sample_rate);
    }
    return 0, "The song does not end. A loop in a pattern may never stop.";
}

next_row :: (song: *Song, module: *Module) -> slots: [] Slot, has_returned: bool {
    if song.has_jump go_to_order(song, module, song.jump_order);
    else if song.has_break go_to_order(song, module, song.order + 1);
    pattern := *module.patterns[module.orders[song.order]];
    if song.row >= pattern.row_count song.row = 0;

    has_returned := rows.enter_row(*song.path, song.order, song.row);
    slots := module.empty_row;
    if pattern.slots slots = array_view(pattern.slots, song.row * module.channel_count, module.channel_count);
    for slots follow(song, module, *song.loops[it_index], it);
    rows.leave_row(*song.path, song.has_jump && song.repeats);

    song.row += 1;
    if !song.has_jump && !song.has_break && song.row >= pattern.row_count go_to_order(song, module, song.order + 1);
    return slots, has_returned;
}

end_tick :: (song: *Song, sample_rate: s32) -> frames: s64 {
    song.tick += 1;
    if song.tick >= song.ticks_per_row + song.extra_ticks {
        song.tick = 0;
        song.extra_ticks = 0;
    }
    song.tick_time += cast(float32) sample_rate / (cast(float32) song.beats * 0.4);
    frames := max(cast(s64) ceil(song.tick_time), 1);
    song.tick_time -= cast(float32) frames;
    song.path.frame += frames;
    return frames;
}

#scope_file

#import "Basic";
#import "Math";
rows :: #import "mrknlib/song_rows";

MOST_TICKS :: 1 << 19;

go_to_order :: (song: *Song, module: *Module, order: s64) {
    song.order = order;
    song.row = song.jump_row;
    song.jump_row = 0;
    song.has_jump = false;
    song.has_break = false;
    if order < module.orders.count return;
    song.order = module.restart_order;
    song.ticks_per_row = module.ticks_per_row;
    song.beats = module.beats;
    song.volume = 1;
}

follow :: (song: *Song, module: *Module, loop: *Pattern_Loop, slot: Slot) {
    high := slot.parameter >> 4;
    low := slot.parameter & 0xf;
    if slot.effect == {
        case .JUMP;
            if slot.parameter >= module.orders.count return;
            song.has_jump = true;
            song.repeats = false;
            song.jump_order = slot.parameter;
        case .BREAK;
            song.has_break = true;
            song.jump_row = high * 10 + low;
        case .EXTENDED;
            if high == 0x6 repeat_rows(song, loop, low);
            if high == 0xe song.extra_ticks = low * song.ticks_per_row;
        case .SPEED;
            if slot.parameter >= 0x20 song.beats = slot.parameter;
            else if slot.parameter song.ticks_per_row = slot.parameter;
        case .SONG_VOLUME;
            song.volume = cast(float32) min(slot.parameter, 64) / 64;
    }
}

repeat_rows :: (song: *Song, loop: *Pattern_Loop, passes: s64) {
    if !passes {
        loop.first_row = song.row;
        song.jump_row = song.row;
        return;
    }
    if passes == loop.passes {
        loop.passes = 0;
        song.has_jump = false;
        return;
    }
    loop.passes += 1;
    song.has_jump = true;
    song.repeats = true;
    song.jump_order = song.order;
    song.jump_row = loop.first_row;
}
