
#load "../module_songs.jai";

make_files :: (folder: string) {
    wave, error := load_wave("verification/fixtures/tones/seconds.flac");
    require(!error, error);
    defer unload_wave(wave);
    for ext: string.["wav", "qoa"] {
        ok:, error = export_wave(wave, tprint("%/seconds.%", folder, ext));
        require(ok, error);
    }
    instrument := Instrument.{samples = .[.{data = sine_wave(800, 8), loop = .FORWARD, loop_end = 800}]};
    chord :: "C-2 1 .. 000|E-2 1 .. 000|G-2 1 .. 000|C-3 1 .. 000";
    song := Song.{channels = 4, patterns = .[chord], instruments = .[instrument]};
    mod_data := mod_file(song, "M.K.");
    require(File.write_entire_file(tprint("%/song.mod", folder), mod_data.data, mod_data.count), "write MOD");
    song.patterns = .["C-4 1 .. 000|E-4 1 .. 000|G-4 1 .. 000|C-5 1 .. 000"];
    xm_data := xm_file(song);
    require(File.write_entire_file(tprint("%/song.xm", folder), xm_data.data, xm_data.count), "write XM");

    image:, error = gen_image_checked(512, 512, 21, 37, GOLD, DARKBLUE);
    require(!error, error);
    defer unload_image(image);
    for ext: string.["png", "jpg"] {
        ok:, error = export_image(image, tprint("%/pattern.%", folder, ext));
        require(ok, error);
    }
}
