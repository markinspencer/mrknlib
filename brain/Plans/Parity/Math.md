# Math for vectors, matrices and rotations

[Parity tracker](../Parity.md) · [Jai reuse audit](Jai.md#math) · [raymath in raylib 6.2](https://github.com/raysan5/raylib/blob/02566453880e06bec97f5b8160fa6fe1e98397ca/src/raymath.h) · [Vectors](../../../modules/mrknlib/vectors.md) · [Matrices and rotations](../../../modules/mrknlib/matrices.md)

[What the columns mean](../Parity.md#coverage-rules). The guides list the differences from raymath. `Vector2`, `Vector3`, `Vector4`, `Quaternion` and `Matrix` are
types of Jai's `Math`, so its operators and calls work with them. A row says `Jai` where they are enough.
`clamp` comes from `Basic`. Everything else has its name after `#import "mrknlib"`.

Angles are in radians. The [vector](../../../verification/scenarios/vectors.md) and [matrix](../../../verification/scenarios/matrices.md) checks use expected values from
independent calculations. They include zeros, almost parallel vectors and matrices without an inverse.

## Scalars

Wrapping 11 into [0, 10) gives 1. Interpolating a quarter of the way from 2 to 10 gives 4.

| raymath | mrknlib | State | Release | Note |
| --- | --- | --- | --- | --- |
| `Clamp` | `clamp(value, low, high)` | Jai | R3 | From `Basic`. |
| `Lerp` | `lerp(start, end, amount)` | Jai | R3 | |
| `Normalize` | `inverse_lerp(value, start, end)` | Both | R3 | An empty range gives 0. |
| `Remap` | `remap(value, input_start, input_end, output_start, output_end)` | Both | R3 | An empty input range gives `output_start`. |
| `Wrap` | `wrap(value, low, high)` | Both | R3 | Never returns `high`. An empty range gives `low`. |
| `FloatEquals` | `nearly_equal(a, b)` | Both | R3 | |

## Two dimensions

The length of (3, 4) is 5. From +X to +Y the signed vector angle is π/2. The line from the origin to (0, 1) has angle −π/2.

| raymath | mrknlib | State | Release | Note |
| --- | --- | --- | --- | --- |
| `Vector2Zero` | `Vector2.{}` | Jai | R3 | |
| `Vector2One` | `Vector2.{1, 1}` | Jai | R3 | |
| `Vector2Add` | `a + b` | Jai | R3 | |
| `Vector2AddValue` | `v + scalar` | Both | R3 | |
| `Vector2Subtract` | `a - b` | Jai | R3 | |
| `Vector2SubtractValue` | `v - scalar` | Both | R3 | |
| `Vector2Length` | `length(v)` | Jai | R3 | |
| `Vector2LengthSqr` | `length_squared(v)` | Jai | R3 | |
| `Vector2DotProduct` | `dot(a, b)` | Jai | R3 | |
| `Vector2CrossProduct` | `cross(a, b)` | Both | R3 | |
| `Vector2Distance` | `distance(a, b)` | Jai | R3 | |
| `Vector2DistanceSqr` | `distance_squared(a, b)` | Jai | R3 | |
| `Vector2Angle` | `signed_angle(from, to)` | Both | R3 | A zero vector gives 0. |
| `Vector2LineAngle` | `line_angle(start, end)` | Both | R3 | |
| `Vector2Scale` | `v * scalar` | Jai | R3 | |
| `Vector2Multiply` | `a * b` | Jai | R3 | |
| `Vector2Negate` | `-v` | Jai | R3 | |
| `Vector2Divide` | `a / b` | Jai | R3 | |
| `Vector2Normalize` | `normalize(v)` | Jai | R3 | Zero stays zero. |
| `Vector2Transform` | `vector2_transform(v, mat)` | Both | R3 | |
| `Vector2Lerp` | `lerp(start, end, amount)` | Jai | R3 | |
| `Vector2Reflect` | `reflect(v, normal)` | Both | R3 | |
| `Vector2Min` | `min_components(a, b)` | Both | R3 | |
| `Vector2Max` | `max_components(a, b)` | Both | R3 | |
| `Vector2Rotate` | `rotate(v, radians)` | Jai | R3 | |
| `Vector2MoveTowards` | `move_towards(v, target, max_distance)` | Both | R3 | |
| `Vector2Invert` | `1 / v` | Jai | R3 | |
| `Vector2Clamp` | `clamp_components(v, low, high)` | Both | R3 | |
| `Vector2ClampValue` | `clamp_length(v, low, high)` | Both | R3 | |
| `Vector2Equals` | `nearly_equal(a, b)` | Both | R3 | |
| `Vector2Refract` | `refract(v, normal, ratio)` | Both | R3 | |

## Three dimensions

The cross product of +X and +Y is +Z. Projecting (2, 3, 0) onto +X gives (2, 0, 0), with rejection (0, 3, 0).

| raymath | mrknlib | State | Release | Note |
| --- | --- | --- | --- | --- |
| `Vector3Zero` | `Vector3.{}` | Jai | R3 | |
| `Vector3One` | `Vector3.{1, 1, 1}` | Jai | R3 | |
| `Vector3Add` | `a + b` | Jai | R3 | |
| `Vector3AddValue` | `v + scalar` | Both | R3 | |
| `Vector3Subtract` | `a - b` | Jai | R3 | |
| `Vector3SubtractValue` | `v - scalar` | Both | R3 | |
| `Vector3Scale` | `v * scalar` | Jai | R3 | |
| `Vector3Multiply` | `a * b` | Jai | R3 | |
| `Vector3CrossProduct` | `cross(a, b)` | Jai | R3 | |
| `Vector3Perpendicular` | `perpendicular(v)` | Both | R3 | |
| `Vector3Length` | `length(v)` | Jai | R3 | |
| `Vector3LengthSqr` | `length_squared(v)` | Jai | R3 | |
| `Vector3DotProduct` | `dot(a, b)` | Jai | R3 | |
| `Vector3Distance` | `distance(a, b)` | Jai | R3 | |
| `Vector3DistanceSqr` | `distance_squared(a, b)` | Jai | R3 | |
| `Vector3Angle` | `angle_between(a, b)` | Both | R3 | A zero vector gives 0. |
| `Vector3Negate` | `-v` | Jai | R3 | |
| `Vector3Divide` | `a / b` | Jai | R3 | |
| `Vector3Normalize` | `normalize(v)` | Jai | R3 | Zero stays zero. |
| `Vector3Project` | `project_onto(v, axis)` | Both | R3 | A zero axis gives zero. |
| `Vector3Reject` | `reject_from(v, axis)` | Both | R3 | A zero axis gives `v`. |
| `Vector3OrthoNormalize` | `orthonormalize(primary, secondary)` | Both | R3 | Returns both vectors. |
| `Vector3Transform` | `vector3_transform(v, mat)` | Both | R3 | |
| `Vector3RotateByQuaternion` | `vector3_rotate_by_quaternion(v, q)` | Both | R3 | |
| `Vector3RotateByAxisAngle` | `vector3_rotate_by_axis_angle(v, axis, angle)` | Both | R3 | The axis can have any length. |
| `Vector3MoveTowards` | `move_towards(v, target, max_distance)` | Both | R3 | |
| `Vector3Lerp` | `lerp(start, end, amount)` | Jai | R3 | |
| `Vector3CubicHermite` | `cubic_hermite(start, start_tangent, end, end_tangent, amount)` | Both | R3 | |
| `Vector3Reflect` | `reflect(v, normal)` | Both | R3 | |
| `Vector3Min` | `min_components(a, b)` | Both | R3 | |
| `Vector3Max` | `max_components(a, b)` | Both | R3 | |
| `Vector3Barycenter` | `barycentric(point, a, b, c)` | Both | R3 | The second result is `false` for a triangle without area. |
| `Vector3Unproject` | `vector3_unproject(source, projection, view)` | Both | R3 | The second result is `false` if the matrices cannot be inverted. |
| `Vector3ToFloatV` | `(cast(*[3] float32) *v).*` | Jai | R3 | |
| `Vector3Invert` | `1 / v` | Jai | R3 | |
| `Vector3Clamp` | `clamp_components(v, low, high)` | Both | R3 | |
| `Vector3ClampValue` | `clamp_length(v, low, high)` | Both | R3 | |
| `Vector3Equals` | `nearly_equal(a, b)` | Both | R3 | |
| `Vector3Refract` | `refract(v, normal, ratio)` | Both | R3 | |

## Four dimensions

The squared length of (1, 2, 3, 4) is 30. Changing only the fourth coordinate from 4 to 1 gives a distance of 3.

| raymath | mrknlib | State | Release | Note |
| --- | --- | --- | --- | --- |
| `Vector4Zero` | `Vector4.{}` | Jai | R3 | |
| `Vector4One` | `Vector4.{1, 1, 1, 1}` | Jai | R3 | |
| `Vector4Add` | `a + b` | Jai | R3 | |
| `Vector4AddValue` | `v + scalar` | Both | R3 | |
| `Vector4Subtract` | `a - b` | Jai | R3 | |
| `Vector4SubtractValue` | `v - scalar` | Both | R3 | |
| `Vector4Length` | `length(v)` | Jai | R3 | |
| `Vector4LengthSqr` | `length_squared(v)` | Jai | R3 | |
| `Vector4DotProduct` | `dot(a, b)` | Jai | R3 | |
| `Vector4Distance` | `distance(a, b)` | Jai | R3 | |
| `Vector4DistanceSqr` | `distance_squared(a, b)` | Jai | R3 | |
| `Vector4Scale` | `v * scalar` | Jai | R3 | |
| `Vector4Multiply` | `a * b` | Jai | R3 | |
| `Vector4Negate` | `-v` | Jai | R3 | |
| `Vector4Divide` | `a / b` | Jai | R3 | |
| `Vector4Normalize` | `normalize(v)` | Jai | R3 | Zero stays zero. |
| `Vector4Min` | `min_components(a, b)` | Both | R3 | |
| `Vector4Max` | `max_components(a, b)` | Both | R3 | |
| `Vector4Lerp` | `lerp(start, end, amount)` | Jai | R3 | |
| `Vector4MoveTowards` | `move_towards(v, target, max_distance)` | Both | R3 | |
| `Vector4Invert` | `1 / v` | Jai | R3 | |
| `Vector4Equals` | `nearly_equal(a, b)` | Both | R3 | |

## Matrices

A scale of (2, 3, 4) has determinant 24. Translating after scaling must move the origin by the unscaled offset. Check the flat array order with 16 different values.

| raymath | mrknlib | State | Release | Note |
| --- | --- | --- | --- | --- |
| `MatrixDeterminant` | `matrix_determinant(mat)` | Both | R3 | |
| `MatrixTrace` | `matrix_trace(mat)` | Both | R3 | |
| `MatrixTranspose` | `transpose(matrix)` | Jai | R3 | |
| `MatrixInvert` | `matrix_invert(mat)` | Both | R3 | The second result is `false` if there is no inverse. |
| `MatrixIdentity` | `matrix_identity()` | Both | R3 | An empty `Matrix` is all zeros. |
| `MatrixAdd` | `a + b` | Jai | R3 | |
| `MatrixSubtract` | `a - b` | Jai | R3 | |
| `MatrixMultiply` | `matrix_multiply(left, right)` | Both | R3 | Applies `left` first, like `right * left`. |
| `MatrixMultiplyValue` | `matrix * scalar` | Jai | R3 | |
| `MatrixTranslate` | `matrix_translate(x, y, z)` | Both | R3 | |
| `MatrixRotate` | `matrix_rotate(axis, angle)` | Both | R3 | A zero axis gives the identity. |
| `MatrixRotateX` | `matrix_rotate_x(angle)` | Both | R3 | |
| `MatrixRotateY` | `matrix_rotate_y(angle)` | Both | R3 | |
| `MatrixRotateZ` | `matrix_rotate_z(angle)` | Both | R3 | |
| `MatrixRotateXYZ` | `matrix_rotate_xyz(angle)` | Both | R3 | Turns about Z first. |
| `MatrixRotateZYX` | `matrix_rotate_zyx(angle)` | Both | R3 | Turns about X first. |
| `MatrixScale` | `matrix_scale(x, y, z)` | Both | R3 | |
| `MatrixFrustum` | `matrix_frustum(left, right, bottom, top, near_plane, far_plane)` | Both | R3 | Empty bounds give the identity and `false`. |
| `MatrixPerspective` | `matrix_perspective(fov_y, aspect, near_plane, far_plane)` | Both | R3 | `fov_y` is in radians, the depth goes from -1 to 1. |
| `MatrixOrtho` | `matrix_ortho(left, right, bottom, top, near_plane, far_plane)` | Both | R3 | |
| `MatrixLookAt` | `matrix_look_at(eye, target, up)` | Both | R3 | A view without a direction gives the identity and `false`. |
| `MatrixToFloatV` | `transpose(matrix).floats` | Jai | R3 | The same order as in raymath. `floats` alone goes row by row. |

## Quaternions

A right-handed quarter turn around +Z takes +X to +Y. Verify endpoints and midpoint of a spherical interpolation. Compare the rotations produced by opposite quaternion signs.

| raymath | mrknlib | State | Release | Note |
| --- | --- | --- | --- | --- |
| `QuaternionAdd` | `a + b` | Jai | R3 | |
| `QuaternionAddValue` | `q + scalar` | Both | R3 | |
| `QuaternionSubtract` | `a - b` | Jai | R3 | |
| `QuaternionSubtractValue` | `q - scalar` | Both | R3 | |
| `QuaternionIdentity` | `Quaternion.{}` | Jai | R3 | |
| `QuaternionLength` | `length(q)` | Jai | R3 | |
| `QuaternionNormalize` | `quaternion_normalize(q)` | Both | R3 | Zero stays zero. |
| `QuaternionInvert` | `quaternion_invert(q)` | Both | R3 | Zero gives the identity and `false`. |
| `QuaternionMultiply` | `a * b` | Jai | R3 | |
| `QuaternionScale` | `q * scalar` | Jai | R3 | |
| `QuaternionDivide` | `a / b` | Both | R3 | |
| `QuaternionLerp` | `lerp(start, end, amount)` | Jai | R3 | |
| `QuaternionNlerp` | `quaternion_nlerp(q1, q2, amount)` | Both | R3 | |
| `QuaternionSlerp` | `quaternion_slerp(q1, q2, amount)` | Both | R3 | |
| `QuaternionCubicHermiteSpline` | `quaternion_cubic_hermite_spline(q1, out_tangent1, q2, in_tangent2, t)` | Both | R3 | |
| `QuaternionFromVector3ToVector3` | `quaternion_from_vector3_to_vector3(from, to)` | Both | R3 | Opposite directions give a half turn. |
| `QuaternionFromMatrix` | `quaternion_from_matrix(mat)` | Both | R3 | Scale does not disturb it. |
| `QuaternionToMatrix` | `quaternion_to_matrix(q)` | Both | R3 | |
| `QuaternionFromAxisAngle` | `quaternion_from_axis_angle(axis, angle)` | Both | R3 | The axis can have any length. |
| `QuaternionToAxisAngle` | `quaternion_to_axis_angle(q)` | Both | R3 | Returns the axis and the angle. The identity gives +X and 0. |
| `QuaternionFromEuler` | `quaternion_from_euler(pitch, yaw, roll)` | Both | R3 | |
| `QuaternionToEuler` | `quaternion_to_euler(q)` | Both | R3 | |
| `QuaternionTransform` | `quaternion_transform(q, mat)` | Both | R3 | |
| `QuaternionEquals` | `nearly_equal(a, b)` | Both | R3 | `q` and `-q` are equal. |

## Composition and decomposition

Rotate and translate a nonuniformly scaled model. The rebuilt matrix must send all three basis points and the origin to the same destinations. Check a reflected basis separately.

| raymath | mrknlib | State | Release | Note |
| --- | --- | --- | --- | --- |
| `MatrixCompose` | `matrix_compose(translation, rotation, scale)` | Both | R3 | |
| `MatrixDecompose` | `matrix_decompose(mat)` | Both | R3 | Returns translation, rotation, scale and `ok`. Shear is dropped. |
