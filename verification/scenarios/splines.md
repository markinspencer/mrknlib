# Verify spline points on Windows

Follow the [Jacket and MSVC setup](../../README.md#build-the-standalone-consumer).
Run the [fixture](../fixtures/splines.jai) from the project root in
PowerShell. It needs no window. Jacket's `Extensions/Raylib` supplies raylib
6.2 for the comparison.

```powershell
foreach ($backend in 'd3d12', 'vulkan') {
    jaic verification/fixtures/splines.jai -import_dir modules -exe build/splines.exe - "mrkn_backend=$backend"
    if ($LASTEXITCODE) { throw "Spline fixture build failed for $backend" }
    .\build\splines.exe
    if ($LASTEXITCODE) { throw "Spline check failed for $backend" }
}
```

Expect one line per curve, `raylib comparison` and then `PASS splines`. The
program exits with code `0` on success. The first mismatch prints `FAIL` with
the check name and both points and exits with code `1`.

The expected values below come from hand calculation. The fixture allows an
error of 0.000002 times the larger of 1 and the expected value. The
[guide](../../modules/mrknlib/splines.md) gives the order of the points.

| Curve | Points |
| --- | --- |
| Line | (2, 10), (10, -6) |
| Quadratic | (16, 0), (0, 16), (32, -16) |
| Cubic | (0, 64), (64, 0), (0, 128), (64, 64) |
| Catmull-Rom | (128, 0), (0, 128), (128, 256), (0, 128) |
| B-spline | (384, 0), (0, 384), (384, 768), (0, 384) |

| Curve | Amount | Weights of the points | Expected |
| --- | --- | --- | --- |
| Line | 0.25, 2, -1 | (3, 1)/4, (-1, 2), (2, -1) | (4, 6), (18, -22), (-6, 26) |
| Quadratic | 0.25 | (9, 6, 1)/16 | (11, 5) |
| Quadratic | 2, -1 | (1, -4, 4), (4, -4, 1) | (144, -128), (96, -80) |
| Cubic | 0.25 | (27, 27, 9, 1)/64 | (28, 46) |
| Cubic | 0.5 | (1, 3, 3, 1)/8 | (32, 64) |
| Cubic | -1 | (8, -12, 6, -1) | (-832, 1216) |
| Catmull-Rom | 0.25 | (-9, 111, 29, -3)/128 | (20, 166) |
| Catmull-Rom | 2 | (-1, 3, -3, 2) | (-512, -128) |
| B-spline | 0, 1 | (1, 4, 1, 0)/6, (0, 1, 4, 1)/6 | (128, 384), (256, 640) |
| B-spline | 0.25 | (27, 235, 121, 1)/384 | (148, 478) |
| B-spline | 2 | (-1, 4, -5, 8)/6 | (-384, 128) |

The quadratic curve (0, 0), (2, 4), (4, 0) must pass through (2, 2) at 0.5.
At 0 and 1 the line and both Bezier curves must return their ends. Catmull-Rom
must return its second and third points. Four equal Catmull-Rom points at
(3e38, -3e38) must return that point at 0.5.

The fixture then compares 100,000 random curves of each kind with raylib. The
coordinates run from -100 to 100 and the amounts from -1 to 2. Results must
agree within 0.0005 times the larger of 1 and the value.

Save the revision, Jacket version, output and exit codes in the
[run folder](../README.md#add-a-product-scenario). After the program exits,
remove only the files this run created in `build/`.
