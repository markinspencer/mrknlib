#import "Basic";
#import "Math";
#load "module_songs.jai";
Raylib :: #import "Extensions/Raylib";

RATE :: 48000;
TICK :: RATE / 50;
RAMP :: 128;
PASSES :: 2;
MOST_LEAD :: 6000;
ROUNDED :: 0.00002;
LONGEST_WAIT :: 30.0;

Frame :: [2] float32;

heard: [] Frame;
heard_count: s64;

require :: (condition: bool, format: string, args: ..Any) {
    if condition return;
    print("FAIL %\n", tprint(format, ..args));
    exit(1);
}

record :: (buffer_data: *void, frames: u32) #c_call {
    room := heard.count - heard_count;
    count := ifx cast(s64) frames < room then cast(s64) frames else room;
    memcpy(heard.data + heard_count, buffer_data, count * size_of(Frame));
    heard_count += count;
}

play_in_raylib :: (name: string, type: *u8, bytes: [] u8, frames: s64) -> [] Frame, length: s64 {
    music := Raylib.LoadMusicStreamFromMemory(type, bytes.data, cast(s32) bytes.count);
    require(Raylib.IsMusicValid(music), "raylib does not load %", name);
    heard = NewArray(frames, Frame,, temp);
    heard_count = 0;
    Raylib.AttachAudioStreamProcessor(music.stream, record);
    Raylib.PlayMusicStream(music);
    began := seconds_since_init();
    while heard_count < heard.count {
        Raylib.UpdateMusicStream(music);
        sleep_milliseconds(5);
        require(seconds_since_init() - began < LONGEST_WAIT, "raylib gives only % of % frames of %", heard_count, heard.count, name);
    }
    Raylib.DetachAudioStreamProcessor(music.stream, record);
    Raylib.UnloadMusicStream(music);
    return heard, music.frameCount;
}

difference :: (ours: [] Frame, theirs: [] Frame, frame: s64) -> float64 {
    return max(abs(ours[frame][0] - theirs[frame][0]), abs(ours[frame][1] - theirs[frame][1]));
}

equal_frames :: (ours: [] Frame, theirs: [] Frame) -> s64 {
    for RAMP..ours.count - 1 if difference(ours, theirs, it) > ROUNDED return it;
    return ours.count;
}

compare :: (name: string, ours: [] Frame, theirs: [] Frame) {
    most_equal, lead := -1, 0;
    for 0..MOST_LEAD {
        equal := equal_frames(ours, array_view(theirs, it, ours.count));
        if equal <= most_equal continue;
        most_equal = equal;
        lead = it;
    }
    reference := array_view(theirs, lead, ours.count);
    require(most_equal == ours.count, "% differs from raylib at frame % of %: % instead of %",
        name, most_equal, ours.count, ours[min(most_equal, ours.count - 1)], reference[min(most_equal, ours.count - 1)]);
    most, loudest: float64;
    for RAMP..ours.count - 1 {
        most = max(most, difference(ours, reference, it));
        loudest = max(loudest, cast(float64) abs(ours[it][0]));
    }
    require(loudest > 0.1, "% is almost silent", name);
    print("%: % frames, most difference %, raylib starts % frames later\n", name, ours.count, most, lead);
}

compare_xm :: (name: string, song: Song) {
    bytes := xm_file(song);
    reader, error := xm.open(bytes, RATE);
    require(!error, "%: %", name, error);
    ours: [] Frame;
    ours.count = reader.frame_count * PASSES;
    ours.data = xx hear(*reader, ours.count).data;
    theirs, length := play_in_raylib(name, ".xm", bytes, ours.count + MOST_LEAD);
    compare(name, ours, theirs);
    require(reader.frame_count == length, "% has % frames instead of %", name, reader.frame_count, length);
    xm.close(*reader);
}

