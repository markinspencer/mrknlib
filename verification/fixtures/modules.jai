#import "Basic"()(MEMORY_DEBUGGER = true);
#import "Math";
#import "Random";
#import "String";
#load "module_songs.jai";

RATE :: 48000;
RAMP :: 128;
EXACT :: 0.0000005;

require :: (condition: bool, format: string, args: ..Any) {
    if condition return;
    print("FAIL %\n", tprint(format, ..args));
    exit(1);
}

open_xm :: (song: Song, rate := RATE) -> xm.Reader {
    reader, error := xm.open(xm_file(song), cast(s32) rate);
    require(!error, "XM: %", error);
    return reader;
}

open_mod :: (song: Song, signature := "M.K.") -> mod.Reader {
    reader, error := mod.open(mod_file(song, signature));
    require(!error, "MOD: %", error);
    return reader;
}

ramp_wave :: (frames: s64) -> [] s8 {
    samples := NewArray(frames, s8,, temp);
    for * samples it.* = cast(s8) (it_index * 7 % 251 - 125);
    return samples;
}

expected_place :: (sample: Sample, frame: s64) -> s64 {
    size := sample.loop_end - sample.loop_start;
    if sample.loop == .NONE || frame < sample.loop_start return frame;
    if sample.loop == .FORWARD return sample.loop_start + (frame - sample.loop_start) % size;
    place := (frame - sample.loop_start) % (size * 2);
    return ifx place < size then sample.loop_start + place else sample.loop_end - 1 - (place - size);
}

value_of :: (sample: Sample, side: s64, frame: s64) -> float64 {
    count := sample.data.count / ifx sample.is_stereo then 2 else 1;
    place := expected_place(sample, frame);
    if place >= count return 0;
    return sample.data[place + ifx sample.is_stereo then side * count else 0] / 128.0;
}

check_xm_samples :: () {
    data := ramp_wave(700);
    cases := Sample.[
        .{data = data},
        .{data = data, has_16_bits = true},
        .{data = data, is_stereo = true},
        .{data = data, loop = .FORWARD, loop_start = 400, loop_end = 433},
        .{data = data, loop = .PING_PONG, loop_start = 400, loop_end = 433},
        .{data = data, loop = .PING_PONG, loop_start = 0, loop_end = 700, has_16_bits = true},
        .{data = data, loop = .FORWARD, loop_start = 100, loop_end = 290, is_stereo = true},
        .{data = data, loop = .PING_PONG, loop_start = 100, loop_end = 350, is_stereo = true},
        .{data = data, has_16_bits = true, is_stereo = true},
        .{data = data, loop = .FORWARD, loop_start = 100, loop_end = 290, has_16_bits = true, is_stereo = true},
        .{data = data, loop = .PING_PONG, loop_start = 100, loop_end = 350, has_16_bits = true, is_stereo = true}
    ];
    for sample, number: cases for offset: 0..1 {
        skipped := offset * ifx sample.has_16_bits then 128 else 256;
        song := Song.{
            speed = 20,
            patterns = .[ifx offset then "C-4 1 .. 901" else "C-4 1 .. ..."],
            instruments = .[.{samples = .[sample]}]
        };
        reader := open_xm(song, RATE_OF_C4);
        heard := hear(*reader, reader.frame_count);
        require(reader.frame_count > 3000, "the song has only % frames", reader.frame_count);
        for frame: RAMP..reader.frame_count - 1 for side: 0..1 {
            share := ifx side then sample.panning / 255.0 else 1 - sample.panning / 255.0;
            expected := value_of(sample, side, frame + skipped) * share;
            require(abs(heard[frame * 2 + side] - expected) < EXACT, "XM sample % from % has % instead of % at frame %",
                number, skipped, heard[frame * 2 + side], expected, frame);
        }
        close(*reader);
    }
    print("Samples of XM files\n");
}

