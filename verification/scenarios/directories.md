# Verify directory scans on Windows

Follow the [Jacket and MSVC setup](../../README.md#build-the-standalone-consumer).
Run the [fixture](../fixtures/directories.jai) from the project root in
PowerShell. It imports `mrknlib` without opening a window. It works in a new
directory below `TEMP` and removes it at the end. It creates two junctions
inside that directory with `mklink /J`.

```powershell
jaic verification/fixtures/directories.jai -import_dir modules -exe build/directories.exe
if ($LASTEXITCODE) { throw 'Directory fixture build failed' }
.\build\directories.exe
if ($LASTEXITCODE) { throw 'Directory check failed' }
```

Expect `PASS directory scans` and exit code `0`. A mismatch prints `FAIL` and
exits with code `1`. Repeat the build with `- mrkn_backend=vulkan` and with
`- mrkn_backend=d3d12`.

## Check the filters

The tree holds `a.png`, `b.txt` and `sub/c.png`. The fixture compares each
result as a set and expects every path once.

| Arguments after the path | Expected |
| --- | --- |
| None | `a.png`, `b.txt`, `sub` |
| `"FILES*", false` and `"", false` | `a.png`, `b.txt` |
| `"DIRS*", false` and `"DIRS*", true` | `sub` |
| `".png", false` | `a.png` |
| `"PNG", true` | `a.png`, `sub/c.png` |
| `"png;txt", true` | `a.png`, `b.txt`, `sub/c.png` |
| `"*.*", true` | All four entries |
| `"DIRS*;txt", false` | `b.txt`, `sub` |
| `"wav", false` | Nothing and no error |

`get_directory_file_count` must give 3 without a filter, 2 with an empty filter and
2 for `"png", true`. A missing directory must give 0 and an error.

A directory named `folder.png` must not match a PNG scan. `café.png`,
`𝄞.png` and `.png` must. A trailing `/` or `\` on the scanned path must not change the
results.

## Check failures, links and ownership

- A missing directory, a file, an empty path and a path with a null byte give an error and no paths.
- An empty directory gives no paths and no error.
- With the working directory inside the tree, scanning the bare drive name such as `C:` lists the tree and not the root of the drive. The paths start with `C:./`.
- The tree's path with the `\\?\` prefix gives an error and no paths, with and without a trailing `\`. Windows itself accepts that path.
- `linked/inside/back` points to `linked`. The scan lists it once and ends.
- `linked/away` points to `outside`. The scan lists `away/two.txt`.
- `icacls` denies listing `guarded/closed` during one scan. The scan reports an error and still lists `open.txt` and `closed`. The fixture restores access before it checks the result.
- An allocator that counts live blocks finds none after `unload_directory_files`.

Save the revision, Jacket version, output and exit codes in the
[run folder](../README.md#add-a-product-scenario). Remove only the files this
run created in `build/`.
