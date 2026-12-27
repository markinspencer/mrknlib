# Vector and scalar math

`Vector2`, `Vector3` and `Vector4` hold `float32` components. Angles are in radians.
These calls take and return plain values. They allocate nothing and work
without a window.

```jai
#import "Basic";
mrknlib :: #import "mrknlib";

main :: () {
    ship := mrknlib.Vector2.{100, 200};
    target := mrknlib.Vector2.{400, 600};
    print("%\n", mrknlib.normalize(target - ship));
    print("%\n", mrknlib.distance(ship, target));
    print("%\n", mrknlib.move_towards(ship, target, 50));
}
```

This prints `{0.6, 0.8}`, `500` and `{130, 240}`.

## Types

| Type | Fields | Default |
| --- | --- | --- |
| `Vector2`, `Vector3`, `Vector4` | `x, y`, then `z`, then `w` | Zero |
| `Quaternion` | `x, y, z, w` | `w` is 1, which leaves a point unchanged |
| `Matrix` | `_11` to `_44`, the row first and then the column | **All zeros.** Start with [`matrix_identity()`](matrices.md#the-matrix-type). |

All five are types of Jai's `Math` module, where `Matrix` is named `Matrix4`. A
program can import both modules.

## Operators

`+ - * /` work on two vectors of the same type, component by component. They
also take a `float32` on either side, which applies to every component.
`24 / v` divides 24 by each component and `3 - v` subtracts each component
from 3. `-v` negates. Division by a zero component follows IEEE 754 and gives
an infinity or NaN.

## Procedures

`T` is `Vector2`, `Vector3` or `Vector4`. Both vectors in a call have the same type.

| Call | Result |
| --- | --- |
| `inverse_lerp(value, start, end)` | Position of `value` between `start` and `end`. 0.25 is a quarter of the way. Not clamped. |
| `remap(value, input_start, input_end, output_start, output_end)` | The same position in the output range. Not clamped. |
| `wrap(value, low, high)` | `value` moved by whole turns into the range that includes `low` and excludes `high`. |
| `nearly_equal(a, b, tolerance = 0.000001)` | True if `a` and `b` differ by at most `tolerance` times the largest of 1, `abs(a)` and `abs(b)`. Takes `float32` or `T`. Vectors compare each component. |
| `min_components(a, b)`, `max_components(a, b)` | The lesser or greater value of each component. A NaN loses to a number. |
| `clamp_components(v, low, high)` | Each component bounded by the matching components of `low` and `high`. |
| `lerp(start, end, amount)` | Point between two vectors. Extrapolates outside 0 to 1. |
| `cubic_hermite(start, start_tangent, end, end_tangent, amount)` | Point on a cubic curve with the given tangents. |
| `dot(a, b)` | Dot product. |
| `cross(a, b)` | Signed area for `Vector2`. Perpendicular vector for `Vector3`, where x cross y is z. |
| `length(v)`, `length_squared(v)` | Euclidean length and its square. |
| `distance(a, b)`, `distance_squared(a, b)` | Separation of two points and its square. |
| `normalize(v)` | Direction with length 1. Zero stays zero. |
| `clamp_length(v, low, high)` | Same direction with the length bounded. Zero stays zero. |
| `move_towards(v, target, max_distance)` | Step of at most `max_distance` that stops on `target`. A negative distance moves away. |
| `reflect(v, normal)` | `v` mirrored by a surface with a unit normal. |
| `refract(v, normal, ratio)` | Refracted direction for unit inputs. `ratio` is the refractive index on the incoming side divided by the other side. Total internal reflection gives zero. |
| `project_onto(v, axis)`, `reject_from(v, axis)` | Parts of `v` parallel and perpendicular to `axis`. The axis can have any length. |
| `signed_angle(from, to)` | `Vector2` angle from -π to π. Positive from +X to +Y. |
| `line_angle(start, end)` | `Vector2` heading with Y reversed. The line from the origin to (0, 1) gives -π/2. |
| `angle_between(a, b)` | `Vector3` angle from 0 to π. |
| `rotate(v, radians)` | `Vector2` turned about the origin. A positive angle turns +X towards +Y. |
| `rotate(v, rotation)` | `Vector3` turned by a unit `Quaternion`. |
| `vector3_rotate_by_quaternion(v, q)` | The same turn for a quaternion of any length. Other lengths multiply the result by the squared length. |
| `vector3_rotate_by_axis_angle(v, axis, angle)` | `Vector3` turned about an axis of any length. A zero axis leaves `v` unchanged. |
| `perpendicular(v)` | `v` crossed with the axis of its smallest component by magnitude. Ties choose x, then y. The result is not normalized. |
| `orthonormalize(primary, secondary)` | Two unit vectors. The first follows `primary`. The second is at a right angle to it, on the side of `secondary`. |
| `barycentric(point, a, b, c)` | Weights of `a`, `b` and `c` in `x`, `y` and `z`, then `ok`. The point must lie in the triangle's plane. |
| `vector2_transform(v, mat)`, `vector3_transform(v, mat)` | The point `v` after a [matrix](matrices.md), with translation. `vector2_transform` uses z = 0. There is no perspective divide. |

## Cases with no answer

| Input | Result |
| --- | --- |
| `inverse_lerp` with `start == end` | 0 |
| `remap` with an empty input range | `output_start` |
| `wrap` with `low == high` | `low` |
| `project_onto` a zero axis | Zero. `reject_from` returns `v`. |
| `signed_angle`, `angle_between` or `line_angle` without a direction | 0 |
| `orthonormalize` with a zero `primary` | Two zero vectors |
| `orthonormalize` with parallel inputs | The second vector is zero. If rounding leaves the inputs slightly off parallel, the second vector is an arbitrary unit vector at a right angle. |
| `barycentric` with a repeated point, or with the sides from `a` within 0.000001 radians of a line | Zero weights and `false` |
| `barycentric` with a NaN or infinite input, or with an offset from `a` or a weight too large for `float32` | Zero weights and `false` |

## Differences from raymath

- The table above replaces results that raymath computes by dividing by zero.
  raymath also returns π for some angles that involve a zero vector.
- `wrap` never returns `high`. raymath can return it when a value just below
  `low` rounds up.
- `nearly_equal` treats equal infinities as equal and an infinity as different
  from every number. raymath does the opposite.
- Lengths, dot products and cross products use `float64` inside. Vectors with
  components near `1e30` or `1e-30` keep their length and direction. raymath
  overflows or returns zero.
- `normalize` and `refract` return NaN for a NaN input. raymath returns zero,
  except in `Vector3Normalize`.

## raymath to Jai

In this table `n` stands for 2, 3 or 4. `Math` and `Basic` are Jai modules.
Operators and unqualified names come from `mrknlib`.

| raymath | Jai |
| --- | --- |
| `Clamp` | `clamp(value, low, high)` from `Basic`. A NaN value gives `low`, where raymath returns NaN. |
| `Lerp` | `lerp(start, end, amount)` from `Math` |
| `Normalize`, `Remap`, `Wrap` | `inverse_lerp`, `remap`, `wrap` |
| `FloatEquals`, `VectornEquals` | `nearly_equal(a, b)` |
| `VectornZero`, `VectornOne` | `Vector2.{}`, `Vector2.{1, 1}` and the same for the other types |
| `VectornAdd`, `VectornAddValue` | `a + b`, `v + scalar` |
| `VectornSubtract`, `VectornSubtractValue` | `a - b`, `v - scalar` |
| `VectornScale`, `VectornMultiply` | `v * scalar`, `a * b` |
| `VectornDivide`, `VectornInvert` | `a / b`, `1 / v` |
| `VectornNegate` | `-v` |
| `VectornLength`, `VectornLengthSqr` | `length(v)`, `length_squared(v)` |
| `VectornDistance`, `VectornDistanceSqr` | `distance(a, b)`, `distance_squared(a, b)` |
| `VectornDotProduct`, `VectornCrossProduct` | `dot(a, b)`, `cross(a, b)` |
| `VectornNormalize`, `VectornLerp` | `normalize(v)`, `lerp(a, b, amount)` |
| `VectornMin`, `VectornMax` | `min_components(a, b)`, `max_components(a, b)` |
| `VectornClamp`, `VectornClampValue` | `clamp_components(v, low, high)`, `clamp_length(v, low, high)` |
| `VectornMoveTowards` | `move_towards(v, target, max_distance)` |
| `VectornReflect`, `VectornRefract` | `reflect(v, normal)`, `refract(v, normal, ratio)` |
| `Vector2Transform`, `Vector3Transform` | `vector2_transform(v, mat)`, `vector3_transform(v, mat)` |
| `Vector2Angle`, `Vector2LineAngle`, `Vector3Angle` | `signed_angle(a, b)`, `line_angle(start, end)`, `angle_between(a, b)` |
| `Vector2Rotate` | `rotate(v, radians)` |
| `Vector3RotateByQuaternion`, `Vector3RotateByAxisAngle` | `vector3_rotate_by_quaternion(v, q)`, `vector3_rotate_by_axis_angle(v, axis, angle)` |
| `Vector3Perpendicular`, `Vector3Project`, `Vector3Reject` | `perpendicular(v)`, `project_onto(v, axis)`, `reject_from(v, axis)` |
| `Vector3OrthoNormalize` | `first, second := orthonormalize(a, b)` |
| `Vector3CubicHermite` | `cubic_hermite(start, start_tangent, end, end_tangent, amount)` |
| `Vector3Barycenter` | `weights, ok := barycentric(point, a, b, c)` |
| `Vector3ToFloatV`, `Vector3ToFloat` | `(cast(*[3] float32) *v).*` copies x, y, z. Without `.*` it points into `v`. |
| `MatrixToFloatV`, `MatrixToFloat` | `transpose(matrix).floats` lists the columns in order. The translation is at indices 12 to 14. Without `transpose` the rows come in order. |
| `PI` | `PI` from `Math` |
| `DEG2RAD`, `RAD2DEG` | The same names |
| `EPSILON` | The default `tolerance` of `nearly_equal` |
| `Vector4UnitW` and the other vector constants | Literals such as `Vector4.{0, 0, 0, 1}` |
| `QuaternionUnitX`, `QuaternionZeros`, `QuaternionOnes` | `Quaternion.{}`, `Quaternion.{w = 0}`, `Quaternion.{1, 1, 1, 1}` |
| `MatrixUnit` | `matrix_identity()` |

The [matrix guide](matrices.md) covers `Vector3Unproject` and the matrix and
quaternion functions.

See the [vector scenario](../../verification/scenarios/vectors.md) for the checks.
