#scope_module

period_of :: (module: *Module, note: float32) -> float32 {
    if module.has_linear_periods return 7680 - note * 64;
    whole := cast(s64) floor(note);
    index := whole % 12;
    if index < 0 index += 12;
    octave := cast(s64) (note / 12 - 2);
    first, second := periods_at(index, octave);
    return blend(first, second, note - cast(float32) whole);
}

update_step :: (reader: *Reader, voice: *Voice) {
    offset := cast(float32) voice.arpeggio_offset;
    if !voice.arpeggio_offset offset = voice.vibrato_offset + voice.auto_vibrato_offset;
    voice.step = frequency_of(*reader.module, voice.period, offset) / cast(float32) reader.sample_rate;
}

slide_pitch :: (reader: *Reader, voice: *Voice, amount: s64) {
    voice.period = max(voice.period + cast(float32) (amount * slide_unit(*reader.module)), 0);
    update_step(reader, voice);
}

slide_to_note :: (reader: *Reader, voice: *Voice) {
    if voice.target_period == 0 || voice.period == voice.target_period return;
    amount := cast(float32) (voice.slide_to_note * slide_unit(*reader.module));
    voice.period = towards(voice.period, voice.target_period, amount);
    update_step(reader, voice);
}

towards :: inline (value: float32, goal: float32, amount: float32) -> float32 {
    if value > goal return max(value - amount, goal);
    return min(value + amount, goal);
}

blend :: inline (first: float32, second: float32, share: float32) -> float32 {
    return first + share * (second - first);
}

#scope_file

#import "Basic";
#import "Math";

AMIGA_PERIODS :: s64.[1712, 1616, 1525, 1440, 1357, 1281, 1209, 1141, 1077, 1017, 961, 907, 856];
LONGEST_PERIOD :: 1712 << 5;
PAL_CLOCK :: 7093789.2;

slide_unit :: (module: *Module) -> s64 {
    return ifx module.has_linear_periods then 4 else 1;
}

frequency_of :: (module: *Module, period: float32, note_offset: float32) -> float32 {
    if module.has_linear_periods {
        exponent := (4608 - (period - 64 * note_offset)) / 768;
        return 8363 * cast(float32) pow(2.0, cast(float64) exponent);
    }
    if note_offset == 0 return amiga_frequency(period);
    return amiga_frequency(period_of(module, amiga_note(min(period, LONGEST_PERIOD)) + note_offset));
}

amiga_frequency :: (period: float32) -> float32 {
    return ifx period == 0 then 0.0 else PAL_CLOCK / (period * 2);
}

amiga_note :: (period: float32) -> float32 {
    octave := 0;
    while period > cast(float32) shifted(AMIGA_PERIODS[0], octave) octave -= 1;
    while period < cast(float32) shifted(AMIGA_PERIODS[12], octave) octave += 1;
    for 0..11 {
        first, second := periods_at(it, octave);
        if second > period || period > first continue;
        share := ifx first == second then 0.0 else (period - first) / (second - first);
        return cast(float32) (12 * (octave + 2) + it) + share;
    }
    return 0;
}

periods_at :: (index: s64, octave: s64) -> float32, float32 {
    return cast(float32) shifted(AMIGA_PERIODS[index], octave), cast(float32) shifted(AMIGA_PERIODS[index + 1], octave);
}

shifted :: (period: s64, octave: s64) -> s64 {
    return ifx octave > 0 then period >> octave else period << -octave;
}