compare_mod :: (name: string, song: Song, ticks_of_last_row: s64) {
    bytes := mod_file(song, "M.K.");
    reader, error := mod.open(bytes);
    require(!error, "%: %", name, error);
    samples := hear(*reader, reader.frame_count * PASSES);
    ours := NewArray(samples.count / 2, Frame,, temp);
    for * ours it.* = .[samples[it_index * 2] / 32768.0, samples[it_index * 2 + 1] / 32768.0];
    theirs, length := play_in_raylib(name, ".mod", bytes, ours.count + MOST_LEAD);
    compare(name, ours, theirs);
    last_row := ticks_of_last_row * FAST_TICK + 2;
    require(reader.frame_count == length - 1 + last_row, "% has % frames and % in raylib", name, reader.frame_count, length);
    mod.close(*reader);
}

noise_wave :: (frames: s64) -> [] s8 {
    samples := NewArray(frames, s8,, temp);
    state: u32 = 139;
    for * samples {
        state = state * 1103515245 + 12345;
        it.* = cast(s8) (cast(s64) ((state >> 16) % 201) - 100);
    }
    return samples;
}

instruments :: () -> [] Instrument #expand {
    tone := Sample.{data = sine_wave(800, 8), loop = .FORWARD, loop_end = 800, panning = 90};
    high := Sample.{data = sine_wave(600, 12), loop = .FORWARD, loop_start = 300, loop_end = 600, panning = 200, relative_note = 5, finetune = -40};
    wide := Sample.{data = sine_wave(900, 6), loop = .FORWARD, loop_start = 150, loop_end = 900, has_16_bits = true, volume = 50, finetune = -35};
    noise := Sample.{data = noise_wave(6000), volume = 40, panning = 140};
    shaped := Instrument.{
        samples = .[wide, high],
        volume = .{points = .[.[0, 20], .[3, 64], .[9, 40], .[20, 50], .[30, 0]], sustain = 2, loop_start = 1, loop_end = 3},
        panning = .{points = .[.[0, 32], .[6, 5], .[14, 60]], loop_start = 0, loop_end = 2},
        fade = 1500,
        vibrato = .[0, 12, 9, 30]
    };
    list := Instrument.[.{samples = .[tone]}, .{samples = .[noise]}, shaped];
    return list;
}

