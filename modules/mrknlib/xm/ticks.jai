#scope_module

run_tick :: (reader: *Reader, voice: *Voice) {
    slot := voice.slot;
    advance_envelopes(voice);
    advance_auto_vibrato(reader, voice);
    if voice.in_arpeggio && !(slot.effect == .ARPEGGIO && slot.parameter) set_arpeggio(reader, voice, false, 0);
    if voice.in_vibrato && !has_vibrato(slot) {
        voice.in_vibrato = false;
        voice.vibrato_offset = 0;
        update_step(reader, voice);
    }
    run_volume_column(reader, voice);
    run_effect(reader, voice);
    set_targets(voice);
}

#scope_file

#import "Basic";
#import "Math";

RETRIGGER_FACTORS :: float32.[1, 1, 1, 1, 1, 1, 0.6666667, 0.5, 1, 1, 1, 1, 1, 1, 1.5, 2];
RETRIGGER_CHANGES :: float32.[0, -1, -2, -4, -8, -16, 0, 0, 0, 1, 2, 4, 8, 16, 0, 0];

advance_envelopes :: (voice: *Voice) {
    if !voice.instrument return;
    volume := *voice.instrument.volume_envelope;
    if volume.is_on {
        if !voice.is_held voice.fade_volume = max(voice.fade_volume - cast(float32) voice.instrument.fade / 65536, 0);
        advance_envelope(volume, *voice.volume_ticks, *voice.envelope_volume, voice.is_held);
    }
    panning := *voice.instrument.panning_envelope;
    if panning.is_on advance_envelope(panning, *voice.panning_ticks, *voice.envelope_panning, voice.is_held);
}

advance_envelope :: (envelope: *Envelope, ticks: *u16, value: *float32, is_held: bool) {
    points := *envelope.points;
    if envelope.count == 0 return;
    if envelope.count == 1 {
        value.* = min(cast(float32) points.*[0].value / 64, 1);
        return;
    }
    if envelope.has_loop && ticks.* >= points.*[envelope.loop_end].tick {
        ticks.* -= points.*[envelope.loop_end].tick - points.*[envelope.loop_start].tick;
    }
    for 1..envelope.count - 1 {
        before := points.*[it - 1];
        after := points.*[it];
        if before.tick <= ticks.* && after.tick >= ticks.* {
            value.* = value_between(before, after, ticks.*) / 64;
            break;
        }
    }
    if !is_held || !envelope.has_sustain || ticks.* != points.*[envelope.sustain].tick ticks.* += 1;
}

value_between :: (before: Point, after: Point, tick: u16) -> float32 {
    if tick <= before.tick return cast(float32) before.value;
    if tick >= after.tick return cast(float32) after.value;
    share := cast(float32) (tick - before.tick) / cast(float32) (after.tick - before.tick);
    return cast(float32) before.value * (1 - share) + cast(float32) after.value * share;
}

advance_auto_vibrato :: (reader: *Reader, voice: *Voice) {
    instrument := voice.instrument;
    if !instrument || !instrument.vibrato_depth return;
    sweep: float32 = 1;
    if voice.auto_vibrato_ticks < instrument.vibrato_sweep {
        sweep = cast(float32) voice.auto_vibrato_ticks / cast(float32) instrument.vibrato_sweep;
    }
    step := (cast(s64) voice.auto_vibrato_ticks * instrument.vibrato_rate) >> 2;
    voice.auto_vibrato_ticks += 1;
    voice.auto_vibrato_offset = 0.25 * wave_at(reader, instrument.vibrato, step) * cast(float32) instrument.vibrato_depth / 15 * sweep;
    update_step(reader, voice);
}

has_vibrato :: (slot: *Slot) -> bool {
    return slot.effect == .VIBRATO || slot.parameter == 6 || slot.volume >> 4 == 0xb;
}

run_volume_column :: (reader: *Reader, voice: *Voice) {
    column := voice.slot.volume;
    value := column & 0xf;
    is_first := !reader.song.tick;
    if column >> 4 == {
        case 0x1; #through;
        case 0x2; #through;
        case 0x3; #through;
        case 0x4; voice.volume = cast(float32) (column - 0x10) / 64;
        case 0x5; if !value voice.volume = 1;
        case 0x6; #through;
        case 0x8; change_volume(voice, value);
        case 0x7; #through;
        case 0x9; change_volume(voice, value << 4);
        case 0xa; voice.vibrato.parameter = (voice.vibrato.parameter & 0x0f) | (value << 4);
        case 0xb;
            voice.in_vibrato = false;
            shake_pitch(reader, voice);
        case 0xc; if is_first voice.panning = cast(float32) value / 15;
        case 0xd; change_panning(voice, value);
        case 0xe; change_panning(voice, value << 4);
        case 0xf;
            if is_first remember(*voice.slide_to_note, (value << 4) | value);
            slide_to_note(reader, voice);
    }
}

