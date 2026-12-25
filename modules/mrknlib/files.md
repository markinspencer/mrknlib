# File contents

Paths are UTF-8 and accept `/` and `\`. A path with an embedded null byte
fails. Contents are exact bytes in both directions. Text calls keep every
newline, null byte and byte order mark, and do not check the encoding.

| Call | Result |
| --- | --- |
| `read_file(path) -> [] u8, string` | The whole file and an error. |
| `write_file(path, data) -> bool, string` | Creates the file or replaces its contents. |
| `read_text(path) -> string, string` | The whole file as a string and an error. |
| `write_text(path, text) -> bool, string` | Creates the file or replaces its contents. |
| `copy_file_to(source, destination) -> bool, string` | Copies the contents. Replaces an existing file. |
| `move_file_to(source, destination) -> bool, string` | Moves one file. Replaces an existing file. |
| `replace_in_file(path, search, replacement) -> s64, string` | Replaces every match and returns the count. |
| `write_bytes_as_code(path, data) -> bool, string` | Writes the bytes as a Jai constant. |

An empty error means success. Errors use temporary storage. An empty file
reads as zero bytes with an empty error.

Release the bytes with `array_free(data)` and the text with `free(text)`.
Both come from `context.allocator`, also for an empty file. A failed read
returns nothing to release.

```jai
data, error := mrknlib.read_file("saves/slot-1.bin");
if error { print("%\n", error); return; }
defer array_free(data);
```

`write_file` and `write_text` need an existing directory. They empty the old
file before writing, so an interrupted write can lose its contents.

## Copy, move and replace

`copy_file_to` and `move_file_to` create missing destination directories.
Neither accepts a directory as the source. A copy keeps the contents and
leaves attributes such as hidden behind. Moving a file onto itself keeps it.
A move to another volume copies the file and then deletes the source.

`replace_in_file` works from left to right without overlapping matches. No
match returns zero, an empty error and an untouched file. An empty search is
an error. So is a failed save.

## Supply files from your own storage

Four callbacks replace the disk for one kind of access each.

| Setter | Callback |
| --- | --- |
| `set_read_file_callback(callback, user_data)` | `(path: string, user_data: *void) -> data: [] u8, ok: bool` |
| `set_write_file_callback(callback, user_data)` | `(path: string, data: [] u8, user_data: *void) -> bool` |
| `set_read_text_callback(callback, user_data)` | `(path: string, user_data: *void) -> text: string, ok: bool` |
| `set_write_text_callback(callback, user_data)` | `(path: string, text: string, user_data: *void) -> bool` |

`user_data` is optional and reaches the callback unchanged. Keep what it
points to alive until you replace or clear the callback. Set a new callback
to replace the old one. Pass `null` to return to the disk. Set callbacks from
one thread while no other thread uses these calls.

A read callback allocates its result with `context.allocator`, because the
caller releases it. Return `false` to decline. The library call then fails
and does not try the disk. The path arrives as the caller wrote it, so names
such as `pack:/level` work without a file on disk. A callback that calls the
same library procedure calls itself. Use the `File` module there instead.

```jai
read_from_pack :: (path: string, user_data: *void) -> text: string, ok: bool {
    pack := cast(*Pack) user_data;
    text, found := find_entry(pack, path);
    if !found return "", false;
    return copy_string(text), true;
}

mrknlib.set_read_text_callback(read_from_pack, *pack);
```

| Library call | Callbacks used |
| --- | --- |
| `read_file`, `write_file`, `read_text`, `write_text` | The matching one |
| `copy_file_to` | Binary read and binary write |
| `replace_in_file` | Text read and text write |
| `write_bytes_as_code` | Text write |
| `move_file_to` | None. It moves a real file. |

`copy_file_to` creates the destination directory on disk even with a write
callback, as raylib does. `load_texture`, `load_font`, `load_truetype_font`,
`load_sound` and `load_obj` still read the disk directly.

## Export bytes as Jai source

raylib writes a C header. `write_bytes_as_code` writes a Jai declaration, so
a Jai program can `#load` the file and use the constant. Exporting the bytes
`00 FF 00` to `level.v2.jai` gives this source.

```jai
LEVEL_V2_DATA :: u8.[
    0x00, 0xff, 0x00,
];
```

The name is the file name without its last extension, in upper case, followed
by `_DATA`. Every byte outside ASCII letters and digits becomes `_`. A name
that starts with a digit gets a leading `_`. Two files such as `a-b.jai` and
`a_b.jai` produce the same name, so load only one of them in a scope.

## Coming from raylib

`File` and `String` below are the standard Jai modules.

| raylib | Jai |
| --- | --- |
| `LoadFileData`, `UnloadFileData` | `read_file(path)`, `array_free(data)` |
| `SaveFileData` | `write_file(path, data)` |
| `LoadFileText`, `UnloadFileText` | `read_text(path)`, `free(text)` |
| `SaveFileText` | `write_text(path, text)` |
| `ExportDataAsCode` | `write_bytes_as_code(path, data)` |
| `SetLoadFileDataCallback`, `SetSaveFileDataCallback` | `set_read_file_callback`, `set_write_file_callback` |
| `SetLoadFileTextCallback`, `SetSaveFileTextCallback` | `set_read_text_callback`, `set_write_text_callback` |
| `FileRename` | `File.file_move(old, new)`. It fails if `new` exists. |
| `FileRemove` | `File.file_delete(path)`. It fails for a missing file or a directory. |
| `FileCopy`, `FileMove` | `copy_file_to(source, destination)`, `move_file_to(source, destination)` |
| `FileTextReplace` | `replace_in_file(path, search, replacement)` |
| `FileTextFindIndex` | `String.find_index_from_left(text, search)` on the result of `read_text` |

These results differ from raylib 6.2 on purpose.

- raylib reports an empty file as a failed load. `read_file` and `read_text` succeed.
- raylib text calls turn `\r\n` into `\n` on reading and back on writing. Here a text index counts both bytes.
- `FileCopy` returns success for a missing source and for an empty one that it never copies. `copy_file_to` fails for the first and copies the second.
- `FileMove` deletes a file moved onto itself. `move_file_to` keeps it.
- `FileTextReplace` saves the file again without a match. `replace_in_file` leaves it alone.
- `FileTextReplace` and `FileTextFindIndex` need a file on disk even with callbacks. The calls here work on virtual paths.
- `FileTextFindIndex` finds an empty search at 0. The Jai call returns -1.
- A Jai string carries its length and has no null terminator. Convert it with `to_c_string` for a C call.

[Windows file scenario](../../verification/scenarios/files.md) · [Paths and directories](paths.md)
