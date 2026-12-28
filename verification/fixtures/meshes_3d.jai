#import "Basic"()(MEMORY_DEBUGGER = true);
#import "Math";
#import "mrknlib";
Win :: #import "Windows";
ownership :: #import "mrknlib/ownership";
renderer_types :: #import "mrknlib/renderer_types";
#load "renderer_check.jai";
#load "pictures_3d.jai";
#load "mesh_shared.jai";

TITLE :: "mrknlib meshes";
WIDTH :: 400;
HEIGHT :: 200;
VULKAN :: #run DRAWING_RENDERER != .D3D12;
SHEER :: Color.{255, 255, 255, 128};
PANEL :: Color.[RED, GREEN, BLUE, GOLD];

quad: Mesh;
panel: Texture2D;

place :: (x: float32, y: float32, width: float32, height: float32, distance: float32 = 100) -> Matrix {
    return matrix_of(box(x, y, width, height, distance));
}

upload :: (mesh: Mesh) -> Mesh {
    result := mesh;
    accept(#code upload_mesh(*result, false));
    return result;
}

new_texture :: (width: int, height: int, colors: [] Color) -> Texture2D {
    texture, error := load_texture_from_image(.{data = .{colors.count * size_of(Color), xx colors.data}, width = xx width, height = xx height});
    check(!error, error);
    return texture;
}

change :: (mesh: Mesh, buffer: MeshBuffer, values: [] $T, offset := 0) {
    accept(#code update_mesh_buffer(mesh, buffer, values, offset));
}

mix :: (over: Color, under: Color, alpha: int) -> Color {
    blend :: (a: u8, b: u8) -> u8 #expand {
        return cast(u8) ((a * alpha + b * (255 - alpha) + 127) / 255);
    }
    return .{blend(over.r, under.r), blend(over.g, under.g), blend(over.b, under.b), 255};
}

paint_panel :: (x: int, y: int, cell: int, colors: [4] Color) {
    for colors paint(*expected, x + (it_index % 2) * cell, y + (it_index / 2) * cell, cell, cell, it);
}

check_hand_made_mesh :: () {
    vertices := float32.[0, 0, 0, 1, 0, 0, 0, 1, 0];
    texcoords := float32.[0, 1, 1, 1, 0, 0];
    triangle := upload(.{vertex_count = 3, triangle_count = 1, vertices = vertices, texcoords = texcoords});
    plain := upload(.{vertex_count = 3, triangle_count = 1, vertices = vertices});
    for * vertices it.* = 0;
    for * texcoords it.* = 0;

    start_frame();
    begin_view();
    accept(#code draw_mesh(triangle, showing(panel), place(19.75, 19.5, 81, 81)));
    accept(#code draw_mesh(plain, colored(ORANGE), place(119.75, 19.5, 81, 81)));
    accept(#code draw_mesh(plain, .{}, place(219.75, 19.5, 41, 41)));
    accept(#code draw_mesh(quad, showing(panel, .{255, 128, 0, 255}), place(280, 20, 40, 40)));
    end_view();
    for row: 0..79 for column: 0..row {
        cell := ifx row < 40 then (ifx column < 40 then 0 else 1) else (ifx column < 40 then 2 else 3);
        paint(*expected, 20 + column, 20 + row, 1, 1, PANEL[cell]);
        paint(*expected, 120 + column, 20 + row, 1, 1, ORANGE);
        if row < 40 paint(*expected, 220 + column, 20 + row, 1, 1, WHITE);
    }
    tinted: [4] Color;
    for * tinted it.* = .{PANEL[it_index].r, cast(u8) ((cast(int) PANEL[it_index].g * 128 + 127) / 255), 0, 255};
    paint_panel(280, 20, 20, tinted);
    show("hand-made");
    accept(#code unload_mesh(triangle));
    accept(#code unload_mesh(plain));
}

check_ten_thousand_copies :: (cull: bool) {
    COLUMNS :: 200;
    ROWS :: 50;
    OUTSIDE :: 101;
    transforms: [OUTSIDE + ROWS * COLUMNS] Matrix;
    tints: [OUTSIDE + ROWS * COLUMNS] Color;
    colors := Color.[SKYBLUE, GOLD];
    start_frame();
    begin_view();
    for 0..OUTSIDE - 1 transforms[it], tints[it] = place(-50, 0, 2, 3), HIDDEN;
    for OUTSIDE..transforms.count - 1 {
        visible := it - OUTSIDE;
        column, row := visible % COLUMNS, visible / COLUMNS;
        transforms[it] = place(xx (2 * column), xx (4 * row), 2, 3);
        tints[it] = colors[(column + row) % 2];
        paint(*expected, 2 * column, 4 * row, 2, 3, tints[it]);
    }
    accept(#code draw_mesh_instanced(quad, colored(WHITE), transforms, tints, cull));
    for * transforms it.* = .{};
    for * tints it.* = HIDDEN;
    end_view();
    show(ifx cull then "copies-in-view" else "copies");
}

new_square :: (texcoords: [] float32 = .[], colors: [] u8 = .[]) -> Mesh {
    CORNERS :: float32.[0, 0, 0, 1, 0, 0, 1, 1, 0, 0, 1, 0];
    square := upload(.{vertex_count = 4, triangle_count = 2, vertices = CORNERS, texcoords = texcoords, colors = colors, indices = QUAD_INDICES});
    square.vertices, square.texcoords, square.colors, square.indices = .[], .[], .[], .[];
    return square;
}

WHOLE_TEXTURE :: float32.[0, 1, 1, 1, 1, 0, 0, 0];

every_corner :: (color: Color) -> [16] u8 {
    return .[color.r, color.g, color.b, color.a, color.r, color.g, color.b, color.a,
             color.r, color.g, color.b, color.a, color.r, color.g, color.b, color.a];
}

check_copied_values :: () {
    maps := MaterialMap.[.{color = GREEN}];
    transform := place(20, 20, 40, 40);
    start_frame();
    begin_view();
    accept(#code draw_mesh(quad, .{maps = maps}, transform));
    maps[0].color = HIDDEN;
    transform = place(0, 0, 400, 200);
    paint(*expected, 20, 20, 40, 40, GREEN);

    doubled := place(80, 20, 40, 40);
    for * row: doubled.coef for * row.* it.* *= 2;
    accept(#code draw_mesh(quad, colored(GOLD), doubled));
    paint(*expected, 80, 20, 40, 40, GOLD);

    half := quad;
    half.triangle_count = 1;
    accept(#code draw_mesh(half, colored(RED), place(139.75, 20, 40.5, 40.5)));
    for row: 0..39 for column: 40 - row..39 paint(*expected, 140 + column, 20 + row, 1, 1, RED);
    nothing := quad;
    nothing.triangle_count = 0;
    accept(#code draw_mesh(nothing, colored(HIDDEN), place(200, 20, 40, 40)));
    accept(#code draw_mesh_instanced(nothing, colored(HIDDEN), .[place(200, 20, 40, 40)]));
    accept(#code draw_mesh_instanced(quad, colored(HIDDEN), .[]));
    end_view();
    show("copied-values");
}

check_smaller_levels :: () {
    LEVELS :: 16 + 4 + 1;
    texels: [LEVELS] Color;
    for * texels it.* = ifx it_index < 16 then RED else ifx it_index < 20 then GREEN else BLUE;
    texture, error := load_texture_from_image(.{data = .{size_of(type_of(texels)), xx texels.data}, width = 4, height = 4, mipmaps = 3});
    check(!error, error);
    start_frame();
    begin_view();
    draw_sizes :: (texture: Texture2D, y: int) {
        accept(#code draw_mesh(quad, showing(texture), place(20, xx y, 4, 4)));
        accept(#code draw_mesh(quad, showing(texture), place(30, xx y, 2, 2)));
        accept(#code draw_mesh(quad, showing(texture), place(40, xx y, 1, 1)));
    }
    paint_sizes :: (y: int, half: Color, quarter: Color) {
        paint(*expected, 20, y, 4, 4, RED);
        paint(*expected, 30, y, 2, 2, half);
        paint(*expected, 40, y, 1, 1, quarter);
    }
    draw_sizes(texture, 20);
    paint_sizes(20, GREEN, BLUE);
    accept(#code set_texture_filter(texture, .POINT));
    draw_sizes(texture, 40);
    paint_sizes(40, GREEN, BLUE);
    accept(#code set_texture_filter(texture, .BILINEAR));
    draw_sizes(texture, 80);
    paint_sizes(80, GREEN, BLUE);
    accept(#code draw_mesh(quad, showing(texture), place(50, 80, 3, 3)));
    paint(*expected, 50, 80, 3, 3, RED);
    accept(#code set_texture_filter(texture, .ANISOTROPIC_16X));
    draw_sizes(texture, 60);
    paint_sizes(60, GREEN, BLUE);
    end_view();
    show("smaller-levels");
    accept(#code unload_texture(texture));
}

check_changes_between_draws :: () {
    square := new_square(WHOLE_TEXTURE, every_corner(WHITE));
    start_frame();
    begin_view();
    accept(#code draw_mesh(square, showing(panel), place(20, 20, 40, 40)));
    paint_panel(20, 20, 20, PANEL);

    change(square, .POSITION, Vector3.[.{0.5, 1, 0}], 3 * size_of(Vector3));
    change(square, .POSITION, float32.[0.5], 0);
    accept(#code draw_mesh(square, showing(panel, WHITE), place(80, 20, 40, 40)));
    for row: 0..39 for column: 20..39 {
        right_half_of_texture := column >= 30;
        paint(*expected, 80 + column, 20 + row, 1, 1, PANEL[(ifx row < 20 then 0 else 2) + ifx right_half_of_texture then 1 else 0]);
    }

    change(square, .TEXCOORD, float32.[0.25, 0.25, 0.25, 0.25, 0.25, 0.25, 0.25, 0.25]);
    accept(#code draw_mesh_instanced(square, showing(panel), .[place(140, 20, 40, 40)]));
    paint(*expected, 160, 20, 20, 40, PANEL[0]);

    change(square, .COLOR, every_corner(.{255, 255, 0, 255}));
    accept(#code draw_mesh(square, colored(WHITE), place(200, 20, 40, 40)));
    paint(*expected, 220, 20, 20, 40, .{255, 255, 0, 255});

    change(square, .POSITION, float32.[0, 0, 0, 1, 0, 0, 1, 1, 0, 0, 1, 0]);
    change(square, .INDICES, u32.[0, 0, 0], 3 * size_of(u32));
    accept(#code draw_mesh(square, colored(WHITE), place(259.75, 20, 40.5, 40.5)));
    for row: 0..39 for column: 40 - row..39 paint(*expected, 260 + column, 20 + row, 1, 1, .{255, 255, 0, 255});
    end_view();
    show("changes-between-draws");

    start_frame();
    begin_view();
    change(square, .INDICES, u32.[0, 2, 3], 3 * size_of(u32));
    change(square, .POSITION, float32.[]);
    accept(#code draw_mesh(square, colored(WHITE), place(20, 20, 40, 40)));
    paint(*expected, 20, 20, 40, 40, .{255, 255, 0, 255});
    change(square, .POSITION, float32.[5, 0, 0, 6, 0, 0, 6, 1, 0, 5, 1, 0]);
    accept(#code draw_mesh_instanced(square, colored(WHITE), .[place(-420, 100, 100, 40)], cull = true));
    paint(*expected, 80, 100, 100, 40, .{255, 255, 0, 255});
    end_view();
    accept(#code unload_mesh(square));
    show("change-in-the-next-frame");
}

used_memory :: () -> s64 {
    memory: Win.PROCESS_MEMORY_COUNTERS;
    check(Win.K32GetProcessMemoryInfo(Win.GetCurrentProcess(), *memory, size_of(Win.PROCESS_MEMORY_COUNTERS)) != 0, "read the memory of the process");
    return xx memory.PagefileUsage;
}

check_memory_of_old_states :: () {
    CHANGES_IN_A_FRAME :: 50;
    TRIANGLES :: 20_000;
    BYTES_OF_A_TRIANGLE :: 60;
    OLD_STATES_OF_A_FRAME :: CHANGES_IN_A_FRAME * TRIANGLES * BYTES_OF_A_TRIANGLE;
    CORNERS :: Vector3.[.{0, 0, 0}, .{1, 0, 0}, .{1, 1, 0}, .{0, 0, 0}, .{1, 1, 0}, .{0, 1, 0}];
    vertices := NewArray(3 * TRIANGLES, Vector3);
    defer array_free(vertices);
    for CORNERS vertices[it_index] = it;
    square := upload(.{vertex_count = vertices.count, triangle_count = TRIANGLES, vertices = .{3 * vertices.count, xx vertices.data}});
    before: s64;
    for frame: 1..6 {
        canceled := frame % 2 == 1;
        start_frame();
        begin_view();
        for 1..CHANGES_IN_A_FRAME {
            change(square, .POSITION, CORNERS);
            accept(#code draw_mesh(square, colored(ifx it == CHANGES_IN_A_FRAME then LIME else HIDDEN), place(20, 20, 40, 40)));
        }
        if canceled refuse("Frame discarded. Call end_mode_3d() before the frame ends.", #code end_drawing());
        else {
            end_view();
            paint(*expected, 20, 20, 40, 40, LIME);
            show("changed-many-times");
        }
        if frame == 2 before = used_memory();
    }
    check(used_memory() - before < OLD_STATES_OF_A_FRAME, "the old states of a changed mesh stay in memory");
    accept(#code unload_mesh(square));
}

check_pictures_after_an_update :: () {
    whole := Color.[RED, RED, RED, RED];
    with_smaller_levels: [16 + 4 + 1] Color;
    for * with_smaller_levels it.* = ifx it_index < 16 then RED else .{0, 255, 0, 0};
    start_frame();
    for shown_before, row: bool.[false, true] {
        y := 20 + 60 * row;
        filled := new_texture(2, 2, .[BLANK, RED, RED, RED]);
        hollow, error := load_texture_from_image(.{data = .{size_of(type_of(with_smaller_levels)), xx with_smaller_levels.data},
                                                   width = 4, height = 4, mipmaps = 3});
        check(!error, error);
        if shown_before {
            accept(#code draw_texture(filled, 200, xx y));
            accept(#code draw_texture(hollow, 220, xx y));
            paint(*expected, 200, y, 2, 2, RED);
            paint(*expected, 200, y, 1, 1, BACKGROUND);
            paint(*expected, 220, y, 4, 4, RED);
        }
        accept(#code update_texture(filled, .{0, 0, 1, 1}, .{size_of(Color), xx whole.data}));
        accept(#code update_texture(hollow, .{0, 0, 2, 2}, .{size_of(type_of(whole)), xx whole.data}));
        begin_view();
        accept(#code draw_mesh(quad, showing(filled), place(20, xx y, 40, 40)));
        paint(*expected, 20, y, 40, 40, RED);
        one_pixel := place(100, xx y, 1, 1);
        if VULKAN accept(#code draw_mesh(quad, showing(hollow), one_pixel));
        else refuse(NEED_VULKAN[0], #code draw_mesh(quad, showing(hollow), one_pixel));
        end_view();
        accept(#code unload_texture(filled));
        accept(#code unload_texture(hollow));
    }
    show("pictures-after-an-update");
}

check_vertex_colors :: () {
    corners := float32.[0, 0, 0, 1, 0, 0, 1, 1, 0, 0, 0, 0, 1, 1, 0, 0, 1, 0];
    texcoords := float32.[0, 1, 1, 1, 1, 0, 0, 1, 1, 0, 0, 0];
    colors := Color.[RED, RED, RED, GREEN, GREEN, GREEN];
    mesh := upload(.{vertex_count = 6, triangle_count = 2, vertices = corners, texcoords = texcoords, colors = .{size_of(type_of(colors)), xx colors.data}});
    white := new_texture(1, 1, .[WHITE]);
    start_frame();
    begin_view();
    accept(#code draw_mesh(mesh, colored(.{255, 0, 255, 255}), place(19.75, 20, 40.5, 40.5)));
    accept(#code draw_mesh_instanced(mesh, showing(white), .[place(79.75, 20, 40.5, 40.5)], .[.{0, 255, 0, 255}]));
    accept(#code set_texture_filter(white, .BILINEAR));
    accept(#code draw_mesh(mesh, showing(white), place(139.75, 20, 40.5, 40.5)));
    end_view();
    for row: 0..39 for column: 0..39 {
        color := ifx column + row > 39 then RED else GREEN;
        paint(*expected, 20 + column, 20 + row, 1, 1, .{color.r, 0, color.b, 255});
        paint(*expected, 80 + column, 20 + row, 1, 1, .{0, color.g, 0, 255});
        paint(*expected, 140 + column, 20 + row, 1, 1, color);
    }
    show("vertex-colors");
    accept(#code unload_mesh(mesh));
    accept(#code unload_texture(white));
}

check_transparency :: () {
    CLEAR_PINK :: Color.{255, 109, 194, 0};
    texture := new_texture(2, 1, .[.{255, 0, 0, 128}, .{0, 255, 0, 255}]);
    square := new_square(colors = every_corner(.{0, 0, 255, 128}));
    late := new_square(colors = every_corner(WHITE));
    start_frame();
    begin_view();
    draw_box(10, 10, 380, 20, 300, WHITE);
    paint(*expected, 10, 10, 380, 20, WHITE);
    draw_over_both :: (x: int, color: Color, alpha: int) {
        paint(*expected, x, 10, 20, 20, mix(color, WHITE, alpha));
        paint(*expected, x, 30, 20, 20, mix(color, BACKGROUND, alpha));
    }
    accept(#code draw_mesh(quad, colored(.{255, 0, 0, 128}), place(20, 10, 20, 40)));
    draw_over_both(20, .{255, 0, 0, 255}, 128);
    accept(#code draw_mesh(quad, showing(texture), place(60, 10, 40, 40)));
    draw_over_both(60, .{255, 0, 0, 255}, 128);
    draw_over_both(80, .{0, 255, 0, 255}, 255);
    accept(#code draw_mesh(square, colored(WHITE), place(120, 10, 20, 40)));
    draw_over_both(120, .{0, 0, 255, 255}, 128);
    accept(#code draw_mesh(quad, colored(CLEAR_PINK), place(160, 10, 20, 40)));
    change(late, .COLOR, every_corner(.{0, 0, 255, 128}));
    accept(#code draw_mesh(late, colored(WHITE), place(200, 10, 20, 40)));
    draw_over_both(200, .{0, 0, 255, 255}, 128);

    places := Matrix.[place(20, 80, 40, 40, 200), place(40, 90, 40, 40, 100)];
    accept(#code draw_mesh_instanced(quad, colored(WHITE), places, .[.{0, 255, 0, 255}, .{255, 0, 0, 128}]));
    paint(*expected, 20, 80, 40, 40, .{0, 255, 0, 255});
    paint(*expected, 40, 90, 40, 40, mix(.{255, 0, 0, 255}, BACKGROUND, 128));
    paint(*expected, 40, 90, 20, 30, mix(.{255, 0, 0, 255}, .{0, 255, 0, 255}, 128));
    end_view();
    show("transparency");
    accept(#code unload_mesh(square));
    accept(#code unload_mesh(late));
    accept(#code unload_texture(texture));
}

wrapped_index :: (wrap: TextureWrap, index: int) -> int {
    FROM_MINUS_TWO_TO_THREE := .[int.[0, 1, 0, 1, 0, 1], int.[0, 0, 0, 1, 1, 1], int.[1, 0, 0, 1, 1, 0], int.[1, 0, 0, 1, 1, 1]];
    row := ifx wrap == .REPEAT then 0 else ifx wrap == .CLAMP then 1 else ifx wrap == .MIRROR_REPEAT then 2 else 3;
    return FROM_MINUS_TWO_TO_THREE[row][index];
}

check_repeating :: () {
    three_times := new_square(float32.[-1, 2, 2, 2, 2, -1, -1, -1]);
    all_at_one := new_square(float32.[1, 1, 1, 1, 1, 1, 1, 1]);
    start_frame();
    begin_view();
    for wrap: TextureWrap.[.REPEAT, .CLAMP, .MIRROR_REPEAT, .MIRROR_CLAMP] {
        if !VULKAN && wrap != .CLAMP continue;
        x := 20 + 80 * it_index;
        accept(#code set_texture_wrap(panel, wrap));
        accept(#code set_texture_filter(panel, .POINT));
        accept(#code draw_mesh(three_times, showing(panel), place(xx x, 20, 60, 60)));
        accept(#code draw_mesh_instanced(three_times, showing(panel), .[place(xx x, 100, 60, 60)]));
        accept(#code set_texture_filter(panel, .BILINEAR));
        accept(#code draw_mesh(three_times, showing(panel), place(xx x, 180, 6, 6)));
        for row: 0..5 for column: 0..5 {
            color := PANEL[2 * wrapped_index(wrap, row) + wrapped_index(wrap, column)];
            paint(*expected, x + 10 * column, 20 + 10 * row, 10, 10, color);
            paint(*expected, x + 10 * column, 100 + 10 * row, 10, 10, color);
            paint(*expected, x + column, 180 + row, 1, 1, color);
        }
    }
    accept(#code set_texture_wrap(panel, .REPEAT));
    accept(#code set_texture_filter(panel, .POINT));
    accept(#code draw_mesh(all_at_one, showing(panel), place(340, 20, 40, 40)));
    paint(*expected, 340, 20, 40, 40, ifx VULKAN then RED else GOLD);
    end_view();
    show("repeating");
    accept(#code unload_mesh(three_times));
    accept(#code unload_mesh(all_at_one));
}

check_render_textures :: () {
    SIDE :: 80;
    target := new_target(SIDE, SIDE);
    twice := new_square(float32.[0, 2, 2, 2, 2, 0, 0, 0]);
    start_frame();
    begin_target(target, .{0, 0, 0, 0});
    begin_target_view(target);
    accept(#code draw_mesh(quad, showing(panel), place(10, 10, 40, 40)));
    accept(#code draw_mesh_instanced(quad, colored(WHITE), .[place(40, 40, 30, 30, 90), place(60, 60, 20, 20, 90)], .[.{255, 0, 0, 128}, LIME]));
    refuse("A render texture cannot be drawn into itself. Call end_texture_mode() first.", #code draw_mesh(quad, showing(target.texture), place(0, 0, 80, 80)));
    accept(#code end_mode_3d());
    showing_target := load_material_default();
    first_released := new_texture(1, 1, .[WHITE]);
    accept(#code set_material_texture(*showing_target, .DIFFUSE, first_released));
    accept(#code set_material_texture(*showing_target, .NORMAL, target.texture));
    refuse("Call end_texture_mode() before unloading a material that shows the active render texture.", #code unload_material(showing_target));
    check(is_material_valid(showing_target) && is_texture_valid(first_released), "a refused release keeps the material and all its textures");
    accept(#code end_texture_mode());
    accept(#code set_material_texture(*showing_target, .NORMAL, .{}));
    accept(#code unload_material(showing_target));

    paint_target :: (x: int, y: int) {
        paint_panel(x + 10, y + 10, 20, PANEL);
        paint(*expected, x + 40, y + 40, 30, 30, mix(.{255, 0, 0, 255}, BACKGROUND, 128));
        paint(*expected, x + 40, y + 40, 10, 10, mix(.{255, 0, 0, 255}, PANEL[3], 128));
        paint(*expected, x + 60, y + 60, 20, 20, LIME);
    }
    accept(#code draw_texture(target.texture, 10, 10));
    paint_target(10, 10);
    begin_view();
    accept(#code draw_mesh(quad, showing(target.texture), place(100, 10, 80, 80)));
    accept(#code draw_mesh(twice, showing(target.texture), place(200, 10, 160, 160)));
    end_view();
    paint_target(100, 10);
    for 0..3 paint_target(200 + 80 * (it % 2), 10 + 80 * (it / 2));
    show("render-textures");
    accept(#code unload_render_texture(target));
    accept(#code unload_mesh(twice));
}

check_release_before_the_frame_ends :: () {
    square := new_square(WHOLE_TEXTURE);
    texture := new_texture(2, 2, PANEL);
    material := load_material_default();
    accept(#code set_material_texture(*material, .DIFFUSE, texture));
    start_frame();
    begin_view();
    accept(#code draw_mesh(square, material, place(20, 20, 40, 40)));
    paint_panel(20, 20, 20, PANEL);
    if VULKAN {
        change(square, .TEXCOORD, float32.[0.75, 0.25, 0.75, 0.25, 0.75, 0.25, 0.75, 0.25]);
        accept(#code draw_mesh(square, material, place(80, 20, 40, 40)));
        paint(*expected, 80, 20, 40, 40, PANEL[1]);
    }
    uploaded_in_between := new_square();
    accept(#code unload_mesh(square));
    accept(#code unload_material(material));
    check(!is_texture_valid(texture), "unload_material() did not release the texture it shows");
    replacement := new_square();
    refuse(UNKNOWN_MESH, #code draw_mesh(square, colored(HIDDEN), place(140, 20, 40, 40)));
    accept(#code draw_mesh(replacement, colored(LIME), place(200, 20, 40, 40)));
    paint(*expected, 200, 20, 40, 40, LIME);
    end_view();
    show("released-before-the-frame-ends");
    accept(#code unload_mesh(replacement));
    accept(#code unload_mesh(uploaded_in_between));
}

UNKNOWN_MESH :: "Provide an uploaded mesh. This one was never uploaded or is already unloaded.";
NOTHING_TO_UNLOAD :: "Provide an uploaded mesh to unload_mesh(). This one was never uploaded or is already unloaded.";
NO_MATERIAL_TO_UNLOAD :: "Provide a material that the library made to unload_material(). This one is hand-made or already unloaded.";
NO_MODEL_TO_UNLOAD :: "Provide a loaded model to unload_model(). This one was never loaded or is already unloaded.";
NO_ANIMATIONS_TO_UNLOAD :: "Provide the whole list from load_model_animations(). This one was never loaded or is already unloaded.";
MATERIAL_UNLOADED :: "This material is already unloaded.";

can_draw :: (mesh: Mesh, material := Material.{}) -> bool {
    start_frame();
    begin_view();
    drawn := draw_mesh(mesh, material, place(0, 0, 10, 10));
    end_view();
    accept(#code end_drawing());
    return drawn;
}

model_of :: (mesh: Mesh) -> Model {
    model, error := load_model_from_mesh(mesh);
    check(!error, error);
    return model;
}

check_owners :: () {
    shared := new_square();
    first, second := model_of(shared), model_of(shared);
    check(first.id && second.id && first.id != second.id, "each model has a number of its own");
    check(can_draw(second.meshes[0], second.materials[0]), "a mesh in two models can be drawn");
    accept(#code unload_model(first));
    check(!can_draw(second.meshes[0]), "the first release takes the shared mesh along");
    accept(#code unload_model(second));
    refuse(NO_MODEL_TO_UNLOAD, #code unload_model(first));
    refuse(NOTHING_TO_UNLOAD, #code unload_mesh(shared));

    own_arrays := new_square();
    ownership.keep(own_arrays.id, NewArray(16, float32, allocator = context.default_allocator).data);
    accept(#code unload_mesh(own_arrays));

    material := load_material_default();
    check(is_material_valid(material), "a new material is valid");
    old_copy := material;
    accept(#code unload_material(material));
    check(!can_draw(quad, old_copy), "a released material cannot be drawn");
    check(!is_material_valid(old_copy), "a released material is not valid");
    refuse(MATERIAL_UNLOADED, #code set_material_texture(*old_copy, .DIFFUSE, panel));
    refuse(NO_MATERIAL_TO_UNLOAD, #code unload_material(old_copy));
    refuse(NO_MATERIAL_TO_UNLOAD, #code unload_material(colored(RED)));

    animations := NewArray(2, ModelAnimation, allocator = context.default_allocator);
    animations[0].id = renderer_types.take_ids();
    ownership.own(animations[0].id, .ANIMATIONS, animations.count);
    ownership.keep(animations[0].id, animations.data);
    refuse(NO_ANIMATIONS_TO_UNLOAD, #code unload_model_animations(.{1, animations.data + 1}));
    refuse(NO_ANIMATIONS_TO_UNLOAD, #code unload_model_animations(.{1, animations.data}));
    accept(#code unload_model_animations(animations));
    refuse(NO_ANIMATIONS_TO_UNLOAD, #code unload_model_animations(animations));

    corners := float32.[0, 0, 0, 1, 0, 0, 0, 1, 0];
    original := Mesh.{vertex_count = 3, triangle_count = 1, vertices = corners};
    copy := original;
    accept(#code upload_mesh(*original, false));
    refuse(NOTHING_TO_UNLOAD, #code unload_mesh(copy));
    check(!can_draw(copy) && can_draw(original), "only the uploaded value can be drawn");
    accept(#code unload_mesh(original));
    check(corners[3] == 1, "the arrays of the program stay");

    textured := model_of(new_square());
    texture := new_texture(2, 2, PANEL);
    accept(#code set_material_texture(*textured.materials[0], .DIFFUSE, texture));
    accept(#code set_material_texture(*textured.materials[0], .NORMAL, texture));
    accept(#code unload_material(textured.materials[0]));
    check(!is_texture_valid(texture), "the material releases the textures it shows");
    accept(#code unload_model(textured));

    keeps_texture := model_of(new_square());
    texture = new_texture(2, 2, PANEL);
    accept(#code set_material_texture(*keeps_texture.materials[0], .DIFFUSE, texture));
    accept(#code unload_model(keeps_texture));
    accept(#code unload_texture(texture));

    exchanged := model_of(new_square());
    loaded_with_it := exchanged.meshes[0];
    exchanged.meshes[0] = quad;
    accept(#code unload_model(exchanged));
    check(can_draw(quad), "the mesh of the program stays when its model goes");
    refuse(NOTHING_TO_UNLOAD, #code unload_mesh(loaded_with_it));

    without_mesh, error := load_model_from_mesh(.{});
    check(error == "Provide an uploaded mesh to load_model_from_mesh(). This one is empty or already unloaded.", error);
    check(!without_mesh.meshes.count && without_mesh.materials.count == 1, "a failed model has one material and no mesh");
    accept(#code unload_model(without_mesh));
}

check_memory_of_owners :: () {
    check_owners();
    allocations_before_this_call_will_not_be_considered_leaks();
    {
        auto_release_temp();
        check_owners();
    }
    report := make_leak_report();
    defer deinit(*report);
    for report.sorted_summaries check(false, tprint("% arrays with % bytes were never released", it.count, it.bytes));
}

BROKEN_COORDINATES :: "Mesh positions and texture coordinates must be finite.";

check_refusals :: () {
    corners := float32.[0, 0, 0, 1, 0, 0, 1, 1, 0, 0, 1, 0];
    valid := Mesh.{vertex_count = 4, triangle_count = 2, vertices = corners, indices = QUAD_INDICES};
    refuse_upload :: (reason: string, mesh: Mesh) {
        broken := mesh;
        refuse(reason, #code upload_mesh(*broken, false));
        check(!broken.id, "a refused mesh has no number");
    }
    wrong := valid; wrong.vertex_count = 0; refuse_upload("Mesh.vertex_count must be between 1 and 16,777,216.", wrong);
    wrong = valid; wrong.triangle_count = 0; refuse_upload("Mesh.triangle_count must be at least 1.", wrong);
    wrong = valid; wrong.vertices.count -= 1; refuse_upload("Mesh.vertices needs 3 numbers for each vertex of Mesh.vertex_count.", wrong);
    wrong = valid; wrong.vertices = .[]; refuse_upload("Mesh.vertices needs 3 numbers for each vertex of Mesh.vertex_count.", wrong);
    wrong = valid; wrong.texcoords = float32.[0, 0]; refuse_upload("Mesh.texcoords needs 2 numbers for each vertex of Mesh.vertex_count.", wrong);
    wrong = valid; wrong.texcoords2 = float32.[0, 0]; refuse_upload("Mesh.texcoords2 needs 2 numbers for each vertex of Mesh.vertex_count.", wrong);
    wrong = valid; wrong.normals = float32.[0, 0, 1]; refuse_upload("Mesh.normals needs 3 numbers for each vertex of Mesh.vertex_count.", wrong);
    wrong = valid; wrong.tangents = float32.[0, 0, 1, 1]; refuse_upload("Mesh.tangents needs 4 numbers for each vertex of Mesh.vertex_count.", wrong);
    wrong = valid; wrong.colors = u8.[0, 0, 1, 1]; refuse_upload("Mesh.colors needs 4 numbers for each vertex of Mesh.vertex_count.", wrong);
    wrong = valid; wrong.bone_indices = u8.[0, 0, 1, 1]; refuse_upload("Mesh.bone_indices needs 4 numbers for each vertex of Mesh.vertex_count.", wrong);
    wrong = valid; wrong.bone_weights = float32.[0, 0, 1, 1]; refuse_upload("Mesh.bone_weights needs 4 numbers for each vertex of Mesh.vertex_count.", wrong);
    wrong = valid; wrong.anim_vertices = float32.[0, 0, 1]; refuse_upload("Mesh.anim_vertices and Mesh.anim_normals need 3 numbers for each vertex of Mesh.vertex_count.", wrong);
    wrong = valid; wrong.triangle_count = 1; refuse_upload("Mesh.indices needs three numbers for each triangle of Mesh.triangle_count.", wrong);
    wrong = valid; wrong.indices = .[]; refuse_upload("A mesh without indices needs three vertices for each triangle of Mesh.triangle_count.", wrong);
    wrong = valid; wrong.indices = u32.[0, 1, 2, 0, 2, 4]; refuse_upload("A mesh index points past the last vertex.", wrong);
    for bad: float32.[FLOAT32_NAN, FLOAT32_INFINITY] {
        broken := corners;
        broken[11] = bad;
        wrong = valid; wrong.vertices = broken; refuse_upload(BROKEN_COORDINATES, wrong);
        texcoords := WHOLE_TEXTURE;
        texcoords[7] = bad;
        wrong = valid; wrong.texcoords = texcoords; refuse_upload(BROKEN_COORDINATES, wrong);
    }
    square := valid;
    accept(#code upload_mesh(*square, false));
    refuse("This mesh already has an id from an earlier upload_mesh(). Change it with update_mesh_buffer().", #code upload_mesh(*square, false));

    refuse("Call begin_mode_3d() before draw_mesh().", #code draw_mesh(square, colored(HIDDEN), place(0, 0, 40, 40)));
    refuse("Call begin_mode_3d() before draw_mesh_instanced().", #code draw_mesh_instanced(square, colored(HIDDEN), .[place(0, 0, 40, 40)]));
    empty := new_target(20, 20);
    gone := new_texture(1, 1, .[WHITE]);
    accept(#code unload_texture(gone));
    start_frame();
    begin_view();
    everywhere := place(0, 0, 400, 200, 1);
    refuse(UNKNOWN_MESH, #code draw_mesh(valid, colored(HIDDEN), everywhere));
    refuse(UNKNOWN_MESH, #code draw_mesh_instanced(valid, colored(HIDDEN), .[everywhere]));
    shaded := colored(HIDDEN);
    shaded.shader.id = 1;
    refuse(ifx VULKAN then "The shader of this material is already unloaded."
           else "draw_mesh() with a shader in the material needs the Vulkan renderer. Direct3D 12 does not support it yet.",
           #code draw_mesh(square, shaded, everywhere));
    refuse("Provide a live texture. This one is already unloaded.", #code draw_mesh(square, showing(gone), everywhere));
    refuse("This render texture has no contents. Draw into it after begin_texture_mode() first.", #code draw_mesh(square, showing(empty.texture), everywhere));
    refuse("Provide one tint for each transform, or none.", #code draw_mesh_instanced(square, colored(WHITE), .[everywhere, everywhere], .[HIDDEN]));
    refuse("Provide valid transforms and tints.", #code draw_mesh_instanced(square, colored(WHITE), .[everywhere], .{count = 1}));
    larger := square;
    larger.triangle_count = 3;
    refuse("A mesh cannot draw more triangles than it had in upload_mesh().", #code draw_mesh(larger, colored(HIDDEN), everywhere));
    for bad: float32.[FLOAT32_NAN, FLOAT32_INFINITY] {
        broken := everywhere;
        broken._13 = bad;
        OUT_OF_RANGE :: "Mesh transform exceeds the finite clip coordinate range.";
        refuse(OUT_OF_RANGE, #code draw_mesh(square, colored(HIDDEN), broken));
        refuse(OUT_OF_RANGE, #code draw_mesh_instanced(square, colored(HIDDEN), .[everywhere, broken]));
    }
    accept(#code draw_mesh(square, colored(GOLD), place(20, 20, 40, 40)));
    paint(*expected, 20, 20, 40, 40, GOLD);
    end_view();
    show("refusals");
    accept(#code unload_mesh(square));
    accept(#code unload_render_texture(empty));

    material := load_material_default();
    refuse("Load the texture before set_material_texture(). This one is empty or already unloaded.", #code set_material_texture(*material, .DIFFUSE, gone));
    small := colored(WHITE);
    refuse("This material has no such map. load_material_default() makes all of them.", #code set_material_texture(*small, .SPECULAR, panel));
    accept(#code unload_material(material));
}

check_refused_changes :: () {
    square := new_square(WHOLE_TEXTURE, every_corner(WHITE));
    refuse("Provide an uploaded mesh to update_mesh_buffer().", #code update_mesh_buffer(Mesh.{}, .POSITION, float32.[0], 0));
    refuse("This array of a mesh holds float32 values.", #code update_mesh_buffer(square, .POSITION, u32.[0], 0));
    refuse("This array of a mesh holds float32 values.", #code update_mesh_buffer(square, .TEXCOORD, float64.[0], 0));
    refuse("Colors and bone numbers of a mesh are u8 values.", #code update_mesh_buffer(square, .COLOR, float32.[0], 0));
    refuse("The indices of a mesh are u32 values.", #code update_mesh_buffer(square, .INDICES, u16.[0], 0));
    refuse("This mesh was uploaded without such an array.", #code update_mesh_buffer(square, .NORMAL, float32.[0], 0));
    TOO_FAR :: "The new values must lie inside the array of the mesh.";
    refuse(TOO_FAR, #code update_mesh_buffer(square, .POSITION, float32.[0], -4));
    refuse(TOO_FAR, #code update_mesh_buffer(square, .POSITION, float32.[0, 0], 44));
    refuse(TOO_FAR, #code update_mesh_buffer(square, .POSITION, float32.[0], 48));
    x: float32;
    refuse(TOO_FAR, #code update_mesh_buffer(square, .POSITION, ([] float32).{-1, *x}, 0));
    refuse("The offset counts bytes and must not cut a value in half.", #code update_mesh_buffer(square, .POSITION, float32.[0], 2));
    refuse(BROKEN_COORDINATES, #code update_mesh_buffer(square, .POSITION, float32.[0, FLOAT32_NAN], 0));
    refuse("A mesh index points past the last vertex.", #code update_mesh_buffer(square, .INDICES, u32.[0, 4], 0));
    start_frame();
    begin_view();
    accept(#code draw_mesh(square, showing(panel), place(20, 20, 40, 40)));
    paint_panel(20, 20, 20, PANEL);
    end_view();
    show("refused-changes");
    accept(#code unload_mesh(square));
}

warnings: [..] string;

collect_warning :: (level: TraceLogLevel, message: string) {
    if level == .WARNING array_add(*warnings, copy_string(message));
}

NEED_VULKAN :: string.[
    "draw_mesh() with a transparent color needs the Vulkan renderer. Direct3D 12 does not support it yet.",
    "draw_mesh_instanced() with a transparent color needs the Vulkan renderer. Direct3D 12 does not support it yet.",
    "draw_mesh() with colors on the vertices needs the Vulkan renderer. Direct3D 12 does not support it yet.",
    "draw_mesh() with a repeated texture needs the Vulkan renderer. Direct3D 12 does not support it yet.",
    "update_mesh_buffer() needs the Vulkan renderer. Direct3D 12 does not support it yet.",
];

check_refusals_on_direct3d12 :: (first_in_window: bool) {
    sheer_texture := new_texture(1, 1, .[SHEER]);
    with_colors := new_square(colors = every_corner(WHITE));
    twice := new_square(float32.[0, 2, 2, 2, 2, 0, 0, 0]);
    set_trace_log_callback(collect_warning);
    start_frame();
    begin_view();
    for 1..2 {
        everywhere := place(0, 0, 400, 200, 1);
        refuse(NEED_VULKAN[0], #code draw_mesh(quad, colored(SHEER), everywhere));
        refuse(NEED_VULKAN[0], #code draw_mesh(quad, showing(sheer_texture), everywhere));
        refuse(NEED_VULKAN[1], #code draw_mesh_instanced(quad, colored(WHITE), .[everywhere], .[SHEER]));
        refuse(NEED_VULKAN[2], #code draw_mesh(with_colors, colored(WHITE), everywhere));
        refuse(NEED_VULKAN[3], #code draw_mesh(twice, showing(panel), everywhere));
        refuse(NEED_VULKAN[4], #code update_mesh_buffer(quad, .POSITION, float32.[5], 0));
    }
    set_trace_log_callback(null);
    count := ifx first_in_window then NEED_VULKAN.count else 0;
    check(warnings.count == count, tprint("% warnings instead of %: %", warnings.count, count, warnings));
    for warnings {
        check(it == NEED_VULKAN[it_index], tprint("warning % is '%'", it_index, it));
        free(it);
    }
    warnings.count = 0;
    accept(#code draw_mesh(quad, showing(panel), place(20, 20, 40, 40)));
    paint_panel(20, 20, 20, PANEL);
    accept(#code draw_mesh(twice, colored(LIME), place(80, 20, 40, 40)));
    paint(*expected, 80, 20, 40, 40, LIME);
    end_view();
    show("refusals-on-direct3d12");
    accept(#code unload_mesh(with_colors));
    accept(#code unload_mesh(twice));
    accept(#code unload_texture(sheer_texture));
}

check_canceled_frames :: () {
    square := new_square(WHOLE_TEXTURE);
    released := new_square();
    start_frame();
    begin_view();
    accept(#code draw_mesh(square, colored(HIDDEN), place(0, 0, 200, 200)));
    accept(#code draw_mesh_instanced(released, colored(HIDDEN), .[place(200, 0, 200, 200)]));
    if VULKAN change(square, .TEXCOORD, float32.[0.25, 0.75, 0.25, 0.75, 0.25, 0.75, 0.25, 0.75]);
    accept(#code draw_mesh(square, colored(HIDDEN), place(0, 0, 200, 200)));
    accept(#code unload_mesh(released));
    refuse("Frame discarded. Call end_mode_3d() before the frame ends.", #code end_drawing());

    start_frame();
    begin_view();
    accept(#code draw_mesh(square, showing(panel), place(20, 20, 40, 40)));
    if VULKAN paint(*expected, 20, 20, 40, 40, PANEL[2]); else paint_panel(20, 20, 20, PANEL);
    end_view();
    show("after-a-canceled-frame");
    accept(#code unload_mesh(square));
}

check_all :: (name: string) {
    round = name;
    quad = new_quad();
    panel = new_texture(2, 2, PANEL);
    check_hand_made_mesh();
    check_ten_thousand_copies(false);
    check_ten_thousand_copies(true);
    check_copied_values();
    check_smaller_levels();
    check_repeating();
    check_refusals();
    if VULKAN {
        check_changes_between_draws();
        check_memory_of_old_states();
        check_refused_changes();
        check_vertex_colors();
        check_transparency();
        check_render_textures();
    } else check_refusals_on_direct3d12(first_in_window = name != "resized");
    check_pictures_after_an_update();
    check_release_before_the_frame_ends();
    check_memory_of_owners();
    check_canceled_frames();
    accept(#code unload_mesh(quad));
    accept(#code unload_texture(panel));
    reset_temporary_storage();
}

check_nothing_survives_the_window :: () {
    mesh := new_square();
    material := load_material_default();
    model := model_of(new_square());
    last := model.id;
    start_frame();
    begin_view();
    accept(#code draw_mesh(mesh, material, place(0, 0, 40, 40)));
    end_view();
    if round == "resized" accept(#code end_drawing());
    close_window();
    refuse(NOTHING_TO_UNLOAD, #code unload_mesh(mesh));
    refuse(NO_MATERIAL_TO_UNLOAD, #code unload_material(material));
    refuse(NO_MODEL_TO_UNLOAD, #code unload_model(model));
    accept(#code init_window(WIDTH, HEIGHT, TITLE));
    for 1..3 {
        next := new_square();
        check(next.id > last, "a number was used again in the next window");
    }
    refuse(NOTHING_TO_UNLOAD, #code unload_mesh(mesh));
    check(!can_draw(mesh), "a mesh of the closed window cannot be drawn");
    refuse(NO_MATERIAL_TO_UNLOAD, #code unload_material(material));
}

main :: () {
    args := get_command_line_arguments();
    defer free(args.data);
    check(args.count == 2, "usage: meshes_3d.exe OUTPUT_DIRECTORY");
    output = args[1];
    check(Win.SetEnvironmentVariableA("SDL_WINDOW_ACTIVATE_WHEN_SHOWN", "0") != 0, "disable window activation");
    corners := float32.[0, 0, 0, 1, 0, 0, 0, 1, 0];
    early := Mesh.{vertex_count = 3, triangle_count = 1, vertices = corners};
    refuse("Call init_window() before upload_mesh().", #code upload_mesh(*early, false));
    material := load_material_default();
    accept(#code unload_material(material));
    material = load_material_default();
    close_window();
    refuse(NO_MATERIAL_TO_UNLOAD, #code unload_material(material));
    material = load_material_default();

    accept(#code init_window(WIDTH, HEIGHT, TITLE));
    accept(#code upload_mesh(*early, false));
    check(can_draw(early, material), "a material from before the window can be drawn");
    check_all("first");
    accept(#code set_window_size(420, 240));
    poll_input_events();
    check(get_screen_width() == 420 && get_screen_height() == 240, "the window did not take the new size");
    check_all("resized");
    check_renderer(DRAWING_RENDERER, renderer_info());
    check_nothing_survives_the_window();
    check_all("reopened");
    check_nothing_survives_the_window();
    close_window();
    array_free(expected.pixels);
    array_free(warnings);
    print("PASS meshes\n");
}
