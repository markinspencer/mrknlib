#scope_module

Song :: struct {
    path: rows.Path;
    loops: [] Pattern_Loop;

    order, row: s64;
    ticks_per_row: s64 = 6;
    beats: s64 = 125;
    rows_to_rest: s64;
    has_jump, repeats: bool;

    frames_to_row: s64;
    frames_to_event: s64;
}

Pattern_Loop :: struct {
    first_row: s64;
    passes: s64;
}

Event :: enum {
    ROW;
    REST;
    TICK;
}

restart_song :: (song: *Song) {
    for * song.loops it.* = .{};
    rows.restart(*song.path);
    song.* = .{path = song.path, loops = song.loops};
}

count_frames :: (song: *Song, module: *Module) -> frames: s64, error: string {
    for 1..MOST_EVENTS {
        frames := song.path.frame;
        _, _, has_returned := next_event(song, module);
        if has_returned return frames, "";
    }
    return 0, "The song does not end. A loop in a pattern may never stop.";
}

next_event :: (song: *Song, module: *Module) -> event: Event, notes: [] u8, has_returned: bool {
    event := Event.TICK;
    notes: [] u8;
    has_returned := false;
    tick := frames_per_tick(song);
    frames_to_tick := tick + 2;
    if !song.frames_to_row {
        event = .REST;
        if song.rows_to_rest song.rows_to_rest -= 1;
        else {
            event = .ROW;
            notes, has_returned = next_row(song, module);
            tick = frames_per_tick(song);
        }
        song.frames_to_row = song.ticks_per_row * tick + 2;
        frames_to_tick = tick + 1;
    }
    song.frames_to_event = min(song.frames_to_row, frames_to_tick);
    song.frames_to_row -= song.frames_to_event;
    song.path.frame += song.frames_to_event;
    return event, notes, has_returned;
}

#scope_file

#import "Basic";
rows :: #import "mrknlib/song_rows";

MOST_EVENTS :: 1 << 19;

frames_per_tick :: (song: *Song) -> s64 {
    return SAMPLE_RATE * 5 / (2 * song.beats);
}

next_row :: (song: *Song, module: *Module) -> notes: [] u8, has_returned: bool {
    has_returned := rows.enter_row(*song.path, song.order, song.row);
    notes := notes_of_row(module, song.order, song.row);
    for * song.loops follow(song, module, it, note_at(notes, it_index));
    rows.leave_row(*song.path, song.repeats);

    if !song.has_jump song.row += 1;
    song.has_jump = false;
    song.repeats = false;
    if song.row == ROWS go_to_order(song, module, song.order + 1, 0);
    return notes, has_returned;
}

go_to_order :: (song: *Song, module: *Module, order: s64, row: s64) {
    song.order = ifx order < module.orders.count then order else 0;
    song.row = ifx row < ROWS then row else 0;
}

follow :: (song: *Song, module: *Module, loop: *Pattern_Loop, note: Note) {
    high := note.parameter >> 4;
    low := note.parameter & 0xf;
    if note.effect == {
        case .JUMP;
            go_to_order(song, module, note.parameter, 0);
            song.has_jump = true;
            song.repeats = false;
        case .BREAK;
            go_to_order(song, module, song.order + 1, high * 10 + low);
            song.has_jump = true;
            song.repeats = false;
        case .EXTENDED;
            if high == 0x6 repeat_rows(song, loop, low);
            if high == 0xe song.rows_to_rest = low;
        case .SPEED;
            if note.parameter > 0x20 song.beats = note.parameter;
            else if note.parameter song.ticks_per_row = note.parameter;
    }
}

repeat_rows :: (song: *Song, loop: *Pattern_Loop, passes: s64) {
    if !passes {
        loop.first_row = song.row;
        return;
    }
    if loop.passes loop.passes -= 1;
    else loop.passes = passes;
    if !loop.passes {
        loop.first_row = song.row;
        return;
    }
    song.row = loop.first_row;
    song.has_jump = true;
    song.repeats = true;
}