check_mod_samples :: () {
    data := ramp_wave(700);
    cases := Sample.[
        .{data = data},
        .{data = data, loop = .FORWARD, loop_start = 400, loop_end = 434},
        .{data = data, loop = .FORWARD, loop_start = 0, loop_end = 700}
    ];
    for sample, number: cases for offset: 0..1 {
        skipped := offset * 256;
        song := Song.{
            channels = 4,
            patterns = .[ifx offset then "073 1 .. 901" else "073 1 .. ..."],
            instruments = .[.{samples = .[sample]}]
        };
        reader := open_mod(song);
        heard := hear(*reader, 3000);
        before := 0;
        for frame: 0..heard.count / 2 - 1 {
            place := expected_place(sample, frame + 1 + skipped);
            value := cast(s64) (ifx place < data.count then data[place] else data[0]) * sample.volume;
            left := (value + before) >> 1;
            require(heard[frame * 2] == left && heard[frame * 2 + 1] == left >> 1, "MOD sample % from % has % % instead of % at frame %",
                number, skipped, heard[frame * 2], heard[frame * 2 + 1], left, frame);
            before = value;
        }
        close(*reader);
    }
    print("Samples of MOD files\n");
}

Route :: struct {
    name: string;
    rows: [] s64;
    returns_to: s64;
}

expected_rows :: (route: Route, count: s64) -> [] s64 {
    rows := NewArray(count, s64,, temp);
    for * rows {
        place := it_index;
        if place >= route.rows.count place = route.returns_to + (place - route.rows.count) % (route.rows.count - route.returns_to);
        it.* = route.rows[place];
    }
    return rows;
}

check_route :: (route: Route, reader: *$Reader, frames_per_row: s64) {
    PASSES :: 3;
    rows := expected_rows(route, route.rows.count * PASSES);
    require(reader.frame_count == route.rows.count * frames_per_row, "%: % frames instead of % rows with %",
        route.name, reader.frame_count, route.rows.count, frames_per_row);
    heard := hear(reader, rows.count * frames_per_row);
    loudest := heard[(rows.count * frames_per_row - 1) * 2] / cast(float64) rows[rows.count - 1];
    for rows {
        level := heard[((it_index + 1) * frames_per_row - 1) * 2] / loudest;
        require(abs(level - it) < 0.02, "%: row % of the way is % instead of %", route.name, it_index, level, it);
    }
    restart(reader);
    samples := NewArray((reader.frame_count + 10) * 2, Reader.Sample,, temp);
    done := read(reader, samples);
    require(done == reader.frame_count, "%: a pass has % frames instead of %", route.name, done, reader.frame_count);
    for 2..PASSES {
        start := repeat(reader);
        require(start == route.returns_to * frames_per_row, "%: the song returns to frame %", route.name, start);
        done = read(reader, samples);
        require(done == reader.frame_count - start, "%: pass % has % frames instead of %", route.name, it, done, reader.frame_count - start);
    }
}

STEADY :: Instrument.{samples = .[.{data = .[100, 100, 100, 100, 100, 100, 100, 100], loop = .FORWARD, loop_end = 8, panning = 0}]};

xm_route :: (name: string, rows: [] s64, returns_to: s64, orders: [] u8, restart: s64, patterns: ..string) {
    song := Song.{channels = 2, speed = 3, orders = orders, restart = restart, patterns = patterns, instruments = .[STEADY]};
    reader := open_xm(song);
    check_route(.{tprint("% in an XM file", name), rows, returns_to}, *reader, 3 * 960);
    close(*reader);
}

mod_route :: (name: string, rows: [] s64, returns_to: s64, orders: [] u8, patterns: ..string) {
    reader := open_mod(.{channels = 4, orders = orders, patterns = patterns, instruments = .[STEADY]});
    check_route(.{tprint("% in a MOD file", name), rows, returns_to}, *reader, 6 * 960 + 2);
    close(*reader);
}

