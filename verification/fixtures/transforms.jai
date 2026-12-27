#import "Basic";
math :: #import "Math";
mrknlib :: #import "mrknlib";

check_point :: (name: string, actual: mrknlib.Vector2, expected: mrknlib.Vector2, tolerance: float32 = 0.0001) {
    if math.abs(actual.x - expected.x) <= tolerance && math.abs(actual.y - expected.y) <= tolerance return;
    print("FAIL % expected (%, %), got (%, %)\n", name, expected.x, expected.y,
        formatFloat(actual.x, mode = .SHORTEST), formatFloat(actual.y, mode = .SHORTEST));
    exit(1);
}

check_round_trip :: (transform: mrknlib.Transform2, undo: mrknlib.Transform2,
                     point: mrknlib.Vector2, expected: mrknlib.Vector2) {
    mapped := mrknlib.transform_point(transform, point);
    check_point("composed axes", mapped, expected);
    restored := mrknlib.transform_point(undo, mapped);
    check_point("inverse", restored, point);
    print("(%, %) to (%, %) and back to (%, %)\n", point.x, point.y, mapped.x, mapped.y, restored.x, restored.y);
}

check_rejected :: (name: string, transform: mrknlib.Transform2) {
    fallback, ok := mrknlib.inverse(transform);
    if ok {
        print("FAIL inverse accepted %\n", name);
        exit(1);
    }
    for point: mrknlib.Vector2.[.{0, 0}, .{1, 0}, .{0, 1}] {
        check_point(name, mrknlib.transform_point(fallback, point), point, 0);
    }
    print("Rejected % with identity fallback\n", name);
}

main :: () {
    point := mrknlib.Vector2.{2, -3};
    shift := mrknlib.translation(.{7, 5});
    turn := mrknlib.rotation(math.PI / 2);
    scale := mrknlib.scaling(.{-2, 3});
    check_point("identity", mrknlib.transform_point(.{}, point), .{2, -3});
    check_point("translation", mrknlib.transform_point(shift, point), .{9, 2});
    check_point("clockwise quarter turn", mrknlib.transform_point(turn, point), .{3, 2});
    check_point("scaling", mrknlib.transform_point(scale, point), .{-4, -9});
    check_point("turn then shift", mrknlib.transform_point(mrknlib.compose(shift, turn), point), .{10, 7});
    check_point("shift then turn", mrknlib.transform_point(mrknlib.compose(turn, shift), point), .{-2, 9});

    axes := mrknlib.Transform2.{.{2, 1}, .{-3, 4}, .{7, 5}};
    transform := mrknlib.compose(axes, mrknlib.compose(shift, scale));
    undo, ok := mrknlib.inverse(transform);
    if !ok {
        print("FAIL inverse rejected an invertible transform\n");
        exit(1);
    }
    check_round_trip(transform, undo, .{0, 0}, .{6, 32});
    check_round_trip(transform, undo, point, .{25, -8});
    check_round_trip(transform, undo, .{-1, 4}, .{-26, 82});

    for factor: float32.[1.0e-24, 1.0e24] {
        unscale, valid := mrknlib.inverse(mrknlib.scaling(.{factor, factor}));
        if !valid {
            print("FAIL inverse rejected uniform scale %\n", formatFloat(factor, mode = .SHORTEST));
            exit(1);
        }
        check_point("uniform scale inverse", mrknlib.transform_point(unscale, .{factor, -factor}), .{1, -1});
    }

    check_rejected("zero scale", mrknlib.scaling(.{1, 0}));
    check_rejected("parallel axes", .{.{2, 1}, .{4, 2}, .{7, 5}});
    check_rejected("NaN axis", .{x_axis = .{math.FLOAT32_NAN, 0}});
    check_rejected("infinite offset", .{offset = .{math.FLOAT32_INFINITY, 0}});
    check_rejected("inverse overflow", .{x_axis = .{0.5, 0}, offset = .{math.FLOAT32_MAX, 0}});
    print("PASS 2D transforms\n");
}