run_effect :: (reader: *Reader, voice: *Voice) {
    song := *reader.song;
    slot := voice.slot;
    if slot.effect == {
        case .ARPEGGIO; if slot.parameter run_arpeggio(reader, voice);
        case .EXTENDED; run_extended_effect(reader, voice);
        case .KEY_OFF;  if song.tick == slot.parameter release(voice);
    }
    if !song.tick return;
    if slot.effect == {
        case .SLIDE_UP;      slide_pitch(reader, voice, -cast(s64) voice.slide_up);
        case .SLIDE_DOWN;    slide_pitch(reader, voice, voice.slide_down);
        case .SLIDE_TO_NOTE; slide_to_note(reader, voice);
        case .VIBRATO;
            voice.in_vibrato = true;
            shake_pitch(reader, voice);
        case .SLIDE_AND_VOLUME;
            slide_to_note(reader, voice);
            change_volume(voice, voice.volume_slide);
        case .VIBRATO_VOLUME;
            voice.in_vibrato = true;
            shake_pitch(reader, voice);
            change_volume(voice, voice.volume_slide);
        case .TREMOLO;           voice.tremolo_volume = -oscillate(reader, *voice.tremolo);
        case .VOLUME_SLIDE;      change_volume(voice, voice.volume_slide);
        case .SONG_VOLUME_SLIDE; change_song_volume(song, voice.song_volume_slide);
        case .PANNING_SLIDE;     change_panning(voice, voice.panning_slide);
        case .RETRIGGER;         run_retrigger(reader, voice);
        case .TREMOR;
            on := voice.tremor >> 4;
            off := voice.tremor & 0xf;
            voice.is_silenced = (song.tick - 1) % (on + off + 2) > on;
    }
}

run_extended_effect :: (reader: *Reader, voice: *Voice) {
    tick := reader.song.tick;
    parameter := voice.slot.parameter & 0xf;
    if voice.slot.parameter >> 4 == {
        case 0x9;
            if !tick || !parameter || tick % parameter return;
            trigger(reader, voice);
            advance_envelopes(voice);
        case 0xc;
            if tick == parameter voice.volume = 0;
        case 0xd;
            if tick != parameter return;
            play_slot(reader, voice);
            advance_envelopes(voice);
    }
}

run_arpeggio :: (reader: *Reader, voice: *Voice) {
    high := voice.slot.parameter >> 4;
    low := voice.slot.parameter & 0xf;
    tick := reader.song.tick;
    lead := reader.song.ticks_per_row % 3;
    if tick < lead {
        is_high := lead == 2 && tick == 1;
        set_arpeggio(reader, voice, is_high, ifx is_high then high else 0);
        return;
    }
    if (tick - lead) % 3 == {
        case 0; set_arpeggio(reader, voice, false, 0);
        case 1; set_arpeggio(reader, voice, true, low);
        case 2; set_arpeggio(reader, voice, true, high);
    }
}

set_arpeggio :: (reader: *Reader, voice: *Voice, is_on: bool, offset: u8) {
    voice.in_arpeggio = is_on;
    voice.arpeggio_offset = offset;
    update_step(reader, voice);
}

shake_pitch :: (reader: *Reader, voice: *Voice) {
    voice.vibrato_offset = 2 * oscillate(reader, *voice.vibrato);
    update_step(reader, voice);
}

run_retrigger :: (reader: *Reader, voice: *Voice) {
    interval := voice.retrigger & 0xf;
    if !interval || reader.song.tick % interval return;
    change := voice.retrigger >> 4;
    volume := voice.volume * RETRIGGER_FACTORS[change] + RETRIGGER_CHANGES[change];
    trigger(reader, voice);
    voice.volume = clamp(volume, 0, 1);
}

change_song_volume :: (song: *Song, parameter: u8) {
    up := parameter >> 4;
    down := parameter & 0xf;
    if up && down return;
    if up song.volume = min(song.volume + cast(float32) up / 64, 1);
    else  song.volume = max(song.volume - cast(float32) down / 64, 0);
}

set_targets :: (voice: *Voice) {
    side := cast(float64) (voice.envelope_panning - 0.5) * (0.5 - abs(cast(float64) (voice.panning - 0.5)));
    voice.target_panning = cast(float32) (cast(float64) voice.panning + side * 2);
    volume := clamp(voice.volume + voice.tremolo_volume, 0, 1);
    voice.target_volume = ifx voice.is_silenced then 0.0 else volume * (voice.fade_volume * voice.envelope_volume);
}
