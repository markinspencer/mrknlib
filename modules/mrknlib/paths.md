# Paths and directories

Paths are UTF-8 and accept `/` and `\`. The Jai modules `File`,
`File_Utilities`, `String`, `System` and `Basic` already answer most of these
questions. mrknlib adds the calls below.

| Call | Result |
| --- | --- |
| `has_extension(path, "png", "jpg") -> bool` | Whether the final extension is one of those given. The dot and ASCII letter case do not matter. |
| `is_hidden(path) -> hidden: bool, ok: bool` | The Windows hidden attribute of a file or directory. `ok` is false for a missing path. |
| `parent_directory(path) -> string` | The path without its last name. |
| `path_is_absolute(path) -> bool` | Whether the path starts at a drive root or with two separators. |
| `file_name_is_valid(name) -> bool` | Whether Windows accepts the name for a new file. |
| `scan_directory(path, ...) -> [] string, string` | The paths in a directory and an error. |
| `release_paths(paths)` | Releases a scan. |

`parent_directory` ignores trailing separators and only reads the text. Its
result points into the argument. The parent of `assets/levels/` is `assets`,
of `C:\raylib` is `C:\`, and of a drive root or network share is the same
root. A single relative name has an empty parent.

`path_is_absolute` accepts `C:\x`, `C:/x` and `\\server\share`. It rejects
`C:x` and `\x`, which depend on the current directory or drive. Any path that
starts with two separators counts as a network path. The call does not check
that a server and share follow.

`file_name_is_valid` takes one name without a directory. It rejects

- an empty name and malformed UTF-8,
- control characters below 32 and any of `< > : " / \ | ? *`,
- a trailing dot or space, which Windows drops,
- the device names `CON`, `PRN`, `AUX`, `NUL`, `CONIN$`, `CONOUT$`, `COM1` to `COM9` and `LPT1` to `LPT9`, also with an extension, in any letter case, or with a superscript 1, 2 or 3,
- more than 255 UTF-16 code units. A character outside the BMP counts as two.

## Scan a directory

```jai
paths, error := mrknlib.scan_directory("assets", recursive = true, extensions = .["png"]);
defer mrknlib.release_paths(paths);
if error print("%\n", error);
for paths print("%\n", it);
```

| Argument | Default | Effect |
| --- | --- | --- |
| `recursive` | `false` | Also scans every directory below. |
| `files` | `true` | Lists files. |
| `directories` | `false` | Lists directories. |
| `extensions` | empty | Lists only files with one of these extensions. Directories ignore it. |

Each path starts with the directory you gave, joined with `/`. `C:` means the
current directory of that drive, so its paths start with `C:./`. The order is
up to the file system, so sort the result if order matters. The count is
`paths.count`. The list and its strings come from `context.allocator`. Call
`release_paths` with the same allocator, also after an error.

A missing directory or a file gives an error and no paths. If a directory
inside a scan cannot be read, the result has an error and the paths found
elsewhere.

The scan enters junctions and directory links. It does not enter a directory
that it is already inside, so a link to a parent is listed once and ends there.

## Coming from raylib

Import these modules by name to use the expressions as written.

| raylib | Jai |
| --- | --- |
| `FileExists` | `File_Utilities.file_exists(path)`. True for a directory too, as in raylib. |
| `DirectoryExists`, `IsPathDirectory` | `File_Utilities.is_directory(path)`. The first result. |
| `IsPathFile` | `directory, exists := File_Utilities.is_directory(path)`, then `exists && !directory` |
| `IsFileExtension` | `has_extension(path, "png", "jpg")` |
| `IsFileHidden` | `is_hidden(path)` |
| `GetFileLength`, `GetFileModTime` | `modified, length, found := File_Utilities.file_modtime_and_size(path)` |
| `GetFileExtension` | `extension, found := String.path_extension(path)`. The result has no dot. `tprint(".%", extension)` adds it. |
| `GetFileName` | `String.path_filename(path)` |
| `GetFileNameWithoutExt` | `String.basename(path)` |
| `GetDirectoryPath` | `String.path_strip_filename(path)`. The result keeps its trailing separator. It is empty for a bare name. |
| `GetPrevDirectoryPath` | `parent_directory(path)` |
| `GetWorkingDirectory` | `get_working_directory()`. Release it with `free`. |
| `GetApplicationDirectory` | `String.path_strip_filename(System.get_path_of_running_executable())` |
| `MakeDirectory` | `File.make_directory_if_it_does_not_exist(path, recursive = true)` |
| `ChangeDirectory` | `set_working_directory(path)` |
| `IsPathAbsolute` | `path_is_absolute(path)` |
| `IsFileNameValid` | `file_name_is_valid(name)` |
| `LoadDirectoryFiles` | `scan_directory(path, directories = true)` |
| `LoadDirectoryFilesEx` | `scan_directory` with the arguments below |
| `UnloadDirectoryFiles` | `release_paths(paths)` |
| `GetDirectoryFileCount`, `GetDirectoryFileCountEx` | `paths.count` after the matching scan |

`file_modtime_and_size` returns an `Apollo_Time`. For the Unix seconds that
raylib returns, counted from 1 January 1970 UTC, use
`to_seconds(modified - APOLLO_TIME_FOR_JAN_1_1970)`.

| `LoadDirectoryFilesEx` filter | `scan_directory` arguments |
| --- | --- |
| `NULL`, `""` or `"FILES*"` | none |
| `"*.*"` | `directories = true` |
| `"DIRS*"` | `files = false, directories = true` |
| `".png;.jpg"` | `extensions = .["png", "jpg"]` |
| `".png;DIRS*"` | `directories = true, extensions = .["png"]` |

These results differ from raylib 6.2 on purpose.

- `IsPathDirectory` is true for a missing path. `is_directory` is false.
- `GetFileExtension` returns `.v2/readme` for `dir.v2/readme` and `.gitignore` for `dir/.gitignore`. Both have no extension here.
- `GetDirectoryPath` puts `./` in front of a relative path. The Jai call returns the text as given.
- `GetPrevDirectoryPath` checks the disk and goes up twice for an existing file. `parent_directory` goes up once.
- `IsFileNameValid` accepts an empty name, a trailing dot or space, device names and any length. Current Windows versions create some names such as `nul.txt`. Older ones open the device.
- raylib follows a junction to a parent until the path is too long.
- raylib joins scanned paths with `\`.
- raylib scans the root of the drive for `C:`. `scan_directory` scans the current directory of that drive.
- raylib treats `//server/share` as a relative path. `path_is_absolute` accepts it.

Windows limits an ordinary path to 259 characters. Longer ones need the
`\\?\` prefix, an absolute path and `\` separators. `scan_directory` returns an
error for that prefix, because the paths it builds contain `/`.

[Path scenario](../../verification/scenarios/paths.md) · [Directory scenario](../../verification/scenarios/directories.md) · [File contents](files.md)
