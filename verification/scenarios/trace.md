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

Expect eight thresholds, 48 failing calls, seven child processes and
`PASS trace messages`. Build it with `- mrkn_backend=vulkan` and with
`- mrkn_backend=d3d12`.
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

## Check the messages of the library

Each of the 48 calls fails, for example because there is no window, no file or no
folder. The callback must get one `WARNING` with the text that the call returned,
in each of these cases:

- the files are on the disk
- the program has its own file callbacks and they refuse every file
- the callback for messages itself loads a file that does not exist

Such a callback must also get a message of the program once and with its own text.

With Vulkan `load_shader` and `load_shader_from_memory` do the same in the first two
cases. With the threshold at `ERROR` the calls still return their errors and the
callback gets nothing. Five calls that ask a question or work on data in memory fail
without a message.

With the argument `window` the fixture opens a hidden window.

```powershell
.\build\trace.exe window
if ($LASTEXITCODE) { throw 'The check with a window failed' }
```

Expect `PASS messages with a window`.

| Step | Messages |
| --- | --- |
| Three frames without `end_mode_2d` | One, `Frame discarded. Call end_mode_2d() before the frame ends.` |
| `load_texture` without a file and with a compressed picture | One each, the text that the call returned |
| `load_model` with a compressed picture. The callback only stores the message, or it reads a file that does not exist, or it loads the same model again. | One. It names the material and the reason. The model loads. |
| `load_shader` without a file and `load_shader_from_memory` with a mistake, on Vulkan | One each, the text that the call returned |
| Each of the two calls twice, on Direct3D 12 | One each, the refusal |

## Check the default output and fatal messages

| Child | Standard output | Exit code |
| --- | --- | ---: |
| Default output | One line per message, labelled except at `ALL`. Nothing while a callback is set. | 0 |
| A font that does not exist | Nothing. The error output has `Could not read absent.bdf. It does not exist.` once. | 0 |
| The same font with a callback | Nothing, also on the error output | 0 |
| The same font with the threshold at `ERROR` | Nothing, also on the error output | 0 |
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
