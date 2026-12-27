# Verify rays, boxes and spheres on Windows

This checks the 3D tests of the
[collision guide](../../modules/mrknlib/collisions.md#spheres-boxes-and-rays-in-3d).
Follow the [Jacket and MSVC setup](../../README.md#build-the-standalone-consumer).
Run the [fixture](../fixtures/collisions_3d.jai) from the project root in
PowerShell. It needs no window. Jacket's `Extensions/Raylib` supplies raylib 6.2 for
the comparison.

```powershell
New-Item -ItemType Directory -Force build | Out-Null
foreach ($backend in 'd3d12', 'vulkan') {
    jaic verification/fixtures/collisions_3d.jai -import_dir modules -exe build/collisions_3d.exe - "mrkn_backend=$backend"
    if ($LASTEXITCODE) { throw "3D collision fixture build failed for $backend" }
    .\build\collisions_3d.exe
    if ($LASTEXITCODE) { throw "3D collision check failed for $backend" }
}
```

Expect three lines that begin with `raylib with` and then `PASS 3D collisions`. The first
mismatch prints `FAIL` with the name of the check and exits with code `1`.

## Calculated by hand

Distances and points must match exactly, normals to 0.0000001.

| Case | Expected |
| --- | --- |
| Spheres at (10, 20, 30) and (12, 23, 36), offset (2, 3, 6) | Distance 7. Radii 3 and 4 touch, 3 and 3.999 do not. |
| Spheres at the origin and (12, 23, 36), scaled by 1e30 and 1e-30 | Distance 44.37. Radii 3 and 42 overlap, 3 and 41 do not. |
| Box (0, 0, 0) to (2, 4, 6), moved by its own size along each axis | Touches. 0.001 farther it does not. |
| Box (2, 10, 20) to (6, 16, 28), sphere 2, 3 and 6 beyond each corner | Radius 7 touches, 6.999 does not |
| The same, 3 and 4 beyond an edge, or 5 beyond a side | Radius 5 touches, 4.999 does not |
| Sphere of radius 5 at (1, 2, 3), ray from (1, 2, 13) down Z | Distance 5 at (1, 2, 8), normal (0, 0, 1). With direction (0, 0, -2) the distance is 2.5. |
| The same sphere, ray from inside at (1, 2, 6) along Y | Distance 4 at (1, 6, 6), normal (0, -0.8, -0.6) |
| The same sphere, ray at height 8 and at 8.001 | Touches at (1, 2, 8), misses |
| Rays at, from, along and past each side of a box, from inside and with direction (1, 1, 0) at an edge | See the [table of rays](../../modules/mrknlib/collisions.md#what-a-ray-hits) |
| Triangle (0, 0, 0), (4, 0, 0), (0, 4, 0), ray down Z from height 5 | Distance 5, normal (0, 0, 1) from above and from below. Edges and corners hit, 0.001 beside them does not. |
| The same triangle, 4096 times smaller | Hit |
| Sphere of radius 1 from 268,435,456 units away, and of radius 1/262144 from 1024 units | A ray at the center gives the point in front with a normal against the ray. One at the rim touches. One 1.001 or 2 radii beside the center misses. |
| Start a hair inside a sphere of radius 1, direction along the surface | Hit at distance 0 within 0.000001, normal toward the center |
| Box and triangle whose top lies at height 12, ray from height 1e20 | Point (0, 0, 12), not a point outside the object |
| Triangle with sides 1 and 1/8388608 | Hit |
| Triangle (0, 0, 0), (1, 0, 0), (0, 1, 0), start (0, 0.25, 0.00000001), direction (1, 0, -0.00000005) | Hit at distance 0.2, point (0.2, 0.25, 0) |
| Start 0.000001 and 0.0000011 above a triangle | Misses, hits |
| Direction equal to the first corner of a triangle, start at the origin, once from a camera that looks at (1, 1, 1) and once (1, 0.2, 0.3) | Hit at distance 1 exactly at the corner. With the corner moved by 0.0000002 the ray misses. |
| Folded quad whose halves lie at heights 0.5 and 1.5 | 1.5 from above, also from heights 1e8 and 1e20, where both distances round to the same number. 0.5 from below. |
| Folded quad whose halves lie 1/524288 apart, ray from height 100 | The upper half with its normal, although both distances round to 99.5 |

## Unusable numbers

Each call starts from input that hits. The fixture replaces one number at a time with NaN,
infinity and negative infinity and expects no hit and zero in every field. For each call
200,000 inputs drawn from 0, 1, 3, very large and very small numbers must give no hit, or a
point on the object, a finite distance of at least 0 and a normal of length 1. The normal is
zero only for a sphere of radius 0.

## Corners and edges

These rays are random. Triangles or quads with too little area and rays at a flat angle are
drawn again or left out, as the numbers say.

- Up to 200,000 rays run exactly at a corner of a triangle and must hit. The same rays aimed
  0.0001 outside the corner must miss. Left out are triangles with an area below 0.5 and angles
  whose sine is below 0.1.
- Up to 100,000 rays run at most 0.0000015 beside a corner that six triangles share. At least
  one of the six must be hit. Left out are starts closer than 1 to the corner.
- Exactly 200,000 rays run at the line between the halves of a quad and must hit. Quads with an
  area below 1 and angles whose sine is below 0.01 are drawn again and do not count.

## Compare with raylib and with whole numbers

The fixture runs 200,000 cases per call and spacing with a fixed seed, 4.2 million in total.
Coordinates are random from -10 to 10, or multiples of a quarter or a tenth from -12 to 12
steps. Quarters and tenths produce many contacts at an edge, a corner or a surface. The output
gives differences, hits and compared hits for each call.

The three tests without a ray must agree with raylib in every case. For the four tests with a
ray three checks apply.

1. **Whole numbers decide each hit for quarters and tenths.** The fixture turns every `float32`
   into a whole number and calculates with 64 and 128 bits, without rounding. For quarters
   mrknlib must give exactly this answer. For tenths it may differ only if the ray passes the
   rim closer than about one part in 10^14. With the seed of the fixture one case of 800,000
   needs that exception.
2. **The geometry decides each point and normal, at every spacing.** The point must lie on the
   ray within 0.00002. It must lie in the plane of a triangle or quad within 0.00002 and between
   its outermost coordinates, inside a box and exactly on the side that the normal names, and on
   a sphere within a millionth of its largest coordinate or radius. The normal of a sphere or
   box must point against the ray. The normal of a triangle or quad must be perpendicular to its
   sides within 0.00001 and point to the side from which the corners run counterclockwise.
3. **raylib must give the same result.** Hit or miss is compared in every case, and random
   coordinates allow no difference. Distance, point and normal must agree within 0.002. For
   quarters and tenths the output counts the differences. There the first two checks decide who
   is right.

Distance, point and normal are not compared with raylib in the places where its values are
rounded strongly or wrong. The first two checks still apply there.

- raylib reports a negative distance.
- The sine of the angle between ray and surface is below 0.1.
- The sphere has a radius below 0.1.
- The point on a box is closer to an edge than 0.4% of the size of the box, or the box has no
  thickness.

raylib gets a direction of length 1 for spheres, and its distance is converted back.

On 2026-12-26 with Jacket 0.47.0 both backends gave these differences. The random run had none.

| Call | Quarters | Tenths |
| --- | --- | --- |
| `get_ray_collision_sphere` | 23 | 79 |
| `get_ray_collision_box` | 2157 | 2296 |
| `get_ray_collision_triangle` | 2 | 51 |
| `get_ray_collision_quad` | 0 | 62 |

Of the 4453 differences of the box, 4302 are rays that start level with one of its sides and
lead away from it, and 21 run in the plane of a box without thickness. raylib reports a hit
there, see the [differences](../../modules/mrknlib/collisions.md#differences-from-raylib-in-3d).
The other 130 pass at or near an edge or a corner, where rounding decides in raylib.