check_routes :: () {
    FIRST :: "C-4 1 .. C01\n... . .. C02\n... . .. C03\n... . .. C04";
    SECOND :: "... . .. C05\n... . .. C06\n... . .. C07";
    xm_route("all patterns", .[1, 2, 3, 4, 5, 6, 7, 5, 6, 7], 0, .[0, 1, 1], 0, FIRST, SECOND);
    xm_route("a restart", .[1, 2, 3, 4, 5, 6, 7], 4, .[0, 1], 1, FIRST, SECOND);
    xm_route("a jump back", .[1, 2, 3, 4, 5, 6], 4, .[0, 1], 0, FIRST, "... . .. C05\n... . .. C06|... . .. B01\n... . .. C07");
    xm_route("a jump ahead", .[1, 9], 0, .[0, 1, 2], 0, "C-4 1 .. C01|... . .. B02\n... . .. C02", SECOND, "... . .. C09");
    xm_route("a break", .[1, 7], 0, .[0, 1], 0, "C-4 1 .. C01|... . .. D02\n... . .. C02", SECOND);
    xm_route("a break at the end", .[1, 2], 1, .[0], 0, "C-4 1 .. C01\n... . .. C02|... . .. D01");
    xm_route("a break behind the last row", .[1, 5, 6, 7], 0, .[0, 1], 0, "C-4 1 .. C01|... . .. D63\n... . .. C02", SECOND);
    xm_route("a loop, whose first row also starts the next pattern", .[1, 2, 3, 4, 2, 3, 4, 2, 3, 4, 5], 1, .[0], 0,
        "C-4 1 .. C01\n... . .. C02|... . .. E60\n... . .. C03\n... . .. C04|... . .. E62\n... . .. C05");
    xm_route("a loop on the last row", .[1, 2, 3, 2, 3], 1, .[0], 0, "C-4 1 .. C01\n... . .. C02|... . .. E60\n... . .. C03|... . .. E61");
    xm_route("a pause", .[1, 2, 2, 2, 3], 0, .[0], 0, "C-4 1 .. C01\n... . .. C02|... . .. EE2\n... . .. C03");

    LAST :: "... . .. C05\n... . .. C06|... . .. D00";
    mod_route("all patterns", .[1, 2, 5, 6, 5, 6], 0, .[0, 1, 1], "C-3 1 .. C01\n... . .. C02|... . .. D00", LAST);
    mod_route("a jump back", .[1, 2, 5, 6], 2, .[0, 1], "C-3 1 .. C01\n... . .. C02|... . .. D00", "... . .. C05\n... . .. C06|... . .. B01");
    mod_route("a jump behind the end", .[1, 2], 0, .[0, 1], "C-3 1 .. C01\n... . .. C02|... . .. B05", LAST);
    mod_route("a break", .[1, 6], 0, .[0, 1], "C-3 1 .. C01|... . .. D01", LAST);
    mod_route("a break behind the last row", .[1, 5, 6], 0, .[0, 1], "C-3 1 .. C01|... . .. D70", LAST);
    mod_route("a loop", .[1, 2, 3, 2, 3, 2, 3, 4], 0, .[0], "C-3 1 .. C01\n... . .. C02|... . .. E60\n... . .. C03|... . .. E62\n... . .. C04|... . .. D00");
    mod_route("a pause", .[1, 2, 2, 2, 3], 0, .[0], "C-3 1 .. C01\n... . .. C02|... . .. EE2\n... . .. C03|... . .. D00");

    long: String_Builder;
    rows := NewArray(64, s64,, temp);
    for * rows {
        it.* = 1 + it_index % 50;
        print_to_builder(*long, "% .. C%\n", ifx it_index then "... ." else "C-3 1", formatInt(it.*, base = 16, minimum_digits = 2));
    }
    mod_route("a whole pattern", rows, 0, .[0], builder_to_string(*long,, temp));
    print("Ways through songs\n");
}

require_length :: (label: string, reader: *$Reader, frames: s64) {
    require(reader.frame_count == frames, "% has % frames instead of %", label, reader.frame_count, frames);
    given := read(reader, NewArray(frames * 2 + 200, Reader.Sample,, temp));
    require(given == frames, "% plays % frames instead of %", label, given, frames);
    close(reader);
}

check_speeds :: () {
    CHANGES :: "C-3 1 .. ...\n... . .. F05\n... . .. F96\n... . .. ...|... . .. D00";
    song := Song.{channels = 4, speed = 3, patterns = .[CHANGES], instruments = .[STEADY]};
    reader := open_mod(song);
    require_length("a MOD file with three speeds", *reader, (6 * 960 + 2) + (5 * 960 + 2) + 2 * (5 * 800 + 2));

    song.patterns = .["C-4 1 .. ...\n... . .. F05\n... . .. F96\n... . .. ...\n... . .. ..."];
    with_reset := open_xm(song);
    require_length("an XM file with three speeds", *with_reset, 3 * 960 + 5 * 960 + 2 * 5 * 800 + 3 * 960);

    song.beats = 130;
    song.patterns = .["C-4 1 .. ...|... . .. EEF"];
    uneven := open_xm(song, 44100);
    TICKS :: 3 * 16;
    expected := TICKS * 44100 / (130 * 0.4);
    require(abs(uneven.frame_count - expected) < 1, "% ticks have % frames instead of %",
        TICKS, uneven.frame_count, expected);
    close(*uneven);
    print("Speeds\n");
}

