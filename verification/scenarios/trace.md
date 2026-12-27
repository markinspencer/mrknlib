# Verify trace messages on Windows

Follow the [Jacket and MSVC setup](../../README.md#build-the-standalone-consumer).
Run the [fixture](../fixtures/trace.jai) from the project root in
PowerShell. It imports `mrknlib` without opening a window and starts
itself again to read the default output and exit codes.

```powershell
jaic verification/fixtures/trace.jai -import_dir modules -exe build/trace.exe
if ($LASTEXITCODE) { throw 'Trace fixture build failed' }
.\build\trace.exe
if ($LASTEXITCODE) { throw 'Trace check failed' }
```

Expect eight thresholds, four child processes and `PASS trace messages`.
The program exits with code `0` on success. A mismatch prints `FAIL` and
exits with code `1`.

## Check the threshold

The fixture sends one message at each level from `TRACE` to `FATAL` through a
callback. The highest levels must arrive in order with their own text.

| Threshold | Messages |
| --- | ---: |
| `ALL` | 6 |
| `TRACE` | 6 |
| `DEBUG` | 5 |
| `INFO` | 4 |
| `WARNING` | 3 |
| `ERROR` | 2 |
| `FATAL` | 1 |
| `NONE` | 0 |

Before any threshold is set, a `DEBUG` message must be dropped and an
`INFO` message delivered. A message below the threshold must never call the
caller's `struct_printer`. A delivered one calls it once. A message of 5001
bytes must arrive whole.

## Check the default output and fatal messages

| Child | Standard output | Exit code |
| --- | --- | ---: |
| Default output | One line per message, labelled except at `ALL`. Nothing while a callback is set. | 0 |
| `FATAL` | `FATAL: cannot open level.dat` | 1 |
| `FATAL` with a callback | `still running` | 0 |
| `FATAL` with the threshold at `NONE` | `still running` | 0 |

The last three rows follow `TraceLog` in the
[pinned source](https://github.com/raysan5/raylib/blob/02566453880e06bec97f5b8160fa6fe1e98397ca/src/rcore.c#L1860).
It returns before the exit when a callback is set or the level is below the
threshold.

Save the revision, Jacket version, output, and exit codes in the
[run folder](../README.md#add-a-product-scenario). After the program exits,
remove only the files this run created in `build/`.
