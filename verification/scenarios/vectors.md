# Verify vector and scalar math on Windows

Follow the [Jacket and MSVC setup](../../README.md#build-the-standalone-consumer).
Run the [fixture](../fixtures/vectors.jai) from the project root in
PowerShell. It opens `Basic`, `Math` and `mrknlib` together and needs no window.

```powershell
foreach ($backend in 'd3d12', 'vulkan') {
    jaic verification/fixtures/vectors.jai -import_dir modules -exe build/vectors.exe - "mrkn_backend=$backend"
    if ($LASTEXITCODE) { throw "Vector fixture build failed for $backend" }
    .\build\vectors.exe
    if ($LASTEXITCODE) { throw "Vector check failed for $backend" }
}
```

Expect one line per group of checks and then `PASS vector math`. The program
exits with code `0` on success. The first mismatch prints `FAIL` with the
check name and exits with code `1`. Checks that compare numbers also print
the expected and actual values.

The fixture allows an error of 0.000002 times the larger of 1 and the
expected value. The nearly parallel angle allows 0.000000001. Packed floats
and constants held in memory must match exactly.

The expected values below come from hand calculation. The
[guide](../../modules/mrknlib/vectors.md) defines each call.

## Check scalars

| Expression | Expected |
| --- | --- |
| Clamp 11, -3 and 4 to 0 through 10 | 10, 0, 4 |
| Lerp from 2 to 10 by 0.25 and 1.5 | 4, 14 |
| `inverse_lerp(4, 2, 10)`, `inverse_lerp(12, 2, 10)`, `inverse_lerp(9, 10, 6)` | 0.25, 1.25, 0.25 |
| `remap(4, 2, 10, 100, 200)`, `remap(4, 2, 10, 200, 100)` | 125, 175 |
| Wrap 11, -1, -25 and 10 into 0 to 10 | 1, 9, 5, 0 |
| `wrap(-190, -180, 180)` | 170 |
| `wrap(-1.0e-9, 0, 10)` | 0. A result of 10 is outside the range. |
| Zero width: `inverse_lerp(3, 5, 5)`, `remap(3, 5, 5, 100, 200)`, `wrap(7, 3, 3)` | 0, 100, 3 |

One million and 1000000.5 are nearly equal because the tolerance grows to 1.
One million and 1000002 are not. Near zero, a difference of 0.0000005 passes
and 0.000002 fails. An infinity equals itself and differs from 1. The fixture
changes one component at a time to show that every component counts.

## Check components

`Vector2` uses the first two columns and `Vector3` the first three.
The inputs are a = (6, -8, 12, -24) and b = (2, 4, -3, 6).

| Expression | x | y | z | w |
| --- | --- | --- | --- | --- |
| `a + b` | 8 | -4 | 9 | -18 |
| `a - b` | 4 | -12 | 15 | -30 |
| `a * b` | 12 | -32 | -36 | -144 |
| `a / b` | 3 | -2 | -4 | -4 |
| `a + 3`, `3 + a` | 9 | -5 | 15 | -21 |
| `a - 3` | 3 | -11 | 9 | -27 |
| `3 - a` | -3 | 11 | -9 | 27 |
| `a * 3`, `3 * a` | 18 | -24 | 36 | -72 |
| `a / 2` | 3 | -4 | 6 | -12 |
| `24 / a` | 4 | -3 | 2 | -1 |
| Lerp (2, 10, -4, 0) to (10, 2, 4, 8) by 0.25 | 4 | 8 | -2 | 2 |
| The same by 2 | 18 | -6 | 12 | 16 |

Minimum, maximum and clamp use mixed signs. A NaN in either input must lose
to the number in the other. Reversed clamp bounds give the upper bound.

## Check sizes and movement

| Expression | Expected |
| --- | --- |
| Lengths of (3, -4), (2, 3, -6) and (1, 2, 4, -10) | 5, 7, 11 |
| Squared length of (1, 2, 3, 4) | 30 |
| Distance from (1, 2, 3, 4) to (1, 2, 3, 1) | 3 |
| Length of (3e30, 4e30) and (3e-30, 4e-30) | 5e30, 5e-30 |
| Normalize (3, -4), (0, 3, -4) and (1, 1, -1, 1) | (0.6, -0.8), (0, 0.6, -0.8), (0.5, 0.5, -0.5, 0.5) |
| Normalize zero | Zero |
| Clamp the length of (3, -4) to 1 through 2, then 10 through 20 | (1.2, -1.6), (6, -8) |
| Move from the origin to (3, 4) by 2, 5, 9 and -5 | (1.2, 1.6), (3, 4), (3, 4), (-3, -4) |
| Move by -5 while on the target | The target |
| Cubic from (64, 0, 0) to (0, 0, 64) with tangents (0, 64, 0) and (64, 0, 0) at 0.25 | (51, 9, 10) |

At 0.25 the cubic weights are 0.84375, 0.140625, 0.15625 and -0.046875 for the
start, start tangent, end and end tangent.

## Check directions, surfaces and rotations

| Expression | Expected |
| --- | --- |
| (1, 2) cross (3, 4) | -2 |
| (1, 2, 3) cross (4, 5, 6) | (-3, 6, -3) |
| Signed angle from +X to +Y, then back | π/2, -π/2 |
| Line angle from (0, 0) to (0, 1), and from (1, 1) to (2, 0) | -π/2, π/4 |
| Angle between (1, 0, 0) and (1, 0.0001, 0) | 0.0001 |
| Any angle with a zero vector | 0 |
| (1, 2, 3) projected onto and rejected from (1, 1, 0) | (1.5, 1.5, 0), (-0.5, 0.5, 3) |
| The same with a zero axis | (0, 0, 0), (1, 2, 3) |
| Perpendicular to (1, 2, 3), (3, 1, 2), (3, 2, 1) | (0, 3, -2), (-2, 0, 3), (2, -3, 0) |
| Perpendicular to the ties (1, 1, 1) and (2, 1, 1) | (0, 1, -1), (-1, 0, 2) |
| Orthonormalize (0, 0, 5) and (3, 4, 9) | (0, 0, 1), (0.6, 0.8, 0) |
| Orthonormalize (2, -0.5, 3) with itself | The second vector is zero |
| Reflect (5, 0) from the normal (0.6, 0.8) | (1.4, -4.8) |
| Refract (0.6, -0.8) through (0, 1) with ratio 0.5 | (0.3, -0.9539392) |
| The same with ratio 2 | Zero, because the sine would be 1.2 |
| Weights of (1.4, 2, 5) in (1, 1, 5), (5, 1, 5), (1, 3, 5) | (0.4, 0.1, 0.5) |
| A triangle with sides near 1e-20 | The same weights |
| Points on one line, and one repeated point | Zero weights and `false` |
| A NaN or infinite point or corner, and a side of 4e38 | Zero weights and `false` |
| (2e20, 2e20, 0), (4e20, -3e20, 0) and (-3e20, 4e20, 0) in the triangle (0, 0, 0), (1e-18, 0, 0), (0, 1e-18, 0) | Zero weights and `false`. Only the weight of the first, second or third corner reaches 4e38, past the `float32` limit of 3.4e38. |
| Rotate (1, 2, 3) by a quarter turn about (0, 0, 5) | (-2, 1, 3) |
| Rotate (1, 2, 3) by a third of a turn about (1, 1, 1) | (3, 1, 2) |
| Rotate (1, 2, 3) by the quaternion (0, 0, 0, 2) | (4, 8, 12) |
| Rotate (1, 2, 3) about a zero axis | (1, 2, 3) |

## Check matrix points and constants

The columns are (1, 2, 3, 9), (4, 5, 6, 9), (7, 8, 10, 9) and (11, 12, 13, 1).
The point (1, 2) maps to (20, 24) and (1, 2, 3) maps to (41, 48, 58).
The nines in the last row must have no effect. `transpose(matrix).floats` must
list the 16 values in the order above.

`Quaternion.{}` must hold 0, 0, 0, 1 and `matrix_identity()` must hold the identity.
`90 * DEG2RAD` is 1.5707963 and `1.0471976 * RAD2DEG` is 60.

## Draw with open imports

The [open import fixture](../fixtures/open_imports.jai) opens `Basic`, `Math`
and `mrknlib` in one file without naming any of them. It calls `length`,
`normalize`, `get_time` and `draw_rectangle` there. A name that two of the
modules share stops the build. It opens a window for a moment.

```powershell
$output = New-Item -ItemType Directory -Force build/open-imports
foreach ($backend in 'd3d12', 'vulkan') {
    powershell.exe -NoProfile -File tools\build-shaders.ps1 -Backend $backend
    if ($LASTEXITCODE) { throw "Shader build failed for $backend" }
    jaic verification/fixtures/open_imports.jai -import_dir modules -exe build/open-imports.exe - "mrkn_backend=$backend"
    if ($LASTEXITCODE) { throw "Open import build failed for $backend" }
    .\build\open-imports.exe $output.FullName
    if ($LASTEXITCODE) { throw "Open import check failed for $backend" }
}
```

From (20, 30) to (50, 70) is a distance of 50. The picture must hold one red
rectangle, 50 wide and 5 high, with its corner at (50, 70). Expect
`PASS open imports` for both renderers.

Save the revision, Jacket version, output and exit codes in the
[run folder](../README.md#add-a-product-scenario). After the program exits,
remove only the files this run created in `build/`.
