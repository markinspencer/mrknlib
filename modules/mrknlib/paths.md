# Paths and directories

These calls take a path apart, ask about it or list a directory. They need no
window.

```jai
#import "Basic";
#import "mrknlib";

main :: () {
    files, error := load_directory_files("assets", ".png;.jpg", true);
    defer unload_directory_files(files);
    if error return;
    for files print("%\n", it);
}
```

| Call | What it returns |
| --- | --- |
| `files, error := load_directory_files(dir_path)` | The paths of the files and directories in a directory. |
| `files, error := load_directory_files(base_path, filter, scan_subdirs)` | The same with a [filter](#filters), and with the directories below when `scan_subdirs` is true. |
| `unload_directory_files(files)` | Nothing. It frees the list. |
| `count, error := get_directory_file_count(dir_path)`, `(base_path, filter, scan_subdirs)` | How many paths the list would have. |
| `is_file_extension(file_name, ".png;.jpg")` | Whether the name ends with one of these extensions. |
| `hidden, error := is_file_hidden(file_path)` | Whether Windows hides the file or directory. |
| `get_prev_directory_path(dir_path)` | The directory above. |
| `is_path_absolute(path)` | Whether the path starts at a drive or at a network share. |
| `is_file_name_valid(file_name)` | Whether Windows accepts the name for a new file. |

- Each path in the list begins with the directory that you gave.
- The order comes from Windows. Sort the list if the order matters.
- If a directory cannot be read, you get an error and the paths that were found
  in the other ones. Unload the list in that case too.
- Upper and lower case do not matter in an extension, and the dot is optional.
  A file named `.png` has this extension when a directory stands before it, as in
  `maps/.png`.
- `get_prev_directory_path` returns a part of the text that you gave it, so there
  is nothing to free. For a file that exists it skips the file name first:
  `C:/game/maps/one.txt` gives `C:/game`.
- `is_file_name_valid` takes a name without a directory. It refuses an empty
  name, the characters `< > : " / \ | ? *`, a dot or space at the end, names of
  devices such as `CON` and `COM1`, and names with more than 255 characters.

## Filters

| Filter | What is listed |
| --- | --- |
| `"*.*"` | Files and directories. |
| `"FILES*"` or `""` | Files only. |
| `"DIRS*"` | Directories only. |
| `".png;.jpg"` | Files with one of these extensions. |
| `"DIRS*;.png"` | Directories, and files with this extension. |

## What Jai already has

Import `File`, `File_Utilities`, `String` and `System` under these names.

| raylib | Jai |
| --- | --- |
| `FileExists` | `File_Utilities.file_exists(path)` |
| `DirectoryExists`, `IsPathDirectory` | `File_Utilities.is_directory(path)` |
| `IsPathFile` | `directory, exists := File_Utilities.is_directory(path)`, then `exists && !directory` |
| `FileRename` | `File.file_move(old, new)`. It fails when `new` exists. Without `File.` you call the library's own `file_move`, which replaces the file `new`. |
| `FileRemove` | `File.file_delete(path)` |
| `GetFileLength`, `GetFileModTime` | `modified, length, found := File_Utilities.file_modtime_and_size(path)` |
| `GetFileExtension` | `extension, found := String.path_extension(path)`, without the dot |
| `GetFileName` | `String.path_filename(path)` |
| `GetFileNameWithoutExt` | `String.basename(path)` |
| `GetDirectoryPath` | `String.path_strip_filename(path)`, with the separator at the end |
| `GetWorkingDirectory` | `get_working_directory()`. Free it with `free`. |
| `GetApplicationDirectory` | `String.path_strip_filename(System.get_path_of_running_executable())` |
| `MakeDirectory` | `File.make_directory_if_it_does_not_exist(path, recursive = true)` |
| `ChangeDirectory` | `set_working_directory(path)` |

`modified` is Jai's `Apollo_Time`. `to_seconds(modified - APOLLO_TIME_FOR_JAN_1_1970)`
gives the seconds that raylib returns.

- For `map.png`, a name without a directory, `path_strip_filename` returns an empty text and
  raylib `./`. Use `"./"` yourself if the text is empty and you list that directory.
- `path_extension` looks only at the file name and finds nothing in `v1.2/map` and
  `maps/.png`. raylib returns `.2/map` and `.png`.

## Differences from raylib

- The paths in a list are joined with `/`. raylib uses `\` on Windows.
- raylib accepts names in `is_file_name_valid` that Windows changes or refuses,
  for example an empty name or one with a dot at the end.
- raylib does not see `//server/share` as an absolute path.
- `get_directory_file_count` with an empty filter counts the files that
  `load_directory_files` lists. raylib counts none.
- `is_file_extension` compares the whole ending. raylib cuts it after 15
  characters.
- A link to a directory above is listed once. raylib follows it until the path is
  too long.
- `C:` means the current directory of that drive. raylib lists its root.
- A path that starts with `\\?\` is an error in `load_directory_files`.

See the checks for [paths](../../verification/scenarios/paths.md) and
[directories](../../verification/scenarios/directories.md) for the expected
results. [Files](files.md) shows how to load and save.
