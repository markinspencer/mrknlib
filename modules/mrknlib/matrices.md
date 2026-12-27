# Matrices and quaternions

**An empty `Matrix` is all zeros and sends every point to the origin.** Start
with `matrix_identity()`.

These calls build and combine 4×4 matrices and rotations. They have raymath's
names in lower case with underscores. Angles are in radians, including fields of
view. `DEG2RAD` and `RAD2DEG` convert, for example `90 * DEG2RAD`. The calls take
and return plain values, allocate nothing and work without a window.

```jai
#import "Basic";
#import "mrknlib";

main :: () {
    turn := quaternion_from_axis_angle(.{0, 0, 1}, 90 * DEG2RAD);
    model := matrix_compose(.{10, 0, 0}, turn, .{2, 2, 2});
    print("%\n", vector3_transform(.{1, 0, 5}, model));

    back, ok := matrix_invert(model);
    if ok print("%\n", vector3_transform(.{10, 2, 10}, back));
}
```

The turn takes +X to +Y, so this prints `{10, 2, 10}` and `{1, 0, 5}`, apart
from rounding.

## The Matrix type

`Matrix` is `Matrix4` of Jai's `Math` module. Its fields are `_11` to `_44`, the
row first and then the column. The translation is in `_14`, `_24` and `_34`.

`m: Matrix;` and `Matrix.{}` are all zeros. To set single fields, start with the
identity:

```jai
model := matrix_identity();
model._14 = 10;
```

`floats` lists the 16 values row by row. raymath's `MatrixToFloatV` lists them
column by column, which is `transpose(matrix).floats`.

## Product order

`a * b` applies `b` first, for matrices and for quaternions. To move a
turned object, write `shift * turn`. `matrix_multiply` has raymath's order, so
`matrix_multiply(turn, shift)` is the same matrix.

| raymath | Applied first | Jai |
| --- | --- | --- |
| `MatrixMultiply(left, right)` | `left` | `matrix_multiply(left, right)` or `right * left` |
| `QuaternionMultiply(a, b)` | `b` | `a * b` |

## Matrices

| Call | Result |
| --- | --- |
| `matrix_identity()` | The matrix that changes nothing. |
| `a + b`, `a - b`, `matrix * scalar`, `a * b` | Sum, difference, scaled entries and product. |
| `matrix_multiply(left, right)` | The product that applies `left` first. |
| `vector2_transform(v, mat)`, `vector3_transform(v, mat)` | The point `v` after the matrix, with translation. `vector2_transform` uses z = 0. There is no perspective divide. |
| `mat * v` | All four components of a `Vector4`. |
| `matrix_trace(mat)`, `transpose(mat)` | Sum of the diagonal, and rows exchanged with columns. |
| `matrix_determinant(mat)` | Signed determinant. A value outside the `float32` range becomes zero or an infinity, so use `matrix_invert` to test for an inverse. |
| `matrix_invert(mat)` | The inverse, then `ok`. |
| `matrix_translate(x, y, z)`, `matrix_scale(x, y, z)` | Movement and scale along each axis. |
| `matrix_rotate(axis, angle)` | Right-handed turn about an axis of any length. |
| `matrix_rotate_x(angle)`, `matrix_rotate_y(angle)`, `matrix_rotate_z(angle)` | Turn about one axis. |
| `matrix_rotate_xyz(angle)` | Turns about Z by `angle.z`, then Y, then X. |
| `matrix_rotate_zyx(angle)` | Turns about X by `angle.x`, then Y, then Z. |
| `quaternion_to_matrix(q)` | The turn of a unit quaternion. |
| `matrix_compose(translation, rotation, scale)` | Scales, then rotates, then translates. Pass a unit quaternion. Other lengths multiply the scale by the squared length, as `vector3_rotate_by_quaternion` does. |
| `matrix_decompose(mat)` | Translation, rotation, scale, then `ok`. |

`matrix_decompose` reads the last row as (0, 0, 0, 1) and drops shear. For
any product of translation, rotation and scale, `matrix_compose` rebuilds the
matrix from the parts. Nonzero scales must be between about 1e-37 and 1e38. A
reflected matrix has several valid answers. This one makes all three scales
negative, as raymath does. An axis with scale zero gets a direction that
completes the rotation.

Jai's `Math` has calls named `determinant` and `inverse` too. They calculate in
`float32`, so they lose very small and very large scales. `inverse` also returns
`success` first. Use the calls of the table.

## Projections and views

