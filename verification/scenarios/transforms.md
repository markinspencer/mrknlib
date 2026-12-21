# Verify 2D transforms on Windows

Follow the [Jacket and MSVC setup](../../README.md#build-the-standalone-consumer).
Run the [fixture](../fixtures/transforms.jai) from the project root in
PowerShell. It imports `mrknlib` without opening a window.

```powershell
jaic verification/fixtures/transforms.jai -import_dir modules -exe build/transforms.exe
if ($LASTEXITCODE) { throw 'Transform fixture build failed' }
.\build\transforms.exe
if ($LASTEXITCODE) { throw 'Transform check failed' }
```

Expect three round trips, five rejected inverses, and `PASS 2D transforms`.
The program exits with code `0` on success. A mismatch prints `FAIL` and
exits with code `1`.

## Check the order of operations

Start at (2, -3). Positive x points right and positive y points down.
The fixture allows an absolute error of 0.0001 logical units per
coordinate for these point mappings and round trips.

| Operation | Expected point |
| --- | --- |
| Default transform | (2, -3) |
| Shift by (7, 5) | (9, 2) |
| Turn clockwise by π/2 radians | (3, 2) |
| Scale by (-2, 3) | (-4, -9) |
| `compose(shift, turn)` | (10, 7) |
| `compose(turn, shift)` | (-2, 9) |

The inner transform acts first. A clockwise quarter turn maps (x, y)
to (-y, x). Turning the shifted point (9, 2) gives (-2, 9).
Shifting the rotated point (3, 2) gives (10, 7).

## Check the inverse

Scale and then shift each input as above. Treat the result as
coordinates along the axes (2, 1) and (-3, 4) with origin (7, 5).
For example, (3, -4) gives (7, 5) + 3(2, 1) - 4(-3, 4) = (25, -8).
Check both the mapped point and the point restored by the inverse.

| Input | After scale and shift | Mapped point | Restored point |
| --- | --- | --- | --- |
| (0, 0) | (7, 5) | (6, 32) | (0, 0) |
| (2, -3) | (3, -4) | (25, -8) | (2, -3) |
| (-1, 4) | (9, 17) | (-26, 82) | (-1, 4) |

The fixture also inverts uniform scales of `1e-24` and `1e24`. For each
scale `s`, the inverse must map (s, -s) to (1, -1). Both inverses fit
in `float32` even though the squared scales fall outside its range.

Expect `inverse` to return the identity transform and `false` for a zero
y scale, parallel axes, a NaN axis, an infinite offset, or an inverse
offset that exceeds the `float32` range. In each case, the fixture checks
that (0, 0), (1, 0), and (0, 1) stay unchanged exactly.

Save the revision, Jacket version, output, and exit codes in the
[run folder](../README.md#add-a-product-scenario). After the program exits,
remove only the files this run created in `build/`.