compare_xm_effects :: () {
    PITCH :: #string END
C-4 1 .. 000|E-4 3 .. 000|G-3 1 .. 000
... . .. 105|... . .. 208|C-5 . .. 306
... . .. 100|... . .. 200|... . .. 300
... . .. ...|... . .. ...|... . .. ED2
... . .. E14|... . .. E28|... . .. 502
... . .. E10|... . .. E20|... . .. 500
... . .. X16|... . .. X27|G-3 . F4 ...
... . .. X10|... . .. X20|... . F0 ...
D-4 1 .. E53|F-4 3 .. E5C|C-4 1 .. 340
... . .. 37F|... . .. 1FF|... . .. 2FF
C-6 1 .. 12F|C-2 1 .. 23F|C-4 1 .. ...
END;
    VIBRATO :: #string END
C-4 1 .. 000|E-4 3 .. 000|G-3 1 .. 000
... . .. 437|... . .. 742|... . .. 047
... . .. 400|... . .. 700|... . .. 03C
... . .. 602|... . .. 760|... . .. 0F0
... . .. 630|... . .. E71|... . A5 ...
... . .. E41|G-4 3 .. 758|... . B7 ...
... . .. 45A|... . .. 700|... . B0 ...
C-4 1 .. E42|... . .. E72|... . .. 012
... . .. 48F|C-4 1 .. 74F|... . .. 480
D-4 1 .. E46|D-4 1 .. E76|... . .. 000
... . .. 493|... . .. 793|... . .. 0A5
E-4 1 .. 495|E-4 1 .. 795|... . .. ...
... . .. E40|... . .. E70|... . .. ...
END;
    VOLUME :: #string END
C-4 1 .. 000|E-4 1 .. 000|G-3 2 .. 000
... . .. C20|... . 30 ...|... . .. E92
... . .. A20|... . 68 ...|G-3 2 .. R93
... . .. A00|... . 74 ...|... . .. R00
... . .. ...|... . .. ...|... . .. R02
... . .. A03|... . 8A ...|C-4 1 .. ED2
... . .. EA5|... . 99 ...|C-4 1 .. EC1
... . .. EB9|... . 50 ...|... . 40 T21
... . .. EA0|... . .. G20|... . .. T00
... . .. H20|... . .. H00|... . .. T12
... . .. H04|... . 15 506|C-4 2 .. R62
... . .. H24|... . .. A34|... . .. ...
... . .. G40|... . .. 520|C-4 1 .. R1A
... . .. G20|... . .. F03|... . .. ...
C-4 1 .. ...|... . .. ...|... . .. ...
END;
    PANNING :: #string END
C-4 1 .. 000|E-4 3 .. 000|G-3 2 .. 000
... . .. 810|... . C2 ...|... . .. P30
... . .. 8F0|... . CF ...|... . .. P00
... . .. 880|... . D7 ...|... . .. P05
... . .. PF0|... . E9 ...|G-3 1 C0 P0F
C-4 1 .. 8FF|... . D0 800|... . .. 840
END;
    NOTES :: #string END
C-4 3 .. 000|C-3 3 .. 000|C-4 2 .. 000
E-4 . .. ...|... . .. ...|C-4 2 .. 904
... 3 .. ...|... . .. ...|C-4 2 .. 90F
off . .. ...|... . .. K02|C-4 2 .. 9FF
... . .. ...|... . .. ...|C-4 1 .. 901
G-4 3 .. L05|C-3 3 .. ...|... . .. L10
... . .. ...|... . .. ...|... 2 .. ...
C-5 1 .. ...|off . .. ...|E-4 . .. ...
off . .. ...|D-3 3 .. ED3|off . 30 ...
C-4 3 .. K00|... . .. ...|C-7 2 .. ...
... . .. ...|... . .. ...|C-1 1 .. ...
... . .. ...|... . .. ...|... . .. ...
END;
    FLOW_START :: #string END
C-4 1 .. 000|E-4 3 .. 000|G-3 2 .. 000
D-4 1 .. F03|... . .. ...|... . .. E60
E-4 1 .. F7D|... . .. 105|G-3 2 .. EE2
F-4 1 .. ...|... . .. ...|G-4 2 .. E62
G-4 1 .. ...|... . .. ...|... . .. D02
A-4 1 .. ...|... . .. ...|... . .. ...
END;
    FLOW_END :: #string END
C-5 1 .. ...|... . .. ...|... . .. ...
C-5 1 .. ...|... . .. ...|... . .. ...
D-5 1 .. F05|C-4 3 .. 408|... . .. ...
E-5 1 .. ...|... . .. ...|G-3 2 .. B03
F-5 1 .. ...|... . .. ...|... . .. ...
END;
    song := Song.{channels = 3, speed = 5, instruments = instruments()};
    GROUPS :: string.["pitch", "vibrato, tremolo and arpeggio", "volume", "panning", "notes and envelopes"];
    PATTERNS :: string.[PITCH, VIBRATO, VOLUME, PANNING, NOTES];
    for name: GROUPS {
        song.patterns = .[PATTERNS[it_index]];
        compare_xm(tprint("XM with %", name), song);
    }
    song.uses_amiga_periods = true;
    for 0..1 {
        song.patterns = .[PATTERNS[it]];
        compare_xm(tprint("XM with Amiga periods, %", GROUPS[it]), song);
    }
    song.uses_amiga_periods = false;
    song.patterns = .[FLOW_START, FLOW_END];
    song.orders = .[0, 1, 0, 1];
    song.restart = 1;
    compare_xm("XM with jumps, loops and pauses", song);
}

