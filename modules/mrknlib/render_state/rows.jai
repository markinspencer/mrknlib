Row :: [4] float64;
Rows :: [4] Row;
IDENTITY :: Row.[.[1, 0, 0, 0], .[0, 1, 0, 0], .[0, 0, 1, 0], .[0, 0, 0, 1]];

rows_of :: (matrix: Matrix4) -> Rows {
    rows: Rows;
    for * row, y: rows for * row.* it.* = matrix.coef[y][it_index];
    return rows;
}

product :: (a: Rows, b: Rows) -> Rows {
    result: Rows;
    for y: 0..3 for part: 0..3 for x: 0..3 result[y][x] += a[y][part] * b[part][x];
    return result;
}

#scope_file

Math :: #import "Math";
Matrix4 :: Math.Matrix4;
