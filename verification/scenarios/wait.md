# Verify waiting on Windows

Follow the [Jacket and MSVC setup](../../README.md#build-the-standalone-consumer).
Run the [fixture](../fixtures/wait.jai) from the project root in
PowerShell. It imports `mrknlib` without opening a window and starts
itself again for the waits that must return at once.

```powershell
jaic verification/fixtures/wait.jai -import_dir modules -exe build/wait.exe
if ($LASTEXITCODE) { throw 'Wait fixture build failed' }
.\build\wait.exe
if ($LASTEXITCODE) { throw 'Wait check failed' }
```

Expect `PASS waiting`. The program exits with code `0` on success. A
mismatch prints `FAIL` and exits with code `1`.

The fixture measures each wait with the monotonic clock in `Basic`. The system can
delay any wait, so the long ones have only a lower bound. Of 100 short waits the
shortest shows how exact they can be.

| Seconds | Result |
| ---: | --- |
| 0.0002, 100 times | At least 200,000 ns each, and the shortest less than 250,000 ns |
| 0.0125 | At least 12,500,000 ns |
| 0.25 | At least 250,000,000 ns |
| 1.1 | At least 1,100,000,000 ns |
| 0 | The child process ends |
| -3600 | The child process ends |
| NaN | The child process ends |
| Negative infinity | The child process ends |
| Infinity | The child process still runs after 1.5 seconds |

The parent allows 20 seconds for a child that must end. It stops the child
that waits on infinity.

Save the revision, Jacket version, output, and exit codes in the
[run folder](../README.md#add-a-product-scenario). After the program exits,
remove only the files this run created in `build/`.