lively_song :: () -> Song #expand {
    bell := Instrument.{
        samples = .[.{data = sine_wave(800, 8), loop = .FORWARD, loop_start = 200, loop_end = 800, panning = 200}],
        volume = .{points = .[.[0, 64], .[8, 40], .[20, 0]], loop_start = 0, loop_end = 1},
        panning = .{points = .[.[0, 10], .[12, 60]]},
        vibrato = .[3, 4, 6, 20],
        fade = 900
    };
    return .{
        channels = 4,
        speed = 4,
        orders = .[0, 1],
        restart = 1,
        patterns = .[
            "C-3 1 .. 437|E-3 2 .. 047|... . .. E43|C-3 1 .. ...\n... . .. 400|... . .. 037|G-3 1 .. 47A|... . .. E60\n... . .. 7A6|A-3 2 .. A04|... . .. 400|... . .. E61\n... . .. ...|... . .. D00",
            "C-2 2 .. 305|off . .. ...|E-3 1 .. 204|D-3 2 .. E93\n... . .. 300|C#3 1 .. C20|... . .. 6A0|... . .. EC2\n... . .. 103|... . .. ...|... . .. E73|... . .. D00"
        ],
        instruments = .[bell, .{samples = .[.{data = sine_wave(600, 3), loop = .PING_PONG, loop_start = 100, loop_end = 520, relative_note = 12}]}]
    };
}

check_independence :: (label: string, first: *$Reader, second: *Reader) {
    COUNT :: 120007;
    whole := hear(first, COUNT);
    restart(first);
    SIZES :: s64.[1, 7, 512, 3001, 12800];
    pieces: [..] Reader.Sample;
    pieces.allocator = temp;
    while pieces.count < COUNT * 2 {
        size := min(SIZES[pieces.count % SIZES.count], COUNT - pieces.count / 2);
        array_add(*pieces, ..hear(first, size));
        hear(second, 700);
    }
    for whole require(it == pieces[it_index], "% gives % and later % at frame %", label, it, pieces[it_index], it_index / 2);
    require(first.frame_count == second.frame_count && first.frame_count * 2 < COUNT, "% has % frames", label, first.frame_count);
    close(first);
    close(second);
}

check_readers :: () {
    song := lively_song();
    a, b := open_xm(song), open_xm(song);
    check_independence("an XM file", *a, *b);
    c, d := open_mod(song), open_mod(song);
    check_independence("a MOD file", *c, *d);
    print("Two readers of one file\n");
}

refuse_xm :: (reason: string, bytes: [] u8) {
    reader, error := xm.open(bytes, RATE);
    require(contains(error, reason), "the reason for \"%\" is \"%\"", reason, error);
    require(!reader.voices, "a refused XM file leaves something behind");
}

refuse_mod :: (reason: string, bytes: [] u8) {
    reader, error := mod.open(bytes);
    require(contains(error, reason), "the reason for \"%\" is \"%\"", reason, error);
    require(!reader.voices, "a refused MOD file leaves something behind");
}

changed :: (bytes: [] u8, place: s64, value: u8) -> [] u8 {
    copy := array_copy(bytes,, temp);
    copy[place] = value;
    return copy;
}

