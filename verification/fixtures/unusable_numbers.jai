UNUSABLE_NUMBERS :: float32.[FLOAT32_NAN, FLOAT32_INFINITY, -FLOAT32_INFINITY];

draw_with_unusable_numbers :: (color: Color) {
    for unusable: UNUSABLE_NUMBERS for place: 0..6 {
        n := float32.[20, 30, 40, 50, 5, 6, 45];
        n[place] = unusable;
        start, end := Vector2.{n[0], n[1]}, Vector2.{n[2], n[3]};
        rec := Rectangle.{n[0], n[1], n[2], n[3]};
        expect_nothing(#code draw_rectangle(rec, .{n[4], n[5]}, n[6], color));
        if place < 5 expect_nothing(#code draw_line(start, end, n[4], color));
        if place < 4 {
            expect_nothing(#code draw_rectangle(rec, color));
            expect_nothing(#code draw_rectangle(start, end, color));
            expect_nothing(#code draw_line(start, end, color));
            expect_nothing(#code draw_circle_lines(start, n[2], n[3], color));
        }
        if place < 3 {
            expect_nothing(#code draw_circle(start, n[2], color));
            expect_nothing(#code draw_circle_lines(start, n[2], color));
        }
        if place < 2 expect_nothing(#code draw_pixel(start, color));
    }
    for unusable: UNUSABLE_NUMBERS {
        place := 2;
        expect_nothing(#code draw_circle(20, 30, unusable, color));
        expect_nothing(#code draw_circle_lines(20, 30, unusable, color));
        expect_nothing(#code draw_line(.{20, 30}, .{unusable, 30}, color));
        expect_nothing(#code draw_line(.{20, 30}, .{20, unusable}, color));
        expect_nothing(#code draw_line(.{20, unusable}, .{20, 30}, color));
    }
}

#scope_file

expect_nothing :: (draw: Code, loc := #caller_location, caller := #scope_caller) #expand {
    ok, error := #insert draw;
    check(ok && !error, tprint("unusable_numbers.jai:%: % as number % gave the error '%'", loc.line_number,
        caller.unusable, caller.place, error));
}

#import "Basic";
#import "Math";
#import "mrknlib";
