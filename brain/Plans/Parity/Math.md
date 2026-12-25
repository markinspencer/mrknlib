# Math for vectors, matrices and rotations

[Parity tracker](../Parity.md) · [Jai reuse audit](Jai.md#math) · [raymath in raylib 6.2](https://github.com/raysan5/raylib/blob/02566453880e06bec97f5b8160fa6fe1e98397ca/src/raymath.h) · [Existing transform checks](../../../verification/scenarios/transforms.md)

The reference is the raymath header bundled with raylib 6.2. The public [transforms](../../../modules/mrknlib/transforms.jai) and [cameras](../../../modules/mrknlib/camera.jai) cover a subset. Private projection code and arithmetic written by the caller do not count as general math support. R3 can document an existing Jai operation if its inputs and results match.

Check [official Jai evidence](Jai-sources.md#math) before choosing types or writing new functions. The [guide examples](Jai-sources.md#vectors) suggest a small first comparison. All 146 rows remain behavior requirements regardless of the number of procedures used.

Use fixed inputs and independent expected values. State angle units, axis directions, matrix order and a tolerance before comparing. Include zeros, almost parallel vectors, nonuniform scale and singular transforms. Document behavior where the reference leaves an input undefined.

## Scalars

Wrapping 11 into [0, 10) gives 1. Interpolating a quarter of the way from 2 to 10 gives 4.

| raymath | Coverage | Target | Jai equivalent or remaining behavior |
| --- | --- | --- | --- |
| `Clamp` | Mapped | R3 | `clamp(value, low, high)` from `Basic` bounds a value to both endpoints. |
| `Lerp` | Mapped | R3 | `lerp(start, end, amount)` from `Math` interpolates and extrapolates. |
| `Normalize` | Mapped | R3 | `inverse_lerp(value, start, end)` gives the fraction. An empty interval gives 0. |
| `Remap` | Mapped | R3 | `remap(value, input_start, input_end, output_start, output_end)`. An empty input range gives `output_start`. |
| `Wrap` | Mapped | R3 | `wrap(value, low, high)` handles negative input and never returns `high`. An empty range gives `low`. |
| `FloatEquals` | Mapped | R3 | `nearly_equal(a, b)` scales its tolerance with magnitude. Equal infinities are equal. |

## Two dimensions

The length of (3, 4) is 5. From +X to +Y the signed vector angle is π/2. The line from the origin to (0, 1) has angle −π/2.

| raymath | Coverage | Target | Jai equivalent or remaining behavior |
| --- | --- | --- | --- |
| `Vector2Zero` | Mapped | R3 | `Vec2.{0, 0}` supplies the constant. |
| `Vector2One` | Mapped | R3 | `Vec2.{1, 1}` supplies the constant. |
| `Vector2Add` | Mapped | R3 | `a + b` adds matching components. |
| `Vector2AddValue` | Mapped | R3 | `v + scalar` adds to each component. |
| `Vector2Subtract` | Mapped | R3 | `a - b` subtracts matching components. |
| `Vector2SubtractValue` | Mapped | R3 | `v - scalar` subtracts from each component. |
| `Vector2Length` | Mapped | R3 | `length(v)`. Large and tiny components keep their length. |
| `Vector2LengthSqr` | Mapped | R3 | `length_squared(v)`. |
| `Vector2DotProduct` | Mapped | R3 | `dot(a, b)`. |
| `Vector2CrossProduct` | Mapped | R3 | `cross(a, b)` gives the signed area. |
| `Vector2Distance` | Mapped | R3 | `distance(a, b)`. |
| `Vector2DistanceSqr` | Mapped | R3 | `distance_squared(a, b)`. |
| `Vector2Angle` | Mapped | R3 | `signed_angle(from, to)` in radians. A zero vector gives 0. |
| `Vector2LineAngle` | Mapped | R3 | `line_angle(start, end)` keeps the reference sign. The origin to (0, 1) gives −π/2. |
| `Vector2Scale` | Mapped | R3 | `v * scalar` or `scalar * v`. |
| `Vector2Multiply` | Mapped | R3 | `a * b` multiplies matching components. |
| `Vector2Negate` | Mapped | R3 | `-v`. |
| `Vector2Divide` | Mapped | R3 | `a / b` divides matching components. |
| `Vector2Normalize` | Mapped | R3 | `normalize(v)` returns a unit direction. Zero stays zero. |
| `Vector2Transform` | Mapped | R3 | `apply(matrix, point)` takes a 4×4 `Matrix`, uses z = 0 and includes translation. |
| `Vector2Lerp` | Mapped | R3 | `lerp(start, end, amount)` interpolates and extrapolates. |
| `Vector2Reflect` | Mapped | R3 | `reflect(v, normal)` mirrors a direction about a unit normal. |
| `Vector2Min` | Mapped | R3 | `min_components(a, b)`. |
| `Vector2Max` | Mapped | R3 | `max_components(a, b)`. |
| `Vector2Rotate` | Mapped | R3 | `rotate(v, radians)` rotates about the origin. |
| `Vector2MoveTowards` | Mapped | R3 | `move_towards(v, target, max_distance)` stops on the target. A negative distance moves away. |
| `Vector2Invert` | Mapped | R3 | `1 / v` gives the reciprocal of each component. |
| `Vector2Clamp` | Mapped | R3 | `clamp_components(v, low, high)` bounds each component. |
| `Vector2ClampValue` | Mapped | R3 | `clamp_length(v, low, high)` keeps the direction. Zero stays zero. |
| `Vector2Equals` | Mapped | R3 | `nearly_equal(a, b)` compares each component with a relative tolerance. |
| `Vector2Refract` | Mapped | R3 | `refract(v, normal, ratio)` returns zero for total internal reflection. |

## Three dimensions

The cross product of +X and +Y is +Z. Projecting (2, 3, 0) onto +X gives (2, 0, 0), with rejection (0, 3, 0).

| raymath | Coverage | Target | Jai equivalent or remaining behavior |
| --- | --- | --- | --- |
| `Vector3Zero` | Mapped | R3 | `Vec3.{0, 0, 0}` supplies the constant. |
| `Vector3One` | Mapped | R3 | `Vec3.{1, 1, 1}` supplies the constant. |
| `Vector3Add` | Mapped | R3 | `a + b` adds matching components. |
| `Vector3AddValue` | Mapped | R3 | `v + scalar` adds to each component. |
| `Vector3Subtract` | Mapped | R3 | `a - b` subtracts matching components. |
| `Vector3SubtractValue` | Mapped | R3 | `v - scalar` subtracts from each component. |
| `Vector3Scale` | Mapped | R3 | `v * scalar` or `scalar * v`. |
| `Vector3Multiply` | Mapped | R3 | `a * b` multiplies matching components. |
| `Vector3CrossProduct` | Mapped | R3 | `cross(a, b)` is right-handed. |
| `Vector3Perpendicular` | Mapped | R3 | `perpendicular(v)` crosses with the axis of the smallest component. Ties choose x, then y. |
| `Vector3Length` | Mapped | R3 | `length(v)`. Large and tiny components keep their length. |
| `Vector3LengthSqr` | Mapped | R3 | `length_squared(v)`. |
| `Vector3DotProduct` | Mapped | R3 | `dot(a, b)`. |
| `Vector3Distance` | Mapped | R3 | `distance(a, b)`. |
| `Vector3DistanceSqr` | Mapped | R3 | `distance_squared(a, b)`. |
| `Vector3Angle` | Mapped | R3 | `angle_between(a, b)` in radians. A zero vector gives 0. |
| `Vector3Negate` | Mapped | R3 | `-v`. |
| `Vector3Divide` | Mapped | R3 | `a / b` divides matching components. |
| `Vector3Normalize` | Mapped | R3 | `normalize(v)` returns a unit direction. Zero stays zero. |
| `Vector3Project` | Mapped | R3 | `project_onto(v, axis)`. A zero axis gives zero. |
| `Vector3Reject` | Mapped | R3 | `reject_from(v, axis)`. A zero axis gives `v`. |
| `Vector3OrthoNormalize` | Mapped | R3 | `first, second := orthonormalize(a, b)`. Parallel inputs give a zero second vector. |
| `Vector3Transform` | Mapped | R3 | `apply(matrix, point)` includes translation and has no perspective divide. |
| `Vector3RotateByQuaternion` | Mapped | R3 | `rotate(v, rotation)` takes a `Quaternion`. |
| `Vector3RotateByAxisAngle` | Mapped | R3 | `rotate(v, axis, radians)` accepts an axis of any length. |
| `Vector3MoveTowards` | Mapped | R3 | `move_towards(v, target, max_distance)` stops on the target. A negative distance moves away. |
| `Vector3Lerp` | Mapped | R3 | `lerp(start, end, amount)` interpolates and extrapolates. |
| `Vector3CubicHermite` | Mapped | R3 | `cubic_hermite(start, start_tangent, end, end_tangent, amount)`. |
| `Vector3Reflect` | Mapped | R3 | `reflect(v, normal)` mirrors a direction about a unit normal. |
| `Vector3Min` | Mapped | R3 | `min_components(a, b)`. |
| `Vector3Max` | Mapped | R3 | `max_components(a, b)`. |
| `Vector3Barycenter` | Mapped | R3 | `weights, ok := barycentric(point, a, b, c)`. A degenerate triangle, a non-finite input or an overflow gives zero and `false`. |
| `Vector3Unproject` | Mapped | R3 | `world, ok := unproject(point, projection, view)`. A singular matrix or a point at infinity gives zero and `false`. |
| `Vector3ToFloatV` | Mapped | R3 | `(cast(*[3] float32) *v).*` copies x, y and z in order. |
| `Vector3Invert` | Mapped | R3 | `1 / v` gives the reciprocal of each component. |
| `Vector3Clamp` | Mapped | R3 | `clamp_components(v, low, high)` bounds each component. |
| `Vector3ClampValue` | Mapped | R3 | `clamp_length(v, low, high)` keeps the direction. Zero stays zero. |
| `Vector3Equals` | Mapped | R3 | `nearly_equal(a, b)` compares each component with a relative tolerance. |
| `Vector3Refract` | Mapped | R3 | `refract(v, normal, ratio)` returns zero for total internal reflection. |

## Four dimensions

The squared length of (1, 2, 3, 4) is 30. Changing only the fourth coordinate from 4 to 1 gives a distance of 3.

| raymath | Coverage | Target | Jai equivalent or remaining behavior |
| --- | --- | --- | --- |
| `Vector4Zero` | Mapped | R3 | `Vec4.{}` supplies the constant. |
| `Vector4One` | Mapped | R3 | `Vec4.{1, 1, 1, 1}` supplies the constant. |
| `Vector4Add` | Mapped | R3 | `a + b` adds matching components. |
| `Vector4AddValue` | Mapped | R3 | `v + scalar` adds to each component. |
| `Vector4Subtract` | Mapped | R3 | `a - b` subtracts matching components. |
| `Vector4SubtractValue` | Mapped | R3 | `v - scalar` subtracts from each component. |
| `Vector4Length` | Mapped | R3 | `length(v)`. Large and tiny components keep their length. |
| `Vector4LengthSqr` | Mapped | R3 | `length_squared(v)`. |
| `Vector4DotProduct` | Mapped | R3 | `dot(a, b)`. |
| `Vector4Distance` | Mapped | R3 | `distance(a, b)`. |
| `Vector4DistanceSqr` | Mapped | R3 | `distance_squared(a, b)`. |
| `Vector4Scale` | Mapped | R3 | `v * scalar` or `scalar * v`. |
| `Vector4Multiply` | Mapped | R3 | `a * b` multiplies matching components. |
| `Vector4Negate` | Mapped | R3 | `-v`. |
| `Vector4Divide` | Mapped | R3 | `a / b` divides matching components. |
| `Vector4Normalize` | Mapped | R3 | `normalize(v)` returns a unit direction. Zero stays zero. |
| `Vector4Min` | Mapped | R3 | `min_components(a, b)`. |
| `Vector4Max` | Mapped | R3 | `max_components(a, b)`. |
| `Vector4Lerp` | Mapped | R3 | `lerp(start, end, amount)` interpolates and extrapolates. |
| `Vector4MoveTowards` | Mapped | R3 | `move_towards(v, target, max_distance)` stops on the target. A negative distance moves away. |
| `Vector4Invert` | Mapped | R3 | `1 / v` gives the reciprocal of each component. |
| `Vector4Equals` | Mapped | R3 | `nearly_equal(a, b)` compares each component with a relative tolerance. |

## Matrices

A scale of (2, 3, 4) has determinant 24. Translating after scaling must move the origin by the unscaled offset. Check the flat array order with 16 different values.

| raymath | Coverage | Target | Jai equivalent or remaining behavior |
| --- | --- | --- | --- |
| `MatrixDeterminant` | Mapped | R3 | `determinant(matrix)` is signed and uses `float64` inside. |
| `MatrixTrace` | Mapped | R3 | `trace(matrix)` sums all four diagonal entries. |
| `MatrixTranspose` | Mapped | R3 | `transpose(matrix)` exchanges rows and columns. |
| `MatrixInvert` | Mapped | R3 | `result, ok := inverse_matrix(matrix)`. A singular or non-finite matrix gives the identity and `false`. |
| `MatrixIdentity` | Mapped | R3 | `Matrix.{}` is the identity. |
| `MatrixAdd` | Mapped | R3 | `a + b` adds matching entries. |
| `MatrixSubtract` | Mapped | R3 | `a - b` subtracts matching entries. |
| `MatrixMultiply` | Mapped | R3 | `b * a`. The Jai product applies its right operand first, so the operands swap. |
| `MatrixMultiplyValue` | Mapped | R3 | `matrix * scalar` scales all 16 entries. |
| `MatrixTranslate` | Mapped | R3 | `translation_matrix(offset)`. |
| `MatrixRotate` | Mapped | R3 | `rotation_matrix(axis, radians)` accepts an axis of any length. A zero axis gives the identity. |
| `MatrixRotateX` | Mapped | R3 | `rotation_matrix(.{1, 0, 0}, radians)`. |
| `MatrixRotateY` | Mapped | R3 | `rotation_matrix(.{0, 1, 0}, radians)`. |
| `MatrixRotateZ` | Mapped | R3 | `rotation_matrix(.{0, 0, 1}, radians)`. |
| `MatrixRotateXYZ` | Mapped | R3 | `rotation_matrix(x_axis, a.x) * rotation_matrix(y_axis, a.y) * rotation_matrix(z_axis, a.z)` turns about Z first. |
| `MatrixRotateZYX` | Mapped | R3 | `rotation_matrix(rotation_from_euler(angles))` turns about X first. |
| `MatrixScale` | Mapped | R3 | `scaling_matrix(factors)` scales each axis on its own. |
| `MatrixFrustum` | Mapped | R3 | `result, ok := frustum_matrix(left, right, bottom, top, near, far)`. Empty bounds give the identity and `false`. |
| `MatrixPerspective` | Mapped | R3 | `result, ok := perspective_matrix(fov_y, aspect, near, far)` with the field of view in radians and depth from -1 to 1. |
| `MatrixOrtho` | Mapped | R3 | `result, ok := orthographic_matrix(left, right, bottom, top, near, far)`. |
| `MatrixLookAt` | Mapped | R3 | `result, ok := look_at_matrix(eye, target, up)`. A view without a direction gives the identity and `false`. |
| `MatrixToFloatV` | Mapped | R3 | `(cast(*[16] float32) *matrix).*` copies the columns in the reference order. |

## Quaternions

A right-handed quarter turn around +Z takes +X to +Y. Verify endpoints and midpoint of a spherical interpolation. Compare the rotations produced by opposite quaternion signs.

| raymath | Coverage | Target | Jai equivalent or remaining behavior |
| --- | --- | --- | --- |
| `QuaternionAdd` | Mapped | R3 | `a + b` adds matching components. |
| `QuaternionAddValue` | Mapped | R3 | `q + scalar` adds to each component. |
| `QuaternionSubtract` | Mapped | R3 | `a - b` subtracts matching components. |
| `QuaternionSubtractValue` | Mapped | R3 | `q - scalar` subtracts from each component. |
| `QuaternionIdentity` | Mapped | R3 | `Quaternion.{}` is the identity. |
| `QuaternionLength` | Mapped | R3 | `length(q)`. |
| `QuaternionNormalize` | Mapped | R3 | `normalize(q)` returns a unit quaternion. Zero stays zero. |
| `QuaternionInvert` | Mapped | R3 | `result, ok := inverse_rotation(q)` handles any length. Zero gives the identity and `false`. |
| `QuaternionMultiply` | Mapped | R3 | `a * b` applies `b` first, in the same operand order as the reference. |
| `QuaternionScale` | Mapped | R3 | `q * scalar` or `scalar * q`. |
| `QuaternionDivide` | Mapped | R3 | `a / b` divides matching components. |
| `QuaternionLerp` | Mapped | R3 | `lerp(start, end, amount)` blends the four components. |
| `QuaternionNlerp` | Mapped | R3 | `normalize(lerp(start, end, amount))`. |
| `QuaternionSlerp` | Mapped | R3 | `slerp(start, end, amount)` takes the shorter path at a constant rate for nearby and opposite-signed inputs. |
| `QuaternionCubicHermiteSpline` | Mapped | R3 | `cubic_hermite(start, start_tangent, end, end_tangent, amount)` returns a unit quaternion. |
| `QuaternionFromVector3ToVector3` | Mapped | R3 | `rotation_between(from, to)`. Opposite directions give a half turn and a zero vector gives the identity. |
| `QuaternionFromMatrix` | Mapped | R3 | `_, rotation := decompose_matrix(matrix)` also ignores scale. |
| `QuaternionToMatrix` | Mapped | R3 | `rotation_matrix(q)`. |
| `QuaternionFromAxisAngle` | Mapped | R3 | `rotation_about(axis, radians)` accepts an axis of any length. |
| `QuaternionToAxisAngle` | Mapped | R3 | `axis, radians := axis_angle(q)`. The identity gives +X and 0. |
| `QuaternionFromEuler` | Mapped | R3 | `rotation_from_euler(.{pitch, yaw, roll})` turns about X, then Y, then Z. |
| `QuaternionToEuler` | Mapped | R3 | `euler_angles(q)` returns X, Y and Z. At a pole X is 0 and Z holds the rest. |
| `QuaternionTransform` | Mapped | R3 | `apply(matrix, v)` maps the four components of a `Vec4`. |
| `QuaternionEquals` | Mapped | R3 | `nearly_equal(a, b)` treats `q` and `-q` as equal. |

## Composition and decomposition

Rotate and translate a nonuniformly scaled model. The rebuilt matrix must send all three basis points and the origin to the same destinations. Check a reflected basis separately.

| raymath | Coverage | Target | Jai equivalent or remaining behavior |
| --- | --- | --- | --- |
| `MatrixCompose` | Mapped | R3 | `compose_matrix(translation, rotation, scale)`. |
| `MatrixDecompose` | Mapped | R3 | `translation, rotation, scale, ok := decompose_matrix(matrix)` rebuilds reflections and zero scales. Shear is dropped. |
