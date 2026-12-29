Path :: struct {
    rows: [] Row;
    rows_per_order: s64;

    frame: s64;
    row: s64;
    pass: s64 = 1;
    last_repeated: s64 = NONE;
}

Row :: struct {
    first_frame: s64 = NONE;
    pass: s64;
}

allocate :: (path: *Path, orders: s64, rows_per_order: s64) {
    path.rows = NewArray(orders * rows_per_order, Row);
    path.rows_per_order = rows_per_order;
}

release :: (path: *Path) {
    array_free(path.rows);
    path.* = .{};
}

restart :: (path: *Path) {
    for * path.rows it.pass = 0;
    path.* = .{rows = path.rows, rows_per_order = path.rows_per_order};
}

enter_row :: (path: *Path, order: s64, row_in_order: s64) -> has_returned: bool {
    path.row = order * path.rows_per_order + row_in_order;
    row := *path.rows[path.row];
    is_repeated := path.row <= path.last_repeated && path.last_repeated / path.rows_per_order == order;
    if !is_repeated path.last_repeated = NONE;
    has_returned := !is_repeated && row.pass == path.pass;
    if has_returned {
        path.pass += 1;
        path.frame = row.first_frame;
    }
    if row.first_frame == NONE row.first_frame = path.frame;
    row.pass = path.pass;
    return has_returned;
}

leave_row :: (path: *Path, repeats: bool) {
    if repeats path.last_repeated = max(path.last_repeated, path.row);
    else if path.row == path.last_repeated path.last_repeated = NONE;
}

start_of_row :: (path: *Path) -> frame: s64 {
    return path.rows[path.row].first_frame;
}

#scope_file

#import "Basic";

NONE :: -1;
