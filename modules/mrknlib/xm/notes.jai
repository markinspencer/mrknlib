#scope_module

play_slot :: (reader: *Reader, voice: *Voice) {
    change_instrument(reader, voice);
    change_note(reader, voice);
    start_effect(reader, voice);
}

Keep :: enum_flags u8 {
    PLACE;
    VOLUME;
    PERIOD;
}

trigger :: (reader: *Reader, voice: *Voice, keep: Keep = 0) {
    if !(keep & .PLACE) voice.place = 0;
    if voice.sample {
        if !(keep & .VOLUME) voice.volume = voice.sample.volume;
        voice.panning = voice.sample.panning;
    }
    voice.is_held = true;
    voice.fade_volume = 1;
    voice.envelope_volume = 1;
    voice.envelope_panning = 0.5;
    voice.volume_ticks = 0;
    voice.panning_ticks = 0;
    voice.vibrato_offset = 0;
    voice.tremolo_volume = 0;
    voice.is_silenced = false;
    voice.auto_vibrato_ticks = 0;
    if !voice.vibrato.keeps_running voice.vibrato.ticks = 0;
    if !voice.tremolo.keeps_running voice.tremolo.ticks = 0;
    if keep & .PERIOD return;
    voice.period = period_of(*reader.module, voice.note);
    update_step(reader, voice);
}

release :: (voice: *Voice) {
    voice.is_held = false;
    if !voice.instrument || !voice.instrument.volume_envelope.is_on voice.volume = 0;
}

change_volume :: (voice: *Voice, parameter: u8) {
    voice.volume += cast(float32) (parameter >> 4) / 64;
    voice.volume -= cast(float32) (parameter & 0xf) / 64;
}

change_panning :: (voice: *Voice, parameter: u8) {
    voice.panning += cast(float32) (parameter >> 4) / 255;
    voice.panning -= cast(float32) (parameter & 0xf) / 255;
}

is_delayed :: (slot: *Slot) -> bool {
    return slot.effect == .EXTENDED && slot.parameter >> 4 == 0xd;
}

remember :: (memory: *u8, value: u8) {
    if value memory.* = value;
}

#scope_file

#import "Basic";

KEY_OFF :: NOTES + 1;

change_instrument :: (reader: *Reader, voice: *Voice) {
    number := voice.slot.instrument;
    if !number return;
    if slides_to_note(voice) {
        trigger(reader, voice, .PERIOD | .PLACE);
    } else if number > reader.module.instruments.count {
        voice.volume = 0;
        voice.instrument = null;
        voice.sample = null;
    } else {
        voice.instrument = *reader.module.instruments[number - 1];
        if !voice.slot.note && voice.sample trigger(reader, voice, .PLACE);
    }
}

change_note :: (reader: *Reader, voice: *Voice) {
    note := voice.slot.note;
    if note == KEY_OFF release(voice);
    if !note || note > NOTES return;
    if slides_to_note(voice) {
        voice.note = tuned(voice, voice.sample.tuning);
        voice.target_period = period_of(*reader.module, voice.note);
        return;
    }
    instrument := voice.instrument;
    if !instrument || instrument.sample_of_note[note - 1] >= instrument.samples.count {
        voice.volume = 0;
        return;
    }
    if !voice.sample || voice.place < 0 {
        voice.left = 0;
        voice.right = 0;
    }
    voice.sample = *instrument.samples[instrument.sample_of_note[note - 1]];
    voice.note = tuned(voice, voice.sample.tuning);
    voice.played_note = voice.note;
    trigger(reader, voice, ifx voice.slot.instrument then 0 else .VOLUME);
}

slides_to_note :: (voice: *Voice) -> bool {
    slot := voice.slot;
    has_slide := slot.effect == .SLIDE_TO_NOTE || slot.effect == .SLIDE_AND_VOLUME || slot.volume >> 4 == 0xf;
    return has_slide && voice.instrument && voice.sample;
}

tuned :: (voice: *Voice, tuning: float32) -> float32 {
    return cast(float32) (voice.slot.note + voice.sample.relative_note) + tuning - 1;
}

