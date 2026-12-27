# Matrices and quaternions

These calls build and combine 4×4 matrices and rotations. They use the types
and operators from the [vector guide](vectors.md). Angles are in radians,
including fields of view. The calls take and return plain values, allocate
nothing and work without a window.

```jai
#import "Basic";
#import "mrknlib";

main :: () {
    turn := rotation_about(.{0, 0, 1}, 1.5707963);
    model := compose_matrix(.{10, 0, 0}, turn, .{2, 2, 2});
    print("%\n", apply(model, Vector3.{1, 0, 5}));

    back, ok := inverse_matrix(model);
    if ok print("%\n", apply(back, Vector3.{10, 2, 10}));
}
```

The turn takes +X to +Y, so this prints `{10, 2, 10}` and `{1, 0, 5}`, apart
from rounding.

## Product order

`a * b` applies `b` first, for matrices and for quaternions. To move a
turned object, write `shift * turn`.

raymath uses the opposite order for its two products:

| raymath | Applied first | Jai |
| --- | --- | --- |
| `MatrixMultiply(A, B)` | `A` | `B * A` |
| `QuaternionMultiply(a, b)` | `b` | `a * b` |

Swap the operands when you port `MatrixMultiply`. Keep them in place when you
port `QuaternionMultiply`.

## Matrices

| Call | Result |
| --- | --- |
| `a + b`, `a - b`, `matrix * scalar`, `a * b` | Sum, difference, scaled entries and product. |
| `apply(matrix, v)` | A `Vector2` or `Vector3` point with translation, or all four components of a `Vector4`. There is no perspective divide. |
| `trace(matrix)`, `transpose(matrix)` | Sum of the diagonal, and rows exchanged with columns. |
| `determinant(matrix)` | Signed determinant. A value outside the `float32` range becomes zero or an infinity, so use `inverse_matrix` to test for an inverse. |
| `inverse_matrix(matrix)` | The inverse, then `ok`. |
| `translation_matrix(offset)`, `scaling_matrix(factors)` | Movement and per-axis scale from a `Vector3`. |
| `rotation_matrix(axis, radians)` | Right-handed turn about an axis of any length. |
| `rotation_matrix(rotation)` | The same turn as a unit quaternion. |
| `compose_matrix(translation, rotation, scale)` | Scales, then rotates, then translates. Pass a unit quaternion. Other lengths multiply the scale by the squared length, as `vector3_rotate_by_quaternion` does. |
| `decompose_matrix(matrix)` | Translation, rotation, scale, then `ok`. |

`decompose_matrix` reads the last row as (0, 0, 0, 1) and drops shear. For
any product of translation, rotation and scale, `compose_matrix` rebuilds the
matrix from the parts. Nonzero scales must be between about 1e-37 and 1e38. A
reflected matrix has several valid answers. This one makes all three scales
negative, as raymath does. An axis with scale zero gets a direction that
completes the rotation.

## Projections and views

| Call | Result |
| --- | --- |
| `perspective_matrix(fov_y, aspect, near, far)` | Symmetric perspective, then `ok`. `aspect` is width divided by height. |
| `frustum_matrix(left, right, bottom, top, near, far)` | Perspective from bounds on the near plane, then `ok`. |
| `orthographic_matrix(left, right, bottom, top, near, far)` | Parallel projection, then `ok`. |
| `look_at_matrix(eye, target, up)` | World to view, then `ok`. |
| `unproject(point, projection, view)` | World position of normalized device coordinates, then `ok`. |

These follow raymath. View space is right-handed. X points right, Y points up
and the camera looks along -Z. `near` and `far` are distances in front of the
camera. After the perspective divide, x, y and z run from -1 to 1, with z = -1
on the near plane.

They are for your own math. The renderer does not use them. `begin_3d` takes a
`Camera3D` and applies its own depth range and vertical direction, so do not
combine these matrices with positions the renderer has projected.

To project a point, multiply and divide:

```jai
clip := apply(projection * view, Vector4.{point.x, point.y, point.z, 1});
device := Vector3.{clip.x, clip.y, clip.z} / clip.w;
```

## Quaternions

A `Quaternion` holds a rotation. `q` and `-q` are the same rotation.

