# Verify file metadata and paths on Windows

Follow the [Jacket and MSVC setup](../../README.md#build-the-standalone-consumer).
Run the [fixture](../fixtures/paths.jai) from the project root in PowerShell.
It imports `mrknlib` without opening a window. It works in a new directory
below `TEMP`, restores the working directory and removes its files.

```powershell
jaic verification/fixtures/paths.jai -import_dir modules -exe build/paths.exe
if ($LASTEXITCODE) { throw 'Path fixture build failed' }
.\build\paths.exe
if ($LASTEXITCODE) { throw 'Path check failed' }
```

Expect `PASS file metadata and paths` and exit code `0`. A mismatch prints
`FAIL` and exits with code `1`. Repeat the build with
`- mrkn_backend=vulkan` and with `- mrkn_backend=d3d12`.

## Check the parts of a path

These rows prove the standard `String` calls that the
[guide](../../modules/mrknlib/paths.md#what-jai-already-has) recommends.

| Path | Directory | File name | Stem | Extension |
| --- | --- | --- | --- | --- |
| `assets/level.v2.png` | `assets/` | `level.v2.png` | `level.v2` | `png` |
| `a\b/c.txt` | `a\b/` | `c.txt` | `c` | `txt` |
| `dir.v2/readme` | `dir.v2/` | `readme` | `readme` | none |
| `dir/.gitignore` | `dir/` | `.gitignore` | `.gitignore` | none |
| `C:\` | `C:\` | empty | empty | none |
| `assets/levels/` | `assets/levels/` | empty | empty | none |

| Path | `get_prev_directory_path` |
| --- | --- |
| `assets/levels/` | `assets` |
| `assets` | empty |
| `C:\raylib\` | `C:\` |
| `C:\` | `C:\` |
| `\\server\share\levels` | `\\server\share\` |
| An existing directory `world` | The directory that holds it |
| An existing file `world/map.txt` | The directory that holds `world` |

`C:\x`, `C:/x`, `\\server\share` and `//server/share` are absolute. `C:x`,
`C:`, `\x`, `/x` and `1:\x` are not.

`is_file_extension` must match `TILE.PnG` with `.pNg` and `tile.v2.jpg` with the
last extension of `png;.bmp;jpg`. It must match `dir/.png` and `dir\.png` with
`.png`, and reject `tile.png.bak`, `tilepng`, `art.png/readme` and `.png` for
`png`.

## Check names against Windows

Expect every rule in the [guide](../../modules/mrknlib/paths.md) to reject its
examples. `console`, `CONX.txt`, `COM10`, `COM0`, `my.con` and `.gitignore`
stay valid.

Names of 255 and 256 UTF-16 units are built from `n`, from `é`, and from 127
emoji followed by `n`. Windows must create the 255 unit names and refuse the
256 unit names, and `is_file_name_valid` must agree.

## Check the disk

| Case | Expected |
| --- | --- |
| File, directory and missing path | Three different answers from `is_directory` |
| File of three bytes | Length 3 |
| Last write set to FILETIME 126444736000000000 | 1000000000 Unix seconds. `(11644473600 + 1000000000) * 10000000` gives the FILETIME. |
| Hidden file `é` and a hidden directory | Hidden |
| `.dotfile` without the attribute | Visible |
| Missing path or one with a null byte | An error from `is_file_hidden` |
| Nested directory with a missing parent | Created only with `recursive = true`, and a repeat succeeds |
| Directory below a file | Fails |
| Enter a missing directory, a file or an empty path | Fails and keeps the working directory |
| Executable directory after a change of working directory | Unchanged |

Save the revision, Jacket version, output and exit codes in the
[run folder](../README.md#add-a-product-scenario). Remove only the files this
run created in `build/`.
