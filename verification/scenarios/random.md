# Verify random values on Windows

Follow the [Jacket and MSVC setup](../../README.md#build-the-standalone-consumer).
Run the [fixture](../fixtures/random.jai) from the project root in
PowerShell. It imports `mrknlib` without opening a window and starts
itself again for the checks across processes.

```powershell
jaic verification/fixtures/random.jai -import_dir modules -exe build/random.exe
if ($LASTEXITCODE) { throw 'Random fixture build failed' }
.\build\random.exe
if ($LASTEXITCODE) { throw 'Random check failed' }
```

Expect four rejected sequences and `PASS random values`. The program exits
with code `0` on success. A mismatch prints `FAIL` and exits with code `1`.

## Check seeds

- Seed 42 gives the same three values and the same sequence twice in one
  process, and the same three values in a second process.
- Seeds 42 and 43 give different values.
- Two processes that set no seed give different values. All three values
  from the full `s32` range match only if both clock seeds match.
- The `Random` module's `context.random_state` gives the same next value
  whether or not mrknlib draws in between.

## Check ranges

The range checks follow a fixed seed, so every run gives the same counts.
The expected counts come from an even spread. The limits allow more than
five standard deviations.

| Range | Draws | Expected per part | Accepted |
| --- | ---: | ---: | --- |
| -1 to 1, then 1 to -1 | 3000 each | 1000 for each value | 801 to 1199 |
| Full `s32` range | 4000 | 1000 for each quarter | 801 to 1199 |
| -2147483648 to 1073741823 | 9000 | 3000 for each third | 2701 to 3299 |

The third range holds 3 × 2^30 values. A plain remainder of a 32-bit draw
would put half of the values, 4500, in the first third. A range of one
value must return that value at -2147483648, -7, 0 and 2147483647.

## Check sequences

Each sequence must have the requested count, stay in range and hold no
repeated value. Eleven values from -5 to 5 therefore include every integer
in the range.

| Count | Range | Result |
| ---: | --- | --- |
| 11 | -5 to 5 and 5 to -5 | All 11 integers |
| 3 | The 3 highest and the 3 lowest `s32` values | All 3 integers |
| 2000 | Full `s32` range | 2000 distinct integers |
| 0 | 1 to 6 | Empty with no error |
| 7 | 1 to 6 | Error |
| 12 | 5 to -5 | Error |
| -1 | 1 to 6 | Error |
| 4294967297 | Full `s32` range | Error |

An allocator with a limit gives 100000 integers of four ranges from 0 to 6 MB. Below 4 bytes
for each integer the call returns an error. With more it returns an error or the whole
sequence. With 12 MiB all four sequences come. Nothing stays allocated, and the program
goes on. An empty sequence needs no memory.

The first value of a full sequence from 1 to 5 must vary across seeds 0
to 19. This rejects a result that is always in the same order.

Save the revision, Jacket version, output, and exit codes in the
[run folder](../README.md#add-a-product-scenario). After the program exits,
remove only the files this run created in `build/`.