| Call | Result |
| --- | --- |
| `a + b`, `a - b`, `a / b`, `q + scalar`, `q - scalar`, `q * scalar`, `-q` | Each component on its own. |
| `a * b` | Applies `b`, then `a`. |
| `dot(a, b)`, `length(q)`, `normalize(q)` | As for vectors. `normalize` turns zero into the identity. |
| `quaternion_normalize(q)` | The same, but zero stays zero. |
| `nearly_equal(a, b, tolerance = 0.000001)` | True if `a` is close to `b` or to `-b`. |
| `inverse_rotation(q)` | Multiplicative inverse for any length, then `ok`. |
| `rotation_about(axis, radians)` | Turn about an axis of any length. |
| `rotation_between(from, to)` | Shortest turn between two directions of any length. |
| `rotation_from_euler(radians)` | Turns about X by `radians.x`, then Y, then Z. |
| `axis_angle(q)` | Unit axis, then an angle from 0 to 2π. |
| `euler_angles(q)` | X, Y and Z angles for `rotation_from_euler`. Y stays within a quarter turn. X and Z stay within half a turn. |
| `lerp(a, b, amount)` | Blends the four components. The length is not kept. |
| `slerp(a, b, amount)` | Turns at a constant rate along the shorter path. Continues past the ends outside 0 to 1. |
| `quaternion_slerp(a, b, amount)` | The same for quaternions of any length. |
| `cubic_hermite(start, start_tangent, end, end_tangent, amount)` | Point on a cubic curve, normalized. |
| `rotate(v, q)` | A `Vector3` turned by a unit quaternion. |
| `vector3_rotate_by_quaternion(v, q)` | The same turn. Other lengths multiply the result by the squared length. |

`rotate` and `slerp` come from Jai's `Math` and need unit quaternions. The
calls with raymath's names accept any length. So do `axis_angle` and
`euler_angles`, which use only the rotation.

`Quaternion` is the type of Jai's `Math` module, so a program can import both
modules.

## Failures

Calls that return `ok` give a usable default with `false`. NaN and infinite
inputs give `false`. `decompose_matrix` ignores them in the last row.

| Call | Returns `false` for | Default |
| --- | --- | --- |
| `inverse_matrix` | A singular matrix, or an inverse that overflows or becomes singular in `float32` | Identity |
| `perspective_matrix` | A field of view outside 0 to π, a zero aspect or distance, equal distances, or an entry that overflows | Identity |
| `frustum_matrix`, `orthographic_matrix` | Equal bounds, or an entry that overflows. For a frustum, also a zero distance. | Identity |
| `look_at_matrix` | An eye on its target, an up direction that is zero or parallel to the view, or an offset that overflows | Identity |
| `unproject` | A singular matrix, a point at infinity, or a result that overflows | Zero |
| `inverse_rotation` | A zero quaternion, or an inverse that overflows | Identity |
| `decompose_matrix` | A scale that overflows. The last row is not checked. | No translation, no turn and scale 1 |

A matrix is singular when its determinant is zero within `float64` rounding.
Uniform scales of `1e-24` and `1e24` still invert. Rounding can hide the
exact case in `look_at_matrix`. If `up` is parallel only before rounding, the
view can roll to any angle.

## Cases with a chosen answer

| Input | Result |
| --- | --- |
| Zero axis in `rotation_about` or `rotation_matrix` | Identity |
| Zero vector in `rotation_between` | Identity |
| Opposite directions in `rotation_between` | Half turn about an axis at a right angle to `from` |
| Identity or zero in `axis_angle` | Axis +X and angle 0. For (0, 0, 0, -1) the angle is 2π. |
| `euler_angles` with Y at a quarter turn up or down | X is 0 and Z holds the rest of the turn |
| `slerp` between equal rotations | The start |
| `slerp` between rotations half a turn apart | Either of the two equal paths |
| `quaternion_slerp` with one zero quaternion | The other rotation, or zero at the zero end |
| Zero scale in `decompose_matrix` | Scale 0 and a unit rotation. A diagonal matrix gives no turn. |

## Differences from raymath

- raymath returns NaN, infinities or a singular matrix for most inputs in the
  failure table. It returns a zero quaternion unchanged from
  `QuaternionInvert`. It accepts a field of view of π or more, which flips
  the image.
- Determinants, inverses and unprojection use `float64` inside. raymath loses
  small and large scales, and nearly singular matrices lose digits.
- For a zero axis, `MatrixRotate` returns a scale by the cosine of the angle.
  `QuaternionFromVector3ToVector3` returns a zero quaternion for a zero vector.
- `QuaternionFromVector3ToVector3` treats directions within about 0.0014
  radians of opposite as opposite. `rotation_between` still ends on `to`.
- `QuaternionSlerp` switches to a normalized linear blend when the quaternions
  are less than about 18 degrees apart, which is 36 degrees of turn. Its
  result can be off by 0.0005. It expects unit inputs.
