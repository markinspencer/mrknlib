# Points on spline curves

These calls return a `Vec2` on a curve. They allocate nothing and work without
a window. `amount` runs from 0 at the start of the curve to 1 at its end.
Values outside that range continue the same curve, as in raylib. They are not
clamped.

```jai
#import "Basic";
#import "mrknlib";

main :: () {
    for 0..4 print("%\n", quadratic_bezier_point(.{0, 0}, .{2, 4}, .{4, 0}, it / 4.0));
}
```

This prints `{0, 0}`, `{1, 1.5}`, `{2, 2}`, `{3, 1.5}` and `{4, 0}`.

## Curves

| Call | Control points in order |
| --- | --- |
| `lerp(start, end, amount)` | The two ends of a straight line. It is part of the [vector math](vectors.md). |
| `quadratic_bezier_point(start, control, end, amount)` | The curve starts and ends on `start` and `end`. It bends towards `control` without reaching it. |
| `cubic_bezier_point(start, start_control, end_control, end, amount)` | The curve leaves `start` towards `start_control` and arrives at `end` from `end_control`. |
| `catmull_rom_point(before, start, end, after, amount)` | The curve runs from `start` to `end`. The points on either side set its direction. |
| `b_spline_point(first, second, third, fourth, amount)` | The curve runs near `second` and `third` and usually touches none of the points. |

For a longer Catmull-Rom or B-spline path, move along the list one point at a
time. Points 0 to 3 give the first span and points 1 to 4 the next. The spans
join without a corner.

Equal steps of `amount` do not give equal distances along a curve.

A NaN or infinite input carries through to the result. `lerp` can miss
`end` by a rounding error at 1. Set the last point yourself if it must match.
`lerp` also overflows when the distance between its ends is past the `float32`
limit. raylib does not.

## raylib to Jai

| raylib | Jai |
| --- | --- |
| `GetSplinePointLinear` | `lerp(start, end, amount)` |
| `GetSplinePointBasis` | `b_spline_point(first, second, third, fourth, amount)` |
| `GetSplinePointCatmullRom` | `catmull_rom_point(before, start, end, after, amount)` |
| `GetSplinePointBezierQuadratic` | `quadratic_bezier_point(start, control, end, amount)` |
| `GetSplinePointBezierCubic` | `cubic_bezier_point(start, start_control, end_control, end, amount)` |

Results can differ from raylib in the last digits. Catmull-Rom points near the
`float32` limit stay finite here and overflow in raylib.

See the [spline scenario](../../verification/scenarios/splines.md) for the checks.
