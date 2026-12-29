#scope_module

play_note :: (reader: *Reader, voice: *Voice, note: Note) {
    period := change_note(reader, voice, note);
    start_effect(voice, note, period);
}

#scope_file

LOWEST_PERIOD :: 113;
HIGHEST_FINE_PERIOD :: 856;

change_note :: (reader: *Reader, voice: *Voice, note: Note) -> target_period: s64 {
    if !note.period && !note.sample return 0;
    if note.sample && note.sample <= MOST_SAMPLES voice.sample = note.sample - 1;
    sample := *reader.module.samples[voice.sample];
    voice.data = sample.data;
    voice.has_loop = sample.loop_size > 2;
    voice.loop_start = sample.loop_start;
    voice.end = ifx voice.has_loop then sample.loop_start + sample.loop_size else sample.data.count;
    voice.arpeggio_shift = 0;
    if note.effect != .VIBRATO && note.effect != .VIBRATO_AND_VOLUME {
        voice.vibrato_shift = 0;
        voice.vibrato_place = 0;
    }
    if note.sample && note.effect != .SLIDE_AND_VOLUME {
        voice.volume = sample.volume;
        voice.volume_slide = 0;
    }
    if !note.period return 0;
    period := tuned(note.period, sample.finetune);
    if note.effect == .SLIDE_TO_NOTE || note.effect == .SLIDE_AND_VOLUME return period;
    voice.place = 0;
    voice.period = xx period;
    return 0;
}

tuned :: (period: s64, finetune: u8) -> s64 {
    if !finetune return period;
    return period_at(place_of(period) + ifx finetune < 8 then finetune else cast(s64) finetune - 16);
}

start_effect :: (voice: *Voice, note: Note, target_period: s64) {
    parameter := note.parameter;
    voice.effect = note.effect;
    voice.parameter = parameter;
    if target_period voice.target_period = target_period;
    if note.effect == {
        case .ARPEGGIO;           start_arpeggio(voice, parameter);
        case .SLIDE_TO_NOTE;      if parameter voice.slide_speed = parameter;
        case .VIBRATO;
            if parameter & 0x0f voice.vibrato = (voice.vibrato & 0xf0) | (parameter & 0x0f);
            if parameter & 0xf0 voice.vibrato = (voice.vibrato & 0x0f) | (parameter & 0xf0);
        case .SLIDE_AND_VOLUME;   #through;
        case .VIBRATO_AND_VOLUME; if parameter voice.volume_slide = parameter;
        case .SAMPLE_OFFSET;      voice.place = (cast(s64) parameter * 256) << PLACE_BITS;
        case .VOLUME_SLIDE;       voice.volume_slide = parameter;
        case .VOLUME;             voice.volume = parameter;
        case .EXTENDED;           start_extended_effect(voice, parameter >> 4, parameter & 0xf);
    }
}

start_arpeggio :: (voice: *Voice, parameter: u8) {
    if !parameter return;
    place := place_of(voice.period);
    voice.arpeggio_step = 0;
    voice.arpeggio[0] = voice.period;
    voice.arpeggio[1] = period_at(min(place + (parameter >> 4) * FINE_STEPS, LAST_PLACE));
    voice.arpeggio[2] = period_at(min(place + (parameter & 0xf) * FINE_STEPS, LAST_PLACE));
}

start_extended_effect :: (voice: *Voice, effect: u8, parameter: u8) {
    if effect == {
        case 0x1;
            voice.period -= parameter;
            if voice.period < LOWEST_PERIOD voice.period = LOWEST_PERIOD;
        case 0x2;
            voice.period += parameter;
            if voice.period > HIGHEST_FINE_PERIOD voice.period = HIGHEST_FINE_PERIOD;
        case 0xa;
            voice.volume += parameter;
            if voice.volume > 64 voice.volume = 64;
        case 0xb;
            voice.volume -= parameter;
            if voice.volume > 200 voice.volume = 0;
        case 0xc;
            if !parameter voice.volume = 0;
    }
}