- `QuaternionToAxisAngle` returns axis +X for turns below about 0.0005
  radians. `axis_angle` keeps the axis. raymath also gives a zero axis and an
  angle of π for a zero quaternion.
- `QuaternionToEuler` reads X and Z from rounding noise when Y is a quarter
  turn, so its angles can rebuild a different rotation.
- `QuaternionFromMatrix` expects a pure rotation. `decompose_matrix` removes
  scale first.
- With a zero scale or parallel columns, `MatrixDecompose` can return a
  quaternion that is not a rotation and does not rebuild the matrix.
- `nearly_equal` treats infinities as the [vector guide](vectors.md#differences-from-raymath)
  describes.

## raymath to Jai

| raymath | Jai |
| --- | --- |
| `MatrixDeterminant`, `MatrixTrace`, `MatrixTranspose` | `determinant(m)`, `trace(m)`, `transpose(m)` |
| `MatrixInvert` | `result, ok := inverse_matrix(m)` |
| `MatrixIdentity` | `Matrix.{}` |
| `MatrixAdd`, `MatrixSubtract`, `MatrixMultiplyValue` | `a + b`, `a - b`, `m * value` |
| `MatrixMultiply(A, B)` | `B * A` |
| `MatrixTranslate`, `MatrixScale` | `translation_matrix(.{x, y, z})`, `scaling_matrix(.{x, y, z})` |
| `MatrixRotate` | `rotation_matrix(axis, angle)` |
| `MatrixRotateX`, `MatrixRotateY`, `MatrixRotateZ` | `rotation_matrix(.{1, 0, 0}, angle)` with the matching axis |
| `MatrixRotateXYZ(a)` | `rotation_matrix(.{1, 0, 0}, a.x) * rotation_matrix(.{0, 1, 0}, a.y) * rotation_matrix(.{0, 0, 1}, a.z)`, which turns about Z first |
| `MatrixRotateZYX(a)` | `rotation_matrix(rotation_from_euler(a))`, which turns about X first |
| `MatrixFrustum`, `MatrixPerspective`, `MatrixOrtho` | `frustum_matrix`, `perspective_matrix`, `orthographic_matrix` with the same arguments |
| `MatrixLookAt` | `look_at_matrix(eye, target, up)` |
| `MatrixToFloatV` | [Packed floats](vectors.md#raymath-to-jai) |
| `Vector3Unproject` | `world, ok := unproject(point, projection, view)` |
| `QuaternionAdd`, `QuaternionAddValue` | `a + b`, `q + value` |
| `QuaternionSubtract`, `QuaternionSubtractValue` | `a - b`, `q - value` |
| `QuaternionScale`, `QuaternionDivide` | `q * value`, `a / b` |
| `QuaternionIdentity` | `Quaternion.{}` |
| `QuaternionLength`, `QuaternionNormalize` | `length(q)`, `quaternion_normalize(q)` |
| `QuaternionInvert` | `result, ok := inverse_rotation(q)` |
| `QuaternionMultiply(a, b)` | `a * b` |
| `QuaternionLerp`, `QuaternionNlerp` | `lerp(a, b, amount)`, `normalize(lerp(a, b, amount))` |
| `QuaternionSlerp` | `quaternion_slerp(a, b, amount)` |
| `QuaternionCubicHermiteSpline` | `cubic_hermite(start, start_tangent, end, end_tangent, amount)` |
| `QuaternionFromVector3ToVector3` | `rotation_between(from, to)` |
| `QuaternionFromMatrix` | `_, rotation := decompose_matrix(m)` |
| `QuaternionToMatrix` | `rotation_matrix(q)` |
| `QuaternionFromAxisAngle` | `rotation_about(axis, angle)` |
| `QuaternionToAxisAngle` | `axis, radians := axis_angle(q)` |
| `QuaternionFromEuler(pitch, yaw, roll)` | `rotation_from_euler(.{pitch, yaw, roll})` |
| `QuaternionToEuler` | `euler_angles(q)` |
| `QuaternionTransform(q, m)` | `apply(m, Vector4.{q.x, q.y, q.z, q.w})` |
| `QuaternionEquals` | `nearly_equal(a, b)` |
| `MatrixCompose` | `compose_matrix(translation, rotation, scale)` |
| `MatrixDecompose` | `translation, rotation, scale, ok := decompose_matrix(m)` |

See the [matrix scenario](../../verification/scenarios/matrices.md) for the checks.
