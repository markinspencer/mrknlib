quadratic_bezier_point :: (start: Vec2, control: Vec2, end: Vec2, amount: float32) -> Vec2 {
    remaining := 1 - amount;
    return start * (remaining * remaining) + control * (2 * remaining * amount) + end * (amount * amount);
}

cubic_bezier_point :: (start: Vec2, start_control: Vec2, end_control: Vec2, end: Vec2, amount: float32) -> Vec2 {
    remaining := 1 - amount;
    return start * (remaining * remaining * remaining) +
        start_control * (3 * remaining * remaining * amount) +
        end_control * (3 * remaining * amount * amount) +
        end * (amount * amount * amount);
}

catmull_rom_point :: (before: Vec2, start: Vec2, end: Vec2, after: Vec2, amount: float32) -> Vec2 {
    squared := amount * amount;
    cubed := squared * amount;
    return before * ((2 * squared - cubed - amount) / 2) +
        start * ((3 * cubed - 5 * squared + 2) / 2) +
        end * ((4 * squared - 3 * cubed + amount) / 2) +
        after * ((cubed - squared) / 2);
}

b_spline_point :: (first: Vec2, second: Vec2, third: Vec2, fourth: Vec2, amount: float32) -> Vec2 {
    remaining := 1 - amount;
    squared := amount * amount;
    cubed := squared * amount;
    return first * (remaining * remaining * remaining / 6) +
        second * ((3 * cubed - 6 * squared + 4) / 6) +
        third * ((3 * squared - 3 * cubed + 3 * amount + 1) / 6) +
        fourth * (cubed / 6);
}