| Call | Result |
| --- | --- |
| `matrix_perspective(fov_y, aspect, near_plane, far_plane)` | Symmetric perspective, then `ok`. `aspect` is width divided by height. |
| `matrix_frustum(left, right, bottom, top, near_plane, far_plane)` | Perspective from bounds on the near plane, then `ok`. |
| `matrix_ortho(left, right, bottom, top, near_plane, far_plane)` | Parallel projection, then `ok`. |
| `matrix_look_at(eye, target, up)` | World to view, then `ok`. |
| `vector3_unproject(source, projection, view)` | World position of normalized device coordinates, then `ok`. |

These follow raymath. View space is right-handed. X points right, Y points up
and the camera looks along -Z. `near_plane` and `far_plane` are distances in
front of the camera. After the perspective divide, x, y and z run from -1 to 1, with z = -1
on the near plane.

They are for your own math. The renderer does not use them. `begin_mode_3d` takes a
`Camera3D` and applies its own depth range and vertical direction, so do not
combine these matrices with positions the renderer has projected.

To project a point, multiply and divide:

```jai
clip := projection * view * Vector4.{point.x, point.y, point.z, 1};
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
| `quaternion_invert(q)` | Multiplicative inverse for any length, then `ok`. |
| `quaternion_from_axis_angle(axis, angle)` | Turn about an axis of any length. |
| `quaternion_from_vector3_to_vector3(from, to)` | Shortest turn between two directions of any length. |
| `quaternion_from_euler(pitch, yaw, roll)` | Turns about X by `pitch`, then about Y by `yaw`, then about Z by `roll`. |
| `quaternion_from_matrix(mat)` | The rotation of a matrix. Translation, scale and shear are ignored. |
| `quaternion_to_axis_angle(q)` | Unit axis, then an angle from 0 to 2π. |
| `quaternion_to_euler(q)` | X, Y and Z angles for `quaternion_from_euler`. Y stays within a quarter turn. X and Z stay within half a turn. |
| `quaternion_transform(q, mat)` | The matrix times the four components. |
| `lerp(a, b, amount)` | Blends the four components. The length is not kept. |
| `quaternion_nlerp(q1, q2, amount)` | The same with length 1, or zero if the blend has no length. |
| `slerp(a, b, amount)` | Turns at a constant rate along the shorter path. Continues past the ends outside 0 to 1. |
| `quaternion_slerp(q1, q2, amount)` | The same for quaternions of any length. |
| `quaternion_cubic_hermite_spline(q1, out_tangent1, q2, in_tangent2, t)` | Point on a cubic curve, normalized. |
| `rotate(v, q)` | A `Vector3` turned by a unit quaternion. |
| `vector3_rotate_by_quaternion(v, q)` | The same turn. Other lengths multiply the result by the squared length. |

`rotate` and `slerp` come from Jai's `Math` and need unit quaternions. The
calls with `quaternion_` in front accept any length. `quaternion_to_matrix`
gives a rotation only for unit quaternions, as in raymath.

To blend two rotations, use `quaternion_slerp`. `quaternion_nlerp` does not look
for the shorter path. `q` and `-q` are the same rotation, but halfway between
them it returns zero, as in raymath. `vector3_rotate_by_quaternion` with zero
gives the origin.

`Quaternion` is the type of Jai's `Math` module, so a program can import both
modules.

## Failures

Calls that return `ok` give a usable default with `false`. NaN and infinite
inputs give `false`. `matrix_decompose` ignores them in the last row.

| Call | Returns `false` for | Default |
| --- | --- | --- |
| `matrix_invert` | A singular matrix, or an inverse that overflows or becomes singular in `float32` | Identity |
| `matrix_perspective` | A field of view outside 0 to π, a zero aspect or distance, equal distances, or an entry that overflows | Identity |
| `matrix_frustum`, `matrix_ortho` | Equal bounds, or an entry that overflows. For a frustum, also a zero distance. | Identity |
| `matrix_look_at` | An eye on its target, an up direction that is zero or parallel to the view, or an offset that overflows | Identity |
| `vector3_unproject` | A singular matrix, a point at infinity, or a result that overflows | Zero |
| `quaternion_invert` | A zero quaternion, or an inverse that overflows | Identity |
| `matrix_decompose` | A scale that overflows. The last row is not checked. | No translation, no turn and scale 1 |

A matrix is singular when its determinant is zero within `float64` rounding.
Uniform scales of `1e-24` and `1e24` still invert. Rounding can hide the
exact case in `matrix_look_at`. If `up` is parallel only before rounding, the
view can roll to any angle.

## Cases with a chosen answer

| Input | Result |
| --- | --- |
| Zero axis in `quaternion_from_axis_angle` or `matrix_rotate` | Identity |
| Zero vector in `quaternion_from_vector3_to_vector3` | Identity |
| Opposite directions in `quaternion_from_vector3_to_vector3` | Half turn about an axis at a right angle to `from` |
| Identity or zero in `quaternion_to_axis_angle` | Axis +X and angle 0. For (0, 0, 0, -1) the angle is 2π. |
| `quaternion_to_euler` with Y at a quarter turn up or down | X is 0 and Z holds the rest of the turn |
| `slerp` between equal rotations | The start |
| `slerp` between rotations half a turn apart | Either of the two equal paths |
| `quaternion_slerp` with one zero quaternion | The other rotation, or zero at the zero end |
| Zero scale in `matrix_decompose` | Scale 0 and a unit rotation. A diagonal matrix gives no turn. |
| `quaternion_from_matrix` where `matrix_decompose` returns `false` | Identity |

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
  radians of opposite as opposite. Here the turn still ends on `to`.
- `QuaternionSlerp` switches to a normalized linear blend when the quaternions
  are less than about 18 degrees apart, which is 36 degrees of turn. Its
  result can be off by 0.0005. It expects unit inputs.
- `QuaternionToAxisAngle` returns axis +X for turns below about 0.0005
  radians. Here the axis stays. raymath also gives a zero axis and an
  angle of π for a zero quaternion.
- `QuaternionToEuler` reads X and Z from rounding noise when Y is a quarter
  turn, so its angles can rebuild a different rotation.
- `QuaternionFromMatrix` expects a pure rotation. `quaternion_from_matrix`
  removes scale and shear first.
- With a zero scale or parallel columns, `MatrixDecompose` can return a
  quaternion that is not a rotation and does not rebuild the matrix.
- `nearly_equal` treats infinities as the [vector guide](vectors.md#differences-from-raymath)
  describes.

## raymath to Jai

| raymath | Jai |
| --- | --- |
| `MatrixDeterminant`, `MatrixTrace`, `MatrixTranspose` | `matrix_determinant(m)`, `matrix_trace(m)`, `transpose(m)` |
| `MatrixInvert` | `result, ok := matrix_invert(m)` |
| `MatrixIdentity` | `matrix_identity()` |
| `MatrixAdd`, `MatrixSubtract`, `MatrixMultiplyValue` | `a + b`, `a - b`, `m * value` |
| `MatrixMultiply` | `matrix_multiply(left, right)` |
| `MatrixTranslate`, `MatrixScale` | `matrix_translate(x, y, z)`, `matrix_scale(x, y, z)` |
| `MatrixRotate`, `MatrixRotateX`, `MatrixRotateY`, `MatrixRotateZ`, `MatrixRotateXYZ`, `MatrixRotateZYX` | `matrix_rotate(axis, angle)`, `matrix_rotate_x(angle)`, `matrix_rotate_y`, `matrix_rotate_z`, `matrix_rotate_xyz`, `matrix_rotate_zyx` |
| `MatrixFrustum`, `MatrixPerspective`, `MatrixOrtho` | `matrix_frustum`, `matrix_perspective`, `matrix_ortho` with the same arguments, then `ok` |
| `MatrixLookAt` | `view, ok := matrix_look_at(eye, target, up)` |
| `MatrixToFloatV` | `transpose(m).floats` |
| `Vector2Transform`, `Vector3Transform` | `vector2_transform(v, m)`, `vector3_transform(v, m)` |
| `Vector3Unproject` | `world, ok := vector3_unproject(source, projection, view)` |
| `QuaternionAdd`, `QuaternionAddValue` | `a + b`, `q + value` |
| `QuaternionSubtract`, `QuaternionSubtractValue` | `a - b`, `q - value` |
| `QuaternionScale`, `QuaternionDivide` | `q * value`, `a / b` |
| `QuaternionIdentity` | `Quaternion.{}` |
| `QuaternionLength`, `QuaternionNormalize` | `length(q)`, `quaternion_normalize(q)` |
| `QuaternionInvert` | `result, ok := quaternion_invert(q)` |
| `QuaternionMultiply(a, b)` | `a * b` |
| `QuaternionLerp`, `QuaternionNlerp` | `lerp(a, b, amount)`, `quaternion_nlerp(a, b, amount)` |
| `QuaternionSlerp` | `quaternion_slerp(a, b, amount)` |
| `QuaternionToAxisAngle` | `axis, angle := quaternion_to_axis_angle(q)` |
| `QuaternionEquals` | `nearly_equal(a, b)` |
| `MatrixDecompose` | `translation, rotation, scale, ok := matrix_decompose(m)` |
| The other `Quaternion` functions and `MatrixCompose` | The same names in lower case with the same arguments, for example `quaternion_from_euler(pitch, yaw, roll)` |

See the [matrix scenario](../../verification/scenarios/matrices.md) for the checks.