start_effect :: (reader: *Reader, voice: *Voice) {
    parameter := voice.slot.parameter;
    if voice.slot.effect == {
        case .SLIDE_UP;          remember(*voice.slide_up, parameter);
        case .SLIDE_DOWN;        remember(*voice.slide_down, parameter);
        case .SLIDE_TO_NOTE;     remember(*voice.slide_to_note, parameter);
        case .VIBRATO;           set_speed_and_depth(*voice.vibrato, parameter);
        case .SLIDE_AND_VOLUME;  #through;
        case .VIBRATO_VOLUME;    #through;
        case .VOLUME_SLIDE;      remember(*voice.volume_slide, parameter);
        case .TREMOLO;           set_speed_and_depth(*voice.tremolo, parameter);
        case .PANNING;           voice.panning = cast(float32) parameter / 255;
        case .SAMPLE_OFFSET;     go_to_offset(voice, parameter);
        case .VOLUME;            voice.volume = cast(float32) min(parameter, 64) / 64;
        case .EXTENDED;          start_extended_effect(reader, voice, parameter >> 4, parameter & 0xf);
        case .SONG_VOLUME_SLIDE; remember(*voice.song_volume_slide, parameter);
        case .ENVELOPE_PLACE;
            voice.volume_ticks = parameter;
            voice.panning_ticks = parameter;
        case .PANNING_SLIDE;     remember(*voice.panning_slide, parameter);
        case .RETRIGGER;
            if parameter & 0xf0 voice.retrigger = parameter;
            else if parameter   voice.retrigger = (voice.retrigger & 0xf0) | parameter;
        case .TREMOR;            remember(*voice.tremor, parameter);
        case .EXTRA_FINE_SLIDE;  start_extra_fine_slide(reader, voice, parameter >> 4, parameter & 0xf);
    }
}

start_extended_effect :: (reader: *Reader, voice: *Voice, effect: u8, parameter: u8) {
    if effect == {
        case 0x1;
            remember(*voice.fine_slide_up, parameter);
            slide_pitch(reader, voice, -cast(s64) voice.fine_slide_up);
        case 0x2;
            remember(*voice.fine_slide_down, parameter);
            slide_pitch(reader, voice, voice.fine_slide_down);
        case 0x4;
            set_waveform(*voice.vibrato, parameter);
        case 0x5;
            if !voice.slot.note || voice.slot.note > NOTES || !voice.sample return;
            voice.note = tuned(voice, cast(float32) (cast(s64) parameter - 8) / 8);
            voice.period = period_of(*reader.module, voice.note);
            update_step(reader, voice);
        case 0x7;
            set_waveform(*voice.tremolo, parameter);
        case 0xa;
            remember(*voice.fine_volume_slide, parameter);
            change_volume(voice, voice.fine_volume_slide << 4);
        case 0xb;
            remember(*voice.fine_volume_slide, parameter);
            change_volume(voice, voice.fine_volume_slide);
        case 0xd;
            if voice.slot.note || voice.slot.instrument return;
            if parameter voice.note = voice.played_note;
            trigger(reader, voice, ifx parameter then .VOLUME else .VOLUME | .PERIOD | .PLACE);
    }
}

start_extra_fine_slide :: (reader: *Reader, voice: *Voice, direction: u8, parameter: u8) {
    if direction == {
        case 1;
            remember(*voice.extra_fine_slide_up, parameter);
            slide_pitch(reader, voice, -cast(s64) voice.extra_fine_slide_up);
        case 2;
            remember(*voice.extra_fine_slide_down, parameter);
            slide_pitch(reader, voice, voice.extra_fine_slide_down);
    }
}

go_to_offset :: (voice: *Voice, parameter: u8) {
    sample := voice.sample;
    if !sample return;
    offset := (cast(s64) parameter) << ifx sample.has_16_bits then 7 else 8;
    end := ifx sample.loop == .NONE then sample.left.count else sample.loop_end;
    if offset < end voice.place = cast(float32) offset;
    else if sample.loop == .NONE voice.place = -1;
    else voice.place -= cast(float32) (sample.loop_end - sample.loop_start);
}
