#scope_module

Floor :: struct {
    Kind :: enum {
        LSP :: 0;
        LINES :: 1;
    }
    kind: Kind;
    lsp: Lsp_Floor;
    lines: Line_Floor;
}

read_floor :: (floor: *Floor, bits: *Bits, setup: *Setup, memory: *Memory) -> bool {
    kind := take(bits, 16);
    if kind == {
        case xx Floor.Kind.LSP;
            floor.kind = .LSP;
            return read_lsp_floor(*floor.lsp, bits, setup, memory);
        case xx Floor.Kind.LINES;
            floor.kind = .LINES;
            return read_line_floor(*floor.lines, bits, setup, memory);
    }
    return false;
}

read_shape :: (floor: *Floor, bits: *Bits, shape: *Shape) -> is_heard: bool {
    if floor.kind == .LSP return read_curve(*floor.lsp, bits, *shape.curve);
    return read_heights(*floor.lines, bits, shape.heights.data);
}

apply_shape :: (floor: *Floor, transform_index: s64, shape: *Shape, spectrum: [] float32) {
    if floor.kind == .LSP multiply_curve(*floor.lsp, transform_index, *shape.curve, spectrum);
    else multiply_lines(*floor.lines, shape.heights.data, spectrum);
}

Shape :: struct {
    curve: Curve;
    heights: [MOST_POSTS] s32;
}