FAST_TICK :: 48000 * 5 / (250 * 2);

compare_mod_effects :: () {
    PITCH :: #string END
C-2 1 .. F03|E-2 1 .. FFA|G-2 2 .. 000|C-3 1 .. 000
... . .. 105|... . .. 208|C-3 . .. 306|... . .. 047
... . .. 105|... . .. 208|... . .. 300|... . .. 0C7
... . .. E14|... . .. E28|... . .. 502|... . .. 000
... . .. E1F|... . .. E2F|... . .. 5F0|D-3 1 .. E53
... . .. 1FF|... . .. 2FF|G-1 1 .. 300|D-3 1 .. E5C
C-3 3 .. ...|C-1 1 .. ...|C-1 . .. 3FF|B-3 1 .. ...
... . .. ...|... . .. ...|... . .. 3FF|... . .. ...
... . .. ...|... . .. ...|... . .. 13F|... . .. ...
... . .. ...|... . .. ...|... . .. 3FF|... . .. ...
END;
    VIBRATO :: #string END
C-2 1 .. F03|E-2 1 .. FFA|G-2 1 .. 000|C-3 1 .. 000
... . .. 437|... . .. 742|... . .. E41|... . .. E71
... . .. 400|... . .. 700|... . .. 437|... . .. 78F
... . .. 602|... . .. 78F|... . .. 4FF|... . .. 700
... . .. 630|... . .. 700|... . .. E42|... . .. E72
C-3 1 .. 48F|... . .. 7FF|... . .. 45A|... . .. 74A
END;
    VOLUME :: #string END
C-2 1 .. F03|E-2 1 .. FFA|G-2 2 .. 000|C-3 1 .. 000
... . .. C20|... . .. A20|... . .. E92|C-3 1 .. ED2
... . .. C40|... . .. A05|G-2 2 .. E91|C-3 1 .. EC1
... . .. EA5|... . .. A0F|... . .. ...|... 1 .. EC0
... . .. A34|... . .. ...|... . .. ...|... . .. ...
... . .. C05|... . .. ...|... . .. ...|... . .. ...
... . .. EBF|... . .. ...|... . .. ...|... . .. ...
... . .. EB9|... . .. AF0|G-2 1 .. 808|C-3 3 .. ...
... 1 .. ...|E-2 2 .. ...|... . .. 8FF|... 2 .. ...
END;
    FLOW_START :: #string END
C-2 1 .. F03|E-2 1 .. FFA|G-2 2 .. 000|C-3 1 .. 000
D-2 1 .. E60|... . .. ...|... . .. ...|... . .. ...
E-2 1 .. ...|G-2 1 .. EE2|... . .. ...|... . .. ...
F-2 1 .. E62|... . .. ...|G-2 2 .. ...|... . .. ...
G-2 1 .. F05|... . .. ...|... . .. ...|... . .. D03
END;
    song := Song.{channels = 4, instruments = instruments()};
    GROUPS :: string.["pitch", "vibrato, tremolo and arpeggio", "volume and notes"];
    for name: GROUPS {
        PATTERNS :: string.[PITCH, VIBRATO, VOLUME];
        song.patterns = .[PATTERNS[it_index]];
        compare_mod(tprint("MOD with %", name), song, 3);
    }
    song.patterns = .[FLOW_START, VOLUME];
    song.orders = .[0, 1];
    compare_mod("MOD with jumps, loops and pauses", song, 5);
}

main :: () {
    Raylib.SetTraceLogLevel(Raylib.LOG_WARNING);
    Raylib.InitAudioDevice();
    require(Raylib.IsAudioDeviceReady(), "raylib opens no audio device");
    Raylib.SetMasterVolume(0);
    Raylib.SetAudioStreamBufferSizeDefault(RATE / 2);
    compare_xm_effects();
    compare_mod_effects();
    Raylib.CloseAudioDevice();
    print("PASS modules_raylib\n");
}
