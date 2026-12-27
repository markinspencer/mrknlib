# Verify matrices and quaternions on Windows

Follow the [Jacket and MSVC setup](../../README.md#build-the-standalone-consumer).
Run the [fixture](../fixtures/matrices.jai) from the project root in
PowerShell. It opens `Basic`, `Math` and `mrknlib` together and needs no window.

```powershell
foreach ($backend in 'd3d12', 'vulkan') {
    jaic verification/fixtures/matrices.jai -import_dir modules -exe build/matrices.exe - "mrkn_backend=$backend"
    if ($LASTEXITCODE) { throw "Matrix fixture build failed for $backend" }
    .\build\matrices.exe
    if ($LASTEXITCODE) { throw "Matrix check failed for $backend" }
}
```

Expect one line per group of checks and then `PASS matrices and quaternions`.
The program exits with code `0` on success. The first mismatch prints `FAIL`
with the check name and exits with code `1`. Checks that compare numbers also
print the expected and actual values.

The fixture allows an error of 0.000002 times the larger of 1 and the
expected value. The Euler check 0.001 radians from a pole allows 0.0005,
because `float32` quaternions hold the X and Z angles less precisely there.
Defaults returned with `false` must match exactly.

The expected values below come from hand calculation. The
[guide](../../modules/mrknlib/matrices.md) defines each call. Matrices are
listed as four columns.

## Check matrix arithmetic and order

The inputs are

- a = (1, 2, 3, 4), (5, 6, 7, 8), (9, 10, 11, 12), (13, 14, 15, 16)
- b = (2, 0, 1, 0), (0, 3, 0, 1), (1, 0, 0, 2), (0, 1, 1, 0)

Each column of `a * b` is a sum of columns of a. The first is
2(1, 2, 3, 4) + (9, 10, 11, 12) = (11, 14, 17, 20).

| Expression | Expected |
| --- | --- |
| `a * b` | (11, 14, 17, 20), (28, 32, 36, 40), (27, 30, 33, 36), (14, 16, 18, 20) |
| `b * a` | (5, 10, 5, 8), (17, 26, 13, 20), (29, 42, 21, 32), (41, 58, 29, 44) |
| `a * Vector4.{1, 2, 3, 4}` | (90, 100, 110, 120) |
| `quaternion_transform(.{1, 2, 3, 4}, a)` | (90, 100, 110, 120) |
| `matrix_trace(a)` | 34 |

A quarter turn about +Z takes (x, y, z) to (-y, x, z). About +X it gives
(x, -z, y), and about +Y it gives (z, y, -x). `turn` is the +Z turn and
`shift` moves by (7, 5, 1).

| Expression | Point | Expected |
| --- | --- | --- |
| `shift * turn` and `matrix_multiply(turn, shift)` | (2, -3, 4) | (3, 2, 4), then (10, 7, 5) |
| `turn * shift` | (2, -3, 4) | (9, 2, 5), then (-2, 9, 5) |
| `matrix_rotate_xyz` with quarter turns | (1, 2, 3) | Z, Y, X: (-2, 1, 3), (3, 1, 2), (3, -2, 1) |
| `matrix_rotate_xyz` with a quarter turn for X and half a turn for Z | (1, 2, 3) | Z, X: (-1, -2, 3), (-1, -3, -2) |
| `matrix_rotate_zyx` with quarter turns | (1, 2, 3) | X, Y, Z: (1, -3, 2), (2, -3, -1), (3, 2, -1) |
| `matrix_rotate_zyx` with a quarter turn for X and half a turn for Z | (1, 2, 3) | X, Z: (1, -3, 2), (-1, 3, 2) |
| Third of a turn about (1, 1, 1) | (1, 2, 3) | (3, 1, 2) |
| Any turn about a zero axis | | The identity matrix |

## Check determinants and inverses

The dense matrix has rows (1, 2, -1, 1), (3, 7, -1, 1), (-1, 1, 8, -4) and
(1, 1, -1, 10). It is the product of a lower and an upper triangular matrix
with ones on both diagonals, so its determinant is 1. Its inverse has columns
(537, -215, 82, -24), (-157, 63, -24, 7), (45, -18, 7, -2) and
(-20, 8, -3, 1). Multiply each row by each column to confirm the identity.

| Input | Expected |
| --- | --- |
| Determinant of the scale (2, 3, 4) | 24 |
| Determinant of the dense matrix after swapping two columns | -1 |
| Determinant of the scale (2e-38, 4e19, 1e19) | 8. The last two factors overflow `float32` on their own. |
| Inverse of columns (1, 0, 1, 0), (0, 1, 0, 0), (1, 0, 4097/4096, 0), (0, 0, 0, 1) | (4097, 0, -4096, 0), (0, 1, 0, 0), (-4096, 0, 4096, 0), (0, 0, 0, 1) |
| Inverse of columns (8388608, 0, 8388609, 0), (0, 1, 0, 0), (8388607, 0, 8388608, 0), (0, 0, 0, 1). The determinant is 2⁴⁶ - (2⁴⁶ - 1) = 1. | (8388608, 0, -8388609, 0), (0, 1, 0, 0), (-8388607, 0, 8388608, 0), (0, 0, 0, 1) |
| Inverse of uniform scales s = 1e-24 and 1e24 | (s, -s, 2s) maps to (1, -1, 2) |

Expect the identity and `false` for each of these inputs:

- The matrix a above, whose columns are evenly spaced, and a zero Y scale.
- Seven-digit columns where the fourth is the first plus the second minus the
  third. The rounded `float64` determinant is not zero.
- Columns (8698591, 7032903) and (15557571, 12578461). The determinant is
  -110162, but the inverse is singular after it rounds to `float32`.
- NaN, infinity or minus infinity in each of the 16 entries, one at a time.
- An inverse where only one entry passes the `float32` limit, for each of the
  16 entries. On the diagonal the source entry is 1e-39. Elsewhere, 0.04
  sits between two diagonal entries of 1e-20 and gives 4e38.

## Check projections and views

| Call | Expected |
| --- | --- |
| `matrix_frustum(-1, 3, -3, 1, 1, 3)` | (0.5, 0, 0, 0), (0, 0.5, 0, 0), (0.5, -0.5, -2, -1), (0, 0, -3, 0) |
| The same frustum, near corner (-1, -3, -1) | Clip position (-1, -1, -1, 1) |
| The same frustum, far corner (9, 3, -3) | Clip position (3, 3, 3, 3) |
| `matrix_perspective(π/2, 2, 1, 3)` | (0.5, 0, 0, 0), (0, 1, 0, 0), (0, 0, -2, -1), (0, 0, -3, 0) |
| `matrix_ortho(-2, 6, 1, 5, 1, 3)` | (0.25, 0, 0, 0), (0, 0.5, 0, 0), (0, 0, -1, 0), (-0.5, -1.5, -2, 1) |
| View from (1, 2, 3) to (1, 2, 0) | A shift by (-1, -2, -3) |
| (4, 6, -1) from (5, 0, 0) to the origin with up (3, 1, 0) | (1, 6, -1). Right is -Z and up is +Y. |
| (4, 6, -1) from (0, 0, 5) to the origin with up +X | (-6, 4, -6). Right is -Y and up is +X. |

For `vector3_unproject`, the camera at (5, 0, 0) looks at the origin. The world point
(3, -1, -1) is (1, -1, -2) in view space. The perspective above gives clip
position (0.5, -1, 1, 2), so the device position is (0.25, -0.5, 0.5).
`vector3_unproject` must return the world point.

Expect the default and `false` for these inputs:

- Equal bounds on each axis, a zero near distance in a frustum and a zero
  aspect.
- A field of view of -1, 0, π and 4.
- NaN and both infinities in each argument or component, one at a time.
- Bounds where only the x scale, y scale, z scale or depth offset overflows.
- A view with the eye on the target, a zero up or a parallel up.
- Views where only one offset component passes the `float32` limit. The eye is
  at (3e38, 3e38, 0), which is 4.24e38 along its own diagonal.
- `vector3_unproject` with a singular projection or view, including the seven-digit
  matrix, and with (0, 0, 2). Clip w there is zero after the inverse.
- `vector3_unproject` where only one world component passes the `float32` limit.

## Check quaternions

The inputs are a = (6, -8, 12, -24) and b = (2, 4, -3, 6). The sums,
differences, scaled values and component quotients match the
[vector table](vectors.md#check-components).

| Expression | Expected |
| --- | --- |
| `a * b` | (-36, -102, 184, -88). Its squared length is 820 × 65 = 53300. |
| i times j, and j times i | k, -k |
| (1, 2, 3) turned by `y_turn * x_turn` | (2, -3, -1) |
| (1, 2, 3) turned by `x_turn * y_turn` | (3, 1, 2) |
| `quaternion_invert(.{1, 2, 3, 4})` | (-1, -2, -3, 4) / 30 |
| The same at 1e-25 times the size | 1e25 times the same result |
| `quaternion_invert` of zero, or with one component NaN, infinite or 1e-39 | Identity and `false` |

`nearly_equal` must accept `q` and `-q`. It must reject a change to any one
component under either sign, and the inverse rotation.

| Blend | Expected |
| --- | --- |
| `slerp` from the identity to a quarter turn about Z by 1/3 | A 30 degree turn, (0, 0, sin 15°, cos 15°) |
| The same with the end negated, or with other lengths | The same turn |
| `slerp` from the identity to a 20 degree turn by 0.25 | (0, 0, sin 2.5°, cos 2.5°). A normalized linear blend gives 0.043536 for z instead of 0.043619. |
| `slerp` past the end, by 2 to a 30 degree turn | (0, 0, sin 30°, cos 30°) |
| `slerp` between equal rotations, with equal and opposite signs | The same rotation |
| Cubic from (0, 0, 0, 1) to (0, 12, 0, 0) with tangents (8, 0, 0, 0) and (0, 0, -120, 0) at 0.25 | (36, 60, 180, 27) / 195 |

The cubic weights at 0.25 are 27/32, 4.5/32, 5/32 and -1.5/32 for the start,
start tangent, end and end tangent.

## Check conversions

| Input | Expected |
| --- | --- |
| `quaternion_from_vector3_to_vector3` (2, 0, 0) and (0, 3, 0) | Quarter turn about Z |
| `quaternion_from_vector3_to_vector3` with a zero vector or the same direction | Identity |
| Six vectors turned to their opposites | The negated vector |
| +X turned to (-1, 0.0001, 0) | (-1, 0.0001, 0) |
| `quaternion_to_axis_angle` of (sin 30°, 0, 0, -cos 30°) | +X and 300 degrees |
| `quaternion_to_axis_angle` of (0, 1e-8, 0, 1) | +Y and 2e-8 |
| `quaternion_to_axis_angle` of the identity, its negation and zero | +X with 0, 2π and 0 |
| `quaternion_from_euler(0.3, -0.4, 0.5)` | (0.1905059, -0.1540971, 0.2685155, 0.9315906) |
| `quaternion_to_euler` of that quaternion, its negation and three times its size | (0.3, -0.4, 0.5) |
| `quaternion_to_euler` for X 0.3, Y π/2, Z 0.5 | (0, π/2, 0.2) |
| `quaternion_to_euler` for X 0.3, Y -π/2, Z 0.5 | (0, -π/2, 0.8) |

The Euler quaternion is the product of three half-angle quaternions:
(0, 0, sin 0.25, cos 0.25), (0, sin -0.2, 0, cos 0.2) and
(sin 0.15, 0, 0, cos 0.15), from left to right.

The rotation table in the fixture pairs 17 quaternions with their matrices
and checks `quaternion_to_matrix`, `matrix_decompose` and
`quaternion_from_matrix`. The entries come from half turns, quarter turns,
a third of a turn and 3-4-5 triangles. For example, (0.8, 0, 0, 0.6) turns
about X by an angle with cosine 0.6² - 0.8² = -0.28 and sine
2 × 0.8 × 0.6 = 0.96.

## Check composition and decomposition

Compose the translation (1, 2, 3), a quarter turn about Z and the scale
(2, 3, 4). Expect columns (0, 2, 0, 0), (-3, 0, 0, 0), (0, 0, 4, 0) and
(1, 2, 3, 1). Decompose it to the same parts.

| Input | Expected |
| --- | --- |
| Reflections in X, Y, Z, all three and a slanted axis | A unit rotation, and the same matrix after `matrix_compose` |
| The scale (2, 3, -4) | Scale (-2, -3, -4) and a half turn about Z |
| Every combination of zero scales on the diagonal | The same scale and no turn |
| The same scales on axes turned X to Y, Y to Z and Z to X | A unit rotation and the same matrix |
| Columns (2, 0, 0), (5, 3, 0), (6, 7, 4) | Scale (2, 3, 4) and no turn |
| Columns (3, 0, 4), (6, 0, 8), (0, 0, 0) | Scale (5, 0, 0), with +X turned to (0.6, 0, 0.8) |
| NaN or an infinity in one of the 12 used entries | The defaults and `false` |
| One column of (3e38, 3e38, 0) | The defaults and `false` |

Save the revision, Jacket version, output and exit codes in the
[run folder](../README.md#add-a-product-scenario). After the program exits,
remove only the files this run created in `build/`.
