# Math for vectors, matrices and rotations

[Parity tracker](../Parity.md) · [Jai reuse audit](Jai.md#math) · [raymath in raylib 6.2](https://github.com/raysan5/raylib/blob/02566453880e06bec97f5b8160fa6fe1e98397ca/src/raymath.h) · [Existing transform checks](../../../verification/scenarios/transforms.md)

The reference is the raymath header bundled with raylib 6.2. The public [transforms](../../../modules/mrknlib/transforms.jai) and [cameras](../../../modules/mrknlib/camera.jai) cover a subset. Private projection code and arithmetic written by the caller do not count as general math support. R3 can document an existing Jai operation if its inputs and results match.

Check [official Jai evidence](Jai-sources.md#math) before choosing types or writing new functions. The [guide examples](Jai-sources.md#vectors) suggest a small first comparison. All 146 rows remain behavior requirements regardless of the number of procedures used.

Use fixed inputs and independent expected values. State angle units, axis directions, matrix order and a tolerance before comparing. Include zeros, almost parallel vectors, nonuniform scale and singular transforms. Document behavior where the reference leaves an input undefined.

## Scalars

Wrapping 11 into [0, 10) gives 1. Interpolating a quarter of the way from 2 to 10 gives 4.

| raymath | Coverage | Target | Jai equivalent or remaining behavior |
| --- | --- | --- | --- |
| `Clamp` | Missing | R3 | Bound a value to both endpoints. |
| `Lerp` | Missing | R3 | Interpolate between scalars, including extrapolation. |
| `Normalize` | Missing | R3 | Convert an interval position to a fraction. |
| `Remap` | Missing | R3 | Convert a value between two ranges. |
| `Wrap` | Missing | R3 | Wrap into a half-open range, including negative input. |
| `FloatEquals` | Missing | R3 | Compare with a magnitude-dependent tolerance. |

## Two dimensions

The length of (3, 4) is 5. From +X to +Y the signed vector angle is π/2. The line from the origin to (0, 1) has angle −π/2.

| raymath | Coverage | Target | Jai equivalent or remaining behavior |
| --- | --- | --- | --- |
| `Vector2Zero` | Mapped | R3 | `Vec2.{0, 0}` supplies the constant. |
| `Vector2One` | Mapped | R3 | `Vec2.{1, 1}` supplies the constant. |
| `Vector2Add` | Missing | R3 | Add matching components. |
| `Vector2AddValue` | Missing | R3 | Add the same scalar to each component. |
| `Vector2Subtract` | Missing | R3 | Subtract matching components. |
| `Vector2SubtractValue` | Missing | R3 | Subtract one scalar from each component. |
| `Vector2Length` | Missing | R3 | Euclidean length. |
| `Vector2LengthSqr` | Missing | R3 | Squared length without taking a root. |
| `Vector2DotProduct` | Missing | R3 | Scalar dot product. |
| `Vector2CrossProduct` | Missing | R3 | Signed area of the parallelogram. |
| `Vector2Distance` | Missing | R3 | Euclidean separation between two points. |
| `Vector2DistanceSqr` | Missing | R3 | Squared separation between two points. |
| `Vector2Angle` | Missing | R3 | Signed angle between two directions in radians. |
| `Vector2LineAngle` | Missing | R3 | Heading from start to end with the reference Y convention. |
| `Vector2Scale` | Missing | R3 | Scale by one scalar. |
| `Vector2Multiply` | Missing | R3 | Multiply matching components. |
| `Vector2Negate` | Missing | R3 | Reverse the sign of every component. |
| `Vector2Divide` | Missing | R3 | Divide matching components. |
| `Vector2Normalize` | Missing | R3 | Return a unit direction and handle the zero vector. |
| `Vector2Transform` | Partial | R3 | `transform_point` takes a 2D affine transform. Verify the equivalent 4×4 matrix input. |
| `Vector2Lerp` | Missing | R3 | Interpolate each coordinate between endpoints. |
| `Vector2Reflect` | Missing | R3 | Reflect a direction about a unit normal. |
| `Vector2Min` | Missing | R3 | Select the lesser value per coordinate. |
| `Vector2Max` | Missing | R3 | Select the greater value per coordinate. |
| `Vector2Rotate` | Mapped | R3 | `transform_point(rotation(angle), point)` rotates about the origin. |
| `Vector2MoveTowards` | Missing | R3 | Advance by a bounded distance without passing the target. |
| `Vector2Invert` | Missing | R3 | Reciprocal per component. |
| `Vector2Clamp` | Missing | R3 | Bound each component independently. |
| `Vector2ClampValue` | Missing | R3 | Limit the length while keeping the direction. |
| `Vector2Equals` | Missing | R3 | Compare each component with a relative tolerance. |
| `Vector2Refract` | Missing | R3 | Return the refracted direction or zero for total internal reflection. |

## Three dimensions

The cross product of +X and +Y is +Z. Projecting (2, 3, 0) onto +X gives (2, 0, 0), with rejection (0, 3, 0).

| raymath | Coverage | Target | Jai equivalent or remaining behavior |
| --- | --- | --- | --- |
| `Vector3Zero` | Mapped | R3 | `Vec3.{0, 0, 0}` supplies the constant. |
| `Vector3One` | Mapped | R3 | `Vec3.{1, 1, 1}` supplies the constant. |
| `Vector3Add` | Missing | R3 | Add matching components. |
| `Vector3AddValue` | Missing | R3 | Add the same scalar to each component. |
| `Vector3Subtract` | Missing | R3 | Subtract matching components. |
| `Vector3SubtractValue` | Missing | R3 | Subtract one scalar from each component. |
| `Vector3Scale` | Missing | R3 | Scale by one scalar. |
| `Vector3Multiply` | Missing | R3 | Multiply matching components. |
| `Vector3CrossProduct` | Missing | R3 | Right-handed perpendicular scaled by area. |
| `Vector3Perpendicular` | Missing | R3 | Find a perpendicular for any nonzero axis. |
| `Vector3Length` | Missing | R3 | Euclidean length. |
| `Vector3LengthSqr` | Missing | R3 | Squared length without taking a root. |
| `Vector3DotProduct` | Missing | R3 | Scalar dot product. |
| `Vector3Distance` | Missing | R3 | Euclidean separation between two points. |
| `Vector3DistanceSqr` | Missing | R3 | Squared separation between two points. |
| `Vector3Angle` | Missing | R3 | Unsigned angle between directions in radians. |
| `Vector3Negate` | Missing | R3 | Reverse the sign of every component. |
| `Vector3Divide` | Missing | R3 | Divide matching components. |
| `Vector3Normalize` | Missing | R3 | Return a unit direction and handle the zero vector. |
| `Vector3Project` | Missing | R3 | Component parallel to a supplied axis. |
| `Vector3Reject` | Missing | R3 | Component orthogonal to a supplied axis. |
| `Vector3OrthoNormalize` | Missing | R3 | Produce two orthogonal unit directions. |
| `Vector3Transform` | Missing | R3 | Apply a homogeneous matrix to a point including translation. |
| `Vector3RotateByQuaternion` | Missing | R3 | Rotate a point using a quaternion. |
| `Vector3RotateByAxisAngle` | Missing | R3 | Rotate about a supplied axis by radians. |
| `Vector3MoveTowards` | Missing | R3 | Advance by a bounded distance without passing the target. |
| `Vector3Lerp` | Missing | R3 | Interpolate each coordinate between endpoints. |
| `Vector3CubicHermite` | Missing | R3 | Interpolate points with both endpoint tangents. |
| `Vector3Reflect` | Missing | R3 | Reflect a direction about a unit normal. |
| `Vector3Min` | Missing | R3 | Select the lesser value per coordinate. |
| `Vector3Max` | Missing | R3 | Select the greater value per coordinate. |
| `Vector3Barycenter` | Missing | R3 | Find the three triangle weights of a point. |
| `Vector3Unproject` | Missing | R3 | Recover world position from normalized coordinates, view and projection. |
| `Vector3ToFloatV` | Missing | R3 | Expose three floats in XYZ order. |
| `Vector3Invert` | Missing | R3 | Reciprocal per component. |
| `Vector3Clamp` | Missing | R3 | Bound each component independently. |
| `Vector3ClampValue` | Missing | R3 | Limit the length while keeping the direction. |
| `Vector3Equals` | Missing | R3 | Compare each component with a relative tolerance. |
| `Vector3Refract` | Missing | R3 | Return the refracted direction or zero for total internal reflection. |

## Four dimensions

The squared length of (1, 2, 3, 4) is 30. Changing only the fourth coordinate from 4 to 1 gives a distance of 3.

| raymath | Coverage | Target | Jai equivalent or remaining behavior |
| --- | --- | --- | --- |
| `Vector4Zero` | Missing | R3 | All four components equal 0. |
| `Vector4One` | Missing | R3 | All four components equal 1. |
| `Vector4Add` | Missing | R3 | Add matching components. |
| `Vector4AddValue` | Missing | R3 | Add the same scalar to each component. |
| `Vector4Subtract` | Missing | R3 | Subtract matching components. |
| `Vector4SubtractValue` | Missing | R3 | Subtract one scalar from each component. |
| `Vector4Length` | Missing | R3 | Euclidean length. |
| `Vector4LengthSqr` | Missing | R3 | Squared length without taking a root. |
| `Vector4DotProduct` | Missing | R3 | Scalar dot product. |
| `Vector4Distance` | Missing | R3 | Euclidean separation between two points. |
| `Vector4DistanceSqr` | Missing | R3 | Squared separation between two points. |
| `Vector4Scale` | Missing | R3 | Scale by one scalar. |
| `Vector4Multiply` | Missing | R3 | Multiply matching components. |
| `Vector4Negate` | Missing | R3 | Reverse the sign of every component. |
| `Vector4Divide` | Missing | R3 | Divide matching components. |
| `Vector4Normalize` | Missing | R3 | Return a unit direction and handle the zero vector. |
| `Vector4Min` | Missing | R3 | Select the lesser value per coordinate. |
| `Vector4Max` | Missing | R3 | Select the greater value per coordinate. |
| `Vector4Lerp` | Missing | R3 | Interpolate each coordinate between endpoints. |
| `Vector4MoveTowards` | Missing | R3 | Advance by a bounded distance without passing the target. |
| `Vector4Invert` | Missing | R3 | Reciprocal per component. |
| `Vector4Equals` | Missing | R3 | Compare each component with a relative tolerance. |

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
| `MatrixToFloatV` | Missing | R3 | Expose all 16 elements in the reference order. |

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