check_refusals :: () {
    song := lively_song();
    file := xm_file(song);
    refuse_xm("does not start", .[]);
    refuse_xm("does not start", cast([] u8) "Extended Module");
    refuse_xm("1.04", changed(file, 58, 3));
    refuse_xm("plays 0 patterns", changed(file, 64, 0));
    refuse_xm("0 channels", changed(file, 68, 0));
    refuse_xm("200 channels", changed(file, 68, 200));
    refuse_xm("0 beats", changed(file, 78, 0));
    refuse_xm("plays pattern 9", changed(file, 80, 9));
    refuse_xm("Pattern 0", changed(file, 341, 0));
    for file.count / 3..file.count - 1 {
        if it % 97 && it < file.count - 3 continue;
        _, error := xm.open(array_view(file, 0, it), RATE);
        require(contains(error, "cut short"), "an XM file with % of % bytes gives \"%\"", it, file.count, error);
    }

    endless := Song.{channels = 4, patterns = .["C-3 1 .. ...|... . .. E60\n... . .. ...|... . .. E61\n... . .. ...|... . .. E61"], instruments = .[STEADY]};
    refuse_xm("does not end", xm_file(endless));
    refuse_mod("does not end", mod_file(endless, "M.K."));

    old := open_mod(song, "");
    require(old.module.channel_count == 4, "a file with 15 samples has % channels", old.module.channel_count);
    close(*old);
    signed := mod_file(song, "M.K.");
    refuse_mod("does not start", .[]);
    refuse_mod("does not start", changed(signed, 1080, #char "?"));
    refuse_mod("plays 0 patterns", changed(signed, 950, 0));
    refuse_mod("plays 129 patterns", changed(signed, 950, 129));
    refuse_mod("plays pattern 200", changed(signed, 990, 200));
    refuse_mod("cut short", array_view(signed, 0, signed.count - 1));
    refuse_mod("cut short", array_view(signed, 0, 1084));
    print("Refusals\n");
}

damaged :: (bytes: [] u8, random: *Random_State) -> [] u8 {
    copy := array_copy(bytes,, temp);
    HEADERS :: 1200;
    for 1..1 + random_get(random) % 6 {
        range := ifx random_get(random) % 2 then min(HEADERS, copy.count) else copy.count;
        copy[random_get(random) % cast(u64) range] = cast,trunc(u8) random_get(random);
    }
    if random_get(random) % 8 return copy;
    return array_view(copy, 0, cast(s64) (random_get(random) % cast(u64) copy.count));
}

play_damaged :: (format: string, files: [][] u8, $open: (bytes: [] u8) -> ($Reader, string)) {
    COUNT :: 3000;
    random: Random_State;
    random_seed(*random, 139);
    played := 0;
    longest_open, longest_play: Apollo_Time;
    for 1..COUNT {
        mark := get_temporary_storage_mark();
        defer set_temporary_storage_mark(mark);
        bytes := damaged(files[it % files.count], *random);
        before := current_time_monotonic();
        reader, error := open(bytes);
        opened := current_time_monotonic();
        longest_open = max(longest_open, opened - before);
        if error continue;
        hear(*reader, RATE);
        longest_play = max(longest_play, current_time_monotonic() - opened);
        close(*reader);
        played += 1;
    }
    print("% damaged % files: % play, opening takes up to % ms and a second of sound up to % ms\n", COUNT, format, played,
        to_float64_seconds(longest_open) * 1000, to_float64_seconds(longest_play) * 1000);
    require(played > COUNT / 20 && played < COUNT, "% of % damaged files play", played, COUNT);
}

open_at_rate :: (bytes: [] u8) -> xm.Reader, string {
    reader, error := xm.open(bytes, RATE);
    return reader, error;
}

check_damage :: () {
    song := lively_song();
    amiga := song;
    amiga.uses_amiga_periods = true;
    play_damaged("XM", .[xm_file(song), xm_file(amiga)], open_at_rate);
    play_damaged("MOD", .[mod_file(song, "M.K."), mod_file(song, "")], mod.open);
}

live_allocations :: () -> s64 {
    report := make_leak_report(.{scan_global_memory_to_remove_leaks = false, scan_leaks_to_combine = false});
    defer deinit(*report);
    count: s64;
    for report.sorted_summaries count += it.count;
    return count;
}

main :: () {
    reset_temporary_storage();
    before := live_allocations();
    check_xm_samples();
    check_mod_samples();
    check_routes();
    check_speeds();
    check_readers();
    check_refusals();
    check_damage();
    reset_temporary_storage();
    require(live_allocations() == before, "% blocks of memory stay behind", live_allocations() - before);
    print("PASS modules\n");
}
