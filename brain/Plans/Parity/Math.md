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
| `Vector3Unproject` | Missing | R3 | Recover world position from normalized coordinates, view and projection. |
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
| `MatrixDeterminant` | Missing | R3 | Signed determinant of a 4×4 matrix. |
| `MatrixTrace` | Missing | R3 | Sum all four diagonal elements. |
| `MatrixTranspose` | Missing | R3 | Exchange rows and columns. |
| `MatrixInvert` | Partial | R3 | `inverse` handles invertible `Transform2` values only. |
| `MatrixIdentity` | Partial | R3 | `Transform3.{}` is an identity basis with zero translation. General 4×4 support remains. |
| `MatrixAdd` | Missing | R3 | Add matching entries. |
| `MatrixSubtract` | Missing | R3 | Subtract matching entries. |
| `MatrixMultiply` | Partial | R3 | `compose` covers 2D affine transforms only. Verify order on a 4×4 product. |
| `MatrixMultiplyValue` | Missing | R3 | Scale all 16 entries by one scalar. |
| `MatrixTranslate` | Partial | R3 | `Transform3.offset` carries a translation. Expose a matrix form. |
| `MatrixRotate` | Missing | R3 | Build an arbitrary-axis rotation. |
| `MatrixRotateX` | Missing | R3 | Build a turn around X. |
| `MatrixRotateY` | Missing | R3 | Build a turn around Y. |
| `MatrixRotateZ` | Partial | R3 | `rotation` turns in the XY plane. Add the 4×4 equivalent. |
| `MatrixRotateXYZ` | Missing | R3 | Combine Euler angles in XYZ order. |
| `MatrixRotateZYX` | Missing | R3 | Combine Euler angles in ZYX order. |
| `MatrixScale` | Partial | R3 | `scaling` covers XY only. Preserve independent Z scale. |
| `MatrixFrustum` | Missing | R3 | Off-center perspective projection from six bounds. |
| `MatrixPerspective` | Missing | R3 | Construct a public perspective matrix for field of view, aspect and clip planes. |
| `MatrixOrtho` | Missing | R3 | Orthographic projection from six bounds. |
| `MatrixLookAt` | Missing | R3 | Return the view matrix for an eye, target and up direction. |
| `MatrixToFloatV` | Mapped | R3 | `(cast(*[16] float32) *matrix).*` copies the columns in the reference order. |

## Quaternions

A right-handed quarter turn around +Z takes +X to +Y. Verify endpoints and midpoint of a spherical interpolation. Compare the rotations produced by opposite quaternion signs.

| raymath | Coverage | Target | Jai equivalent or remaining behavior |
| --- | --- | --- | --- |
| `QuaternionAdd` | Missing | R3 | Add matching components. |
| `QuaternionAddValue` | Missing | R3 | Add the same scalar to each component. |
| `QuaternionSubtract` | Missing | R3 | Subtract matching components. |
| `QuaternionSubtractValue` | Missing | R3 | Subtract one scalar from each component. |
| `QuaternionIdentity` | Missing | R3 | Unit rotation with scalar component 1. |
| `QuaternionLength` | Missing | R3 | Magnitude of all four components. |
| `QuaternionNormalize` | Missing | R3 | Return a unit quaternion. |
| `QuaternionInvert` | Missing | R3 | Return the multiplicative inverse, including nonunit inputs. |
| `QuaternionMultiply` | Missing | R3 | Compose rotations in the stated product order. |
| `QuaternionScale` | Missing | R3 | Scale all four components by a scalar. |
| `QuaternionDivide` | Missing | R3 | Divide matching components independently. |
| `QuaternionLerp` | Missing | R3 | Linear blend of four components. |
| `QuaternionNlerp` | Missing | R3 | Normalized linear blend. |
| `QuaternionSlerp` | Missing | R3 | Spherical blend including nearby and opposite signs. |
| `QuaternionCubicHermiteSpline` | Missing | R3 | Interpolate with incoming and outgoing tangents and normalize the result. |
| `QuaternionFromVector3ToVector3` | Missing | R3 | Rotation taking one direction to another. |
| `QuaternionFromMatrix` | Missing | R3 | Recover rotation from a matrix. |
| `QuaternionToMatrix` | Missing | R3 | Convert a rotation to a 4×4 matrix. |
| `QuaternionFromAxisAngle` | Missing | R3 | Build a rotation from a unit axis and angle. |
| `QuaternionToAxisAngle` | Missing | R3 | Extract an axis and angle, including the identity case. |
| `QuaternionFromEuler` | Missing | R3 | Convert pitch, yaw and roll to a rotation. |
| `QuaternionToEuler` | Missing | R3 | Extract angles in the documented convention. |
| `QuaternionTransform` | Missing | R3 | Apply a 4×4 matrix to the four components. |
| `QuaternionEquals` | Missing | R3 | Compare within tolerance, treating a quaternion and its negation as equivalent. |

## Composition and decomposition

Rotate and translate a nonuniformly scaled model. The rebuilt matrix must send all three basis points and the origin to the same destinations. Check a reflected basis separately.

| raymath | Coverage | Target | Jai equivalent or remaining behavior |
| --- | --- | --- | --- |
| `MatrixCompose` | Missing | R3 | Construct a matrix from translation, quaternion and scale. |
| `MatrixDecompose` | Missing | R3 | Recover translation, orientation and signed scale from a matrix. |
