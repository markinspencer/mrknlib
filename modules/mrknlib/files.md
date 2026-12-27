# Files

These calls load and save whole files. They need no window.

```jai
#import "Basic";
#import "mrknlib";

main :: () {
    saved, error := save_file_text("score.txt", "best = 1200\n");
    if !saved { print("%\n", error); return; }

    text, load_error := load_file_text("score.txt");
    if load_error { print("%\n", load_error); return; }
    defer free(text);
    print("%", text);
}
```

| Call | What it does |
| --- | --- |
| `data, error := load_file_data(file_name)` | Loads a file as bytes. Free them with `array_free(data)`. |
| `text, error := load_file_text(file_name)` | Loads a file as text. Free it with `free(text)`. |
| `ok, error := save_file_data(file_name, data)` | Saves bytes. |
| `ok, error := save_file_text(file_name, text)` | Saves a text. |
| `ok, error := file_copy(src_path, dst_path)` | Copies a file. |
| `ok, error := file_move(src_path, dst_path)` | Moves a file, also to another drive. |
| `ok, error := file_text_replace(file_name, search, replacement)` | Replaces a text everywhere in a file. |
| `index, error := file_text_find_index(file_name, search)` | Finds a text. The index counts bytes and is -1 when the text is not there. |
| `ok, error := export_data_as_code(data, file_name)` | [Writes bytes as Jai code](#bytes-as-jai-code). |

- `error` is empty when the call worked. It stays valid until the next
  `reset_temporary_storage()`. A call that failed gives you nothing to free.
- Paths are UTF-8 and can use `/` or `\`.
- A file that already exists is replaced when you save, copy or move.
- The save calls need a directory that exists. `file_copy` and `file_move`
  create it.
- A save empties the old file first. If the program stops in the middle, the
  old contents are gone.
- An empty file loads as an empty result without an error.
- `file_text_replace` also returns `true` when it finds nothing. The file then
  stays as it is. An empty `search` is an error.

To rename or delete a file, or to ask about it, use Jai's own modules. The
[path guide](paths.md) lists them.

Jai's `File` module also has a `file_move`. Give one of the two imports a name if
you import both, for example `File :: #import "File";`.

## Callbacks

Your files can also come from somewhere else, for example from one big archive.
Set a callback, and the calls above ask it instead of the disk.

```jai
#import "Basic";
#import "mrknlib";

Pack :: struct {
    names: [] string;
    texts: [] string;
}

load_from_pack :: (file_name: string, user_data: *void) -> text: string, ok: bool {
    pack := cast(*Pack) user_data;
    for name: pack.names if name == file_name return copy_string(pack.texts[it_index]), true;
    return "", false;
}

main :: () {
    pack := Pack.{names = .["pack:/hello"], texts = .["Hello from the archive"]};
    set_load_file_text_callback(load_from_pack, *pack);

    text, error := load_file_text("pack:/hello");
    if error { print("%\n", error); return; }
    defer free(text);
    print("%\n", text);
}
```

| Call | Callback |
| --- | --- |
| `set_load_file_data_callback(callback, user_data)` | `(file_name: string, user_data: *void) -> data: [] u8, ok: bool` |
| `set_save_file_data_callback(callback, user_data)` | `(file_name: string, data: [] u8, user_data: *void) -> bool` |
| `set_load_file_text_callback(callback, user_data)` | `(file_name: string, user_data: *void) -> text: string, ok: bool` |
| `set_save_file_text_callback(callback, user_data)` | `(file_name: string, text: string, user_data: *void) -> bool` |

- `user_data` is optional. Your callback gets it back as it is.
- Return `false` when you do not have the file. The call then fails and does not
  look on the disk.
- Return a copy that was made with the allocator of the context, because the
  caller frees it.
- `null` as the callback goes back to the disk.
- The data callbacks also serve images and `file_copy`. The text callbacks also
  serve `file_text_replace`, `file_text_find_index`, `export_data_as_code`,
  `export_image_as_code` and [recordings](recording.md).
- Textures, fonts, sounds and models that you load by name still come from the
  disk. So does the file that `file_move` moves.
- Do not call the same mrknlib call inside its own callback. It would call itself
  without end.

## Bytes as Jai code

`export_data_as_code` writes a file that a Jai program can `#load`. The bytes
`00 FF 00` in `level.v2.jai` become:

```jai
LEVEL_V2_DATA :: u8.[
    0x00, 0xff, 0x00,
];
```

The name comes from the file name. It is written in upper case, everything
except letters and digits becomes `_`, and a digit in front gets a `_` before it.

## Differences from raylib

- raylib treats an empty file as an error.
- raylib's text calls turn the Windows line break CR LF into LF and back. Here
  the text stays as it is, so an index counts both characters.
- `file_copy` tells you when the source is missing. raylib reports success.
- `file_move` keeps a file that you move onto itself. raylib deletes it.
- raylib writes the file again when `FileTextReplace` finds nothing.
- `export_data_as_code` writes Jai. raylib writes a C header.
- A Jai string has a length and no zero byte at its end. Use `to_c_string` when a
  C function needs one.

See the [checks](../../verification/scenarios/files.md) for the expected results.
