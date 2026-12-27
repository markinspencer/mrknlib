# Verify rectangles and collision tests on Windows

Follow the [Jacket and MSVC setup](../../README.md#build-the-standalone-consumer).
Run the [fixture](../fixtures/collisions.jai) from the project root in
PowerShell. It opens `Basic`, `Math` and `mrknlib` together and needs no
window. Jacket's `Extensions/Raylib` supplies raylib 6.2 for the comparison.

```powershell
foreach ($backend in 'd3d12', 'vulkan') {
    jaic verification/fixtures/collisions.jai -import_dir modules -exe build/collisions.exe - "mrkn_backend=$backend"
    if ($LASTEXITCODE) { throw "Collision fixture build failed for $backend" }
    .\build\collisions.exe
    if ($LASTEXITCODE) { throw "Collision check failed for $backend" }
}
```

Expect one line per group of checks and then `PASS collisions`. The program
exits with code `0` on success. The first mismatch prints `FAIL` with the
check name and exits with code `1`.

The expected values below come from hand calculation and must match exactly.
The [guide](../../modules/mrknlib/collisions.md) states each rule. Rectangles
are written as x, y, width, height.

## Check rectangles

The point checks use (2, 10, 4, 3).

| Case | Expected |
| --- | --- |
| Points (3, 11), (2, 11), (3, 10), (2, 10), (5.999, 12.999) | Inside |
| Points (6, 11), (3, 13), (1.999, 11), (3, 9.999) | Outside |
| (0, 0, 4, 4) and (3, 2, 4, 4) | Overlap (3, 2, 1, 2) |
| The second moved to (5, 2), (4, 0), (-4, 0), (0, 4), (0, -4), (4, 4) or (0, 9) | None |
| The second moved to (3.75, 0), (-3.75, 0), (0, 3.75) or (0, -3.75) | A strip 0.25 wide on that side |
| The second is (1, 2, 2, 1), (-1, -2, 9, 8) or (1, -5, 2, 20) | (1, 2, 2, 1), (0, 0, 4, 4), (1, 0, 2, 4) |
| The second is empty at (2, 2), then at (0, 2) | `check_collision_recs` is true, then false. No intersection either time. |
| A negative width or height | No hit in any test |
| A tile of 0.3 at 0.1 and the next one at 0.1 + 0.3 | None. The exact sum is above its `float32` value, so comparing without rounding fails. |
| (3e38, 3e38, 3e38, 3e38) with itself | The same rectangle |
| The largest `float32` as a size at -8.507062e37 | The same rectangle. The right edge minus x rounds past the `float32` range. |

## Check circles

| Case | Expected |
| --- | --- |
| Center (10, 20), radius 5, points (13, 24) and (5, 20) | Inside |
| Points (13, 24.001) and (15.001, 20) | Outside |
| Point (0.3, 0.4), radius 0.5 | Inside, as in raylib. The `float32` values are slightly outside. |
| Radii 2 and 3 at (10, 20) and (13, 24), then 2 and 2.999 | Overlap, then none |
| Radius 5 at (2, 4) and (4, 4), all scaled by 1e30 and 1e-30 | Inside, outside |
| Radius 5 around (2, 10, 4, 6) from (-3, 12), (11, 12), (4, 5), (4, 21) | Touches each side. 4.999 misses. |
| The same from (-1, 6), (9, 6), (-1, 20), (9, 20) | Touches each corner at 3 across and 4 down. 4.999 misses. |
| The same from (-2, 6) | Misses. The corner is 5.66 away. |
| (16777216, 0, 6, 2) with radius 2 at x = 16777214, and radius 3 at 16777226 | Touches, misses by 1 |

## Check segments

| Case | Expected |
| --- | --- |
| Center (1, 7), segment (0, 0) to (8, 6), radius 5 | Touches at (4, 3). 4.999 misses. |
| Center (1, 3), segment (-6, -3) to (0, 5), radius 2 | Touches. The cross product is 20 and the length is 10. |
| Centers (-3, -4) and (11, 10), radius 5 | Touch the ends. 4.999 misses. |
| Center (16, 12), radius 9.999 | Misses past the end |
| Center (0.5, 0.8), segment (0.1, 0.1) to (0.9, 0.1), radius 0.7 | Touches |
| Center (16777215, 0), segment (-1, 0) to (16777216, 0) in both directions, radius 0 | Touches |
| Center (16777119, 172960), segment (-1, 0) to (16777216, 172961), radius 0 | Touches. The center is 172960 steps of (97, 1) from the start. |
| Threshold 2 on (2, 5) to (8, 5) in both directions | (4, 6.5) hits. (4, 7) and (4, 3) miss. |
| The same past an end | (2, 6) and (8, 6) hit. (1.999, 5) and (8.001, 5) miss. |
| Point (4, 4), segment (0, 0) to (8, 4) | Exactly 2 below, so 2 misses and 2.001 hits |
| Point (4, 4), segment (0, 0) to (4, 8) | Exactly 2 to the right, so 2 misses and 2.001 hits |
| Equal ends, point 5 away | 5 misses and 5.001 hits |

The intersection checks use the first segment (0, 0) to (8, 4).

| Second segment | Expected |
| --- | --- |
| (2, 5) to (6, -1) | (4, 2) |
| Starting at (0, 0), at (8, 4), or starting or ending at (4, 2) | That point |
| (8, 4) to (16, 8), and (4, 2) to (16, 8) | (8, 4), (4, 2) |
| (6, 3) to (2, 1) | (2, 1). Reversing the first segment gives (6, 3). |
| (4, 2) to (4, 2) | (4, 2) |
| (10, 5) to (16, 8), (0, 1) to (8, 5), (5, 2) to (5, 2) | None |
| Ending or starting at (4, 2.001) from below | None |

Crossing diagonals 0.0002 across meet in the middle. Diagonals across the
whole `float32` range meet at (0, 0). Two segments that end on
(1000.3, 0.9) meet there exactly.

Long segments hit or miss alike in every order of their ends. (-1e20, 0) to
(0, 0) crosses (-2, -1) to (0, 1) at (-1, 0). A short segment on the line from
(0, 0) to (2863644672, 8590934016) hits it. The point is the shared one nearest
to the start of the first segment, so it changes with that start. The line from
(-1e9, -3e9) to (1e9, 3e9) misses the parallel segment (0, 1) to (1, 4).

## Check triangles and polygons

The triangle (0, 0), (8, 0), (0, 4) is checked in both windings.

| Case | Expected |
| --- | --- |
| (2, 1), (4, 0.001), (3.999, 2), (0.001, 2) | Inside |
| Edge points (4, 0), (4, 2), (0, 2) and the three corners | Outside |
| (4, -1), (5, 2), (-1, 2), (9, 0), (0, 5) | Outside |
| A triangle on one line, or with a repeated corner | Contains nothing |
| The square (0, 0) to (4, 4) in either direction, and with the first vertex repeated | (2, 2), (0, 2), (2, 0) and (0, 0) are inside |
| The same with (4, 2), (2, 4), the other three corners and points beyond each side | Outside |
| Diamond with corners 4 from the origin | (0, 0) and (-4, 0) are inside. (4, 0), (5, 0) and (-5, 0) are outside. |
| A square with a notch from above | Both arms inside. The notch is outside. Points level with the notch floor follow the same rule. |
| A five-pointed star drawn in one stroke | A tip is inside. The center is outside. |
| 99 decimal points along a slope shared by two triangles | Each is in exactly one polygon |
| No, two or three vertices on a line | Contains nothing |

## Check unusable numbers

Each call starts from input that hits. The fixture replaces one number at a
time with NaN, infinity and negative infinity. Every replacement must return
false and a zero value. A sweep of 200,000 inputs drawn from 0, 1, 3, the
smallest and largest `float32` and values between them checks that each
returned component is finite. A shared point must also lie within the bounds of
both segments.

## Compare with raylib

The fixture runs 200,000 cases per spacing with a fixed seed. Each case runs
all eleven tests. Coordinates are random from -100 to 100, or multiples of a
quarter or a tenth from -12 to 12 steps. The last two produce many exact
contacts. Each output line gives the differences and hits for each test.

| Spacing | Differences allowed |
| --- | --- |
| Quarters | None for rectangles, circles, polygons, `check_collision_point_line` and `check_collision_lines`. Triangles and circles against segments only on a boundary. |
| Random and tenths | Only on a boundary |

On 2026-12-25 with Jacket 0.47.0 the random run had no differences. Quarters
had 11 for `check_collision_circle_line` and 20 for
`check_collision_point_triangle`. Tenths had 887, 62, 14, 260, 543 and 448 for
`check_collision_circle_rec`, `check_collision_circle_line`,
`check_collision_point_line`, `check_collision_point_triangle`,
`check_collision_point_poly` and `check_collision_lines`.

A difference counts as a boundary case when raylib gives the same answer as
mrknlib after the shapes move or grow by at most 0.0002. In these cases a
rounded division or product in raylib lands on the other side of the
boundary, or the decimal input is itself slightly off the boundary.

`get_collision_rec` must match `GetCollisionRec` exactly in every case.
Intersection points must agree within 0.0001. Two known differences are left
out here and checked by hand above. They are equal ends in
`check_collision_point_line` and parallel segments in `check_collision_lines`.

Save the revision, Jacket version, output and exit codes in the
[run folder](../README.md#add-a-product-scenario). After the program exits,
remove only the files this run created in `build/`.
