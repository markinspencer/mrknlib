export_wave_as_code :: (wave: Wave, file_name: string) -> bool, error: string {
    samples, invalid := samples_of(wave);
    if invalid return false, reported(invalid);
    start := tprint("% :: Library.Wave.{frame_count = %, sample_rate = %, sample_size = %, channels = %, data = .[",
        constant_name(file_name, "_WAVE"), wave.frame_count, wave.sample_rate, wave.sample_size, wave.channels);
    written, error := save_library_code(file_name, start, samples);
    return written, error;
}

#scope_file

#import "Basic";
