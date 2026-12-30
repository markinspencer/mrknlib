# Verify damaged font and sound files on Windows

Follow the [Jacket and MSVC setup](../../README.md#build-the-standalone-consumer) and
[SDL3 setup](../../README.md#set-up-window-and-graphics-tools). Add Jacket's
`native-libs/windows-x64` folder to `LIB` for FreeType. Run the
[fixture](../fixtures/font_sound_files.jai) from the project root in PowerShell. It
opens no window. Sounds go to SDL's silent `dummy` device. The damaged files go into a new
folder below `TEMP`, which the fixture removes.

```powershell
foreach ($backend in 'vulkan', 'd3d12') {
    jaic verification/fixtures/font_sound_files.jai -import_dir modules -exe "build/font_sound_files-$backend.exe" - "mrkn_backend=$backend"
    if ($LASTEXITCODE) { throw "Fixture build failed for $backend" }
    & "./build/font_sound_files-$backend.exe"
    if ($LASTEXITCODE) { throw "Font and sound check failed for $backend" }
}
```

Expect `PASS font and sound files` twice and exit code `0`. A mismatch prints `FAIL` and
exits with code `1`. A run takes about 20 seconds.

Every error of `load_font` and `load_sound` must name the file. A refused font must give the
built-in font, and a refused sound an empty one. No call may leave memory behind. The fixture
counts the allocations of the program with Basic's memory debugger. For fonts it also counts
those of SDL, which reads the file. FreeType's own memory is not counted.

| File | Expected |
| --- | --- |
| `override.bdf`, 475 bytes up to `ENDFONT` | `A?A ?` is 25 pixels wide |
| That file cut at every length | An error |
| A BDF file of 32 MiB and 1 byte | An error that names 32 MiB |
| `NotoSans-Regular.ttf` | Loads |
| That file cut at 63 lengths | An error, or the same width as the whole file. Observed 58 errors. The other cuts lose only tables that the text does not need. |
| That file with its table of widths at the end, whole and without its last 1, 100 and 5,000 bytes | The same width, then errors about the widths |
| That file with a quarter of its outlines overwritten | An error about an outline |
| `NotoSans-Regular.ttf` filled up to 64 MiB and 1 byte | An error that names 64 MiB |
| An empty file, and text as a font | An error with the allowed size, or that it is no TrueType font |
| `NotoSans-Regular.ttf` with a character map from U+110000 to 0xFFFFFFFF | Loads in less than 5 seconds. Observed 0.004 seconds, and 35 seconds without a limit for the codes. |
| An FNT file with two pages and two characters | `A?A ?` is 20 pixels wide |
| That file cut at every length | An error |
| That file with one wrong number, such as 9 pages or a character outside its page | An error about that number |
| That file with its second picture cut at every length | An error that names the picture |
| An FNT file with one or two pages that names another width or height than its picture has | An error with both sizes |
| An FNT file with 129 characters that all show one picture of 1024x1024 pixels | An error that names 128 million pixels |
| A binary FNT file, and one of 16 MiB and 1 byte | An error about the text form, and one that names 16 MiB |
| A picture with three characters | `A?A ?` is 10 pixels wide |
| That picture cut at every length, and one only in the key color | An error |
| A TrueType file, an FNT file and a picture without the wanted character | An error about the wanted characters |
| A WAV file with 4 samples | 4 frames at 8000 Hz |
| An empty WAV file | An error that it has no bytes |
| That WAV file cut at every length | An error |
| Each bit of that WAV file flipped | An error or a sound. Observed 297 errors for 416 bits. |
