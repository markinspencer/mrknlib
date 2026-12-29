#scope_module

Voice :: struct {
    slot: *Slot;
    instrument: *Instrument;
    sample: *Sample;

    note: float32;
    played_note: float32;
    period: float32;
    target_period: float32;
    step: float32;
    place: float32;
    left, right: float32;

    volume: float32 = 1;
    panning: float32 = 0.5;
    is_held: bool;
    fade_volume: float32 = 1;
    envelope_volume: float32 = 1;
    envelope_panning: float32 = 0.5;
    volume_ticks: u16;
    panning_ticks: u16;

    arpeggio_offset: u8;
    in_arpeggio: bool;
    vibrato: Oscillator;
    in_vibrato: bool;
    vibrato_offset: float32;
    auto_vibrato_ticks: u16;
    auto_vibrato_offset: float32;
    tremolo: Oscillator;
    tremolo_volume: float32;
    is_silenced: bool;

    slide_up, slide_down, slide_to_note: u8;
    fine_slide_up, fine_slide_down: u8;
    extra_fine_slide_up, extra_fine_slide_down: u8;
    volume_slide, fine_volume_slide, song_volume_slide, panning_slide: u8;
    retrigger: u8;
    tremor: u8;

    heard_volume: float32;
    heard_panning: float32 = 0.5;
    target_volume: float32;
    target_panning: float32;
}

Oscillator :: struct {
    waveform: Waveform;
    keeps_running: bool;
    parameter: u8;
    ticks: u16;
}

wave_at :: (reader: *Reader, waveform: Waveform, step: s64) -> float32 {
    LENGTH :: 0x40;
    HALF :: 0x20;
    place := cast(float32) (step % LENGTH);
    if waveform == {
        case .SINE;      return -sin(2.0 * 3.141592 * place / LENGTH);
        case .RAMP_DOWN; return (HALF - place) / HALF;
        case .SQUARE;    return ifx place >= HALF then 1.0 else -1.0;
        case .RANDOM;    return next_random(reader);
        case .RAMP_UP;   return (place - HALF) / HALF;
    }
    return 0;
}

oscillate :: (reader: *Reader, oscillator: *Oscillator) -> float32 {
    step := cast(s64) oscillator.ticks * (oscillator.parameter >> 4);
    oscillator.ticks += 1;
    return wave_at(reader, oscillator.waveform, step) * cast(float32) (oscillator.parameter & 0xf) / 15;
}

set_waveform :: (oscillator: *Oscillator, parameter: u8) {
    oscillator.waveform = xx (parameter & 3);
    oscillator.keeps_running = (parameter & 4) != 0;
}

set_speed_and_depth :: (oscillator: *Oscillator, parameter: u8) {
    if parameter & 0x0f oscillator.parameter = (oscillator.parameter & 0xf0) | (parameter & 0x0f);
    if parameter & 0xf0 oscillator.parameter = (parameter & 0xf0) | (oscillator.parameter & 0x0f);
}

#scope_file

#import "Math";

next_random :: (reader: *Reader) -> float32 {
    reader.random = reader.random * 1103515245 + 12345;
    return cast(float32) ((reader.random >> 16) & 0x7fff) / 0x4000 - 1;
}
