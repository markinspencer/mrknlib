# Verify file contents on Windows

Follow the [Jacket and MSVC setup](../../README.md#build-the-standalone-consumer).
Run the [fixture](../fixtures/files.jai) from the project root in PowerShell.
It imports `mrknlib` without opening a window. It works in a new directory
below `TEMP` and removes it at the end.

```powershell
jaic verification/fixtures/files.jai -import_dir modules -exe build/files.exe
if ($LASTEXITCODE) { throw 'File fixture build failed' }
.\build\files.exe
if ($LASTEXITCODE) { throw 'File check failed' }
```

Expect `PASS file contents and callbacks` and exit code `0`. A mismatch
prints `FAIL`, removes the directory and exits with code `1`. Repeat the
build with `- mrkn_backend=vulkan` and with `- mrkn_backend=d3d12`.

## Check exact contents

The `File` module reads the disk independently of the calls under test.

| Input | Expected |
| --- | --- |
| Bytes `00 FF 00` | Three bytes on disk and the same three values after a read |
| One byte over the three | One byte on disk |
| No bytes | An empty file that reads back without an error |
| `café`, CRLF, U+1D11E, LF, `1A`, tab, a null byte and CR | The same bytes on disk and after a read |
| `café.txt` | Windows finds the UTF-16 name `63 61 66 E9 2E 74 78 74` |
| `𝄞.bin` | Windows finds the UTF-16 name `D834 DD1E 2E 62 69 6E` |

Reads of a missing file, a directory, an empty path and a path with a null
byte return an error. So do writes to a directory, a missing directory, an
empty path and a path with a null byte. The last one must not create the file
named before the null byte.

## Check the callbacks

| Case | Expected |
| --- | --- |
| Read `pack:/level` with a callback and no such file | The supplied `00 FF 00` |
| Read `pack:/script` as text | The supplied text |
| Decline a read of a file that exists on disk | An error |
| Read text with only the binary callback set | An error, because the disk has no such file |
| Set a second callback state | Its content replaces the first |
| Pass `null` | Disk reads and writes work again |
| Accept a write | The callback holds the path and bytes, and no file appears |
| Decline a write | `false`, an error and no file |

Copy, replace and code export must reach the callbacks named in the
[guide](../../modules/mrknlib/files.md#callbacks).
A move must still move the real file while the binary callbacks are set.

## Check file operations

| Case | Expected |
| --- | --- |
| Copy or move over an existing file | The new contents replace the old |
| Copy or move to a missing directory | The directory is created |
| Copy or move a file onto itself | The contents stay |
| Copy an empty file | An empty copy |
| Copy or move a missing file | An error and an unchanged destination |
| Copy or move a directory | An error |
| `File.file_move` to an existing name | `false` and two unchanged files |
| `File.file_delete` of a missing file or a directory | `false` |
| Replace `one` with `one more` in `one\r\ntwo one\n` | `one more\r\ntwo one more\n` |
| Replace `aa` with nothing in `aaaaa` | `a` |
| Replace absent text in a read-only file | Success, because nothing is saved |
| Replace present text in a read-only file | An error and unchanged contents |
| Find `two` in `one more\r\ntwo one more\n` | Index 10. `one more` has 8 bytes and the line ending has 2. |
| Find `three`, empty text, and anything in a missing file | -1, 0, and -1 with an error |

## Check the exported source

The compiler inserts source that `export_data_as_code` produced for three
names while it builds the fixture. The running program then checks the
constants. A name or literal that Jai rejects fails the build.

| Path and bytes | Expected constant |
| --- | --- |
| `art/3d-café tiles.v2.jai`, `00 FF 00` | `_3D_CAF___TILES_V2_DATA` with those three bytes |
| `none.jai`, no bytes | `NONE_DATA` with length 0 |
| `seventeen.jai`, 1 to 17 | `SEVENTEEN_DATA` across two lines, in order |

An allocator that counts live blocks checks that two reads leave two owned
blocks and that every other call releases its own memory, also after errors.

## Reference observations

raylib 6.2 from Jacket's `Extensions/Raylib` gave these results on
25 December 2026 with Windows 11 build 26300. `FileRename` returned -1 for an
existing destination. `FileCopy` returned 0 for a missing source. `FileMove`
of a file onto itself returned 0 and deleted the file. `FileTextReplace`
returned 0 without a match and -1 for an empty search.

A separate program moved a file to the same disk through `\\localhost\C$`.
A plain replacing rename failed there. `file_move` replaced the
destination and removed the source. The fixture leaves this out because the
administrative share is not available on every machine.

Save the revision, Jacket version, output and exit codes in the
[run folder](../README.md#add-a-product-scenario). Remove only the files this
run created in `build/`.
