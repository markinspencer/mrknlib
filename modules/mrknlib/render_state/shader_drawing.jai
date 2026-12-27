Active_Shader :: struct {
    id: u64;
    automatic: Automatic_Locations;
    pixel_width, pixel_height: float64;
    moves_vertices: bool;
}

Automatic_Locations :: struct {
    mvp, view, projection, model, normal, diffuse_color, specular_color: s64;
}

Surface_Shader :: struct {
    using shader: Active_Shader;
    maps: [11] Map_Place;
    diffuse, specular: [4] float32;
}

Map_Place :: struct {
    location: s64;
    texture_id: u64;
}

Prepared_Shader :: struct {
    setup: u32;
    version: u64;
    shader: Active_Shader;
    width, height: float32;
    camera: Camera_Placement;
    view: View_3D;
}

shader_is_active :: inline () -> bool {
    return frame.shader.id != 0;
}

shader_moves_vertices :: inline () -> bool {
    return frame.shader.moves_vertices;
}

shader_error :: inline () -> string {
    return ifx shader_is_active() then active_shader_error() else "";
}

#if D3D12 {
    active_shader_error :: () -> string { return ""; }
    append_shader_quad :: (texture_id: u64, corners: [4] backend.Vertex) {}
    append_shader_triangles :: (corners: [] Vector3, color: Color) {}
    append_shader_picture :: (picture_id: u64, corners: [4] Vector3, texcoords: [4] [2] float32, color: Color) {}
    append_shader_lines :: (points: [] Vector3, color: Color) {}
} else {
    TEXTURES_OF_A_SHADER :: programs.MAX_TEXTURES;

    shown_textures :: (surface: Surface_Shader) -> [TEXTURES_OF_A_SHADER] u64 {
        shown: [TEXTURES_OF_A_SHADER] u64;
        for sampler, place: programs.find(surface.id).samplers {
            shown[place] = sampler.texture_id;
            for surface.maps if it.texture_id && it.location == sampler.location shown[place] = it.texture_id;
        }
        return shown;
    }

    samplers_of :: (surface: Surface_Shader) -> [] programs.Sampler {
        return programs.find(surface.id).samplers;
    }

    not_a_cubemap :: (texture_id: u64) -> error: string {
        if backend.is_cubemap(texture_id) return "";
        exists := backend.texture_size(texture_id) != 0 || is_target_depth(texture_id);
        return ifx exists then "A samplerCube needs a cubemap from load_texture_cubemap(). This texture is flat." else
            "Provide a live cubemap. This one is already unloaded.";
    }

    setup_of_mesh :: (surface: Surface_Shader, model: Matrix4, normal: Matrix4) -> u32 {
        program := programs.find(surface.id);
        backend.queue_shader(program.id);
        shown := shown_textures(surface);
        textures: [TEXTURES_OF_A_SHADER] backend.Shader_Texture;
        for program.samplers textures[it_index] = .{backend.queue_texture(shown[it_index]), backend.texture_sampling(shown[it_index])};
        return add_setup(program, surface.shader, array_view(textures, 0, program.samplers.count),
                         .{rows_of(model), rows_of(normal), surface.diffuse, surface.specular});
    }

    active_shader_error :: no_inline () -> string {
        program := programs.find(frame.shader.id);
        if !program || !backend.is_live_shader(frame.shader.id) return "The active shader was unloaded. Call end_shader_mode() before drawing.";
        for program.samplers {
            if !it.texture_id continue;
            if it.cube {
                if !backend.is_cubemap(it.texture_id) return UNLOADED_TEXTURE;
                continue;
            }
            if is_drawn_into(it.texture_id) return "The active shader reads the render texture that is being drawn. Give it another one with set_shader_value_texture().";
            error := prepare_depth(it.texture_id);
            if error return error;
            width, _, ready := backend.texture_size(it.texture_id);
            if !width return UNLOADED_TEXTURE;
            if !ready return "A render texture of the active shader has no contents. Draw into it first.";
        }
        return "";
    }

    append_shader_quad :: no_inline (texture_id: u64, corners: [4] backend.Vertex) {
        width, height := backend.picture_size(texture_id);
        placed: [4] backend.Shader_Vertex;
        for * placed {
            corner := *corners[it_index];
            point, exists := from_screen((cast(float64) corner.position[0] + 1) * frame.width / 2,
                                         (cast(float64) corner.position[1] + 1) * frame.height / 2);
            if !exists return;
            it.* = .{position = .[xx point[0], xx point[1], DEPTH_OF_PICTURES], normal = TOWARDS_VIEWER, color = corner.color,
                     texcoord = .[corner.texel[0] / width, corner.texel[1] / height]};
        }
        append_shader_vertices(.[placed[0], placed[1], placed[2], placed[0], placed[2], placed[3]], texture_id);
    }

    append_shader_triangles :: (corners: [] Vector3, color: Color) {
        for 0..corners.count / 3 - 1 {
            points := array_view(corners, 3 * it, 3);
            normal := normal_of(points[0], points[1], points[2]);
            append_shader_vertices(.[corner_at(points[0], normal, color), corner_at(points[1], normal, color), corner_at(points[2], normal, color)],
                                   depth = true);
        }
    }

    append_shader_picture :: (picture_id: u64, corners: [4] Vector3, texcoords: [4] [2] float32, color: Color) {
        normal := normal_of(corners[0], corners[1], corners[2]);
        placed: [4] backend.Shader_Vertex;
        for * placed {
            it.* = corner_at(corners[it_index], normal, color);
            it.texcoord = texcoords[it_index];
        }
        append_shader_vertices(.[placed[0], placed[1], placed[2], placed[0], placed[2], placed[3]], picture_id, depth = true);
    }

    append_shader_lines :: (points: [] Vector3, color: Color) {
        for 0..points.count / 2 - 1 {
            append_shader_vertices(.[corner_at(points[2 * it], TOWARDS_VIEWER, color), corner_at(points[2 * it + 1], TOWARDS_VIEWER, color)],
                                   depth = true, lines = true);
        }
    }
}

#scope_file

#import "Basic";

Math :: #import "Math";
Vector3 :: Math.Vector3;
Matrix4 :: Math.Matrix4;

#if !D3D12 {
    programs :: #import "mrknlib/shader_programs";

    UNLOADED_TEXTURE :: "A texture of the active shader was unloaded. Give it another one with set_shader_value_texture().";
    DEPTH_OF_PICTURES :: -1.0;
    TOWARDS_VIEWER :: float32.[0, 0, 1];

    from_screen :: (x: float64, y: float64) -> [2] float64, exists: bool {
        using frame.camera;
        if !active return .[x, y], true;
        determinant := x_axis[0] * y_axis[1] - y_axis[0] * x_axis[1];
        if determinant == 0 return .[0, 0], false;
        right, down := x - offset[0], y - offset[1];
        return .[(right * y_axis[1] - down * y_axis[0]) / determinant, (down * x_axis[0] - right * x_axis[1]) / determinant], true;
    }

    corner_at :: (point: Vector3, normal: [3] float32, color: Color) -> backend.Shader_Vertex {
        return .{position = .[point.x, point.y, point.z], normal = normal, color = color_bytes(color)};
    }

    normal_of :: (a: Vector3, b: Vector3, c: Vector3) -> [3] float32 {
        first := float64.[cast(float64) b.x - a.x, cast(float64) b.y - a.y, cast(float64) b.z - a.z];
        second := float64.[cast(float64) c.x - a.x, cast(float64) c.y - a.y, cast(float64) c.z - a.z];
        normal := float64.[first[1] * second[2] - first[2] * second[1], first[2] * second[0] - first[0] * second[2], first[0] * second[1] - first[1] * second[0]];
        length := Math.sqrt(normal[0] * normal[0] + normal[1] * normal[1] + normal[2] * normal[2]);
        if !(length > 0) return TOWARDS_VIEWER;
        return .[xx (normal[0] / length), xx (normal[1] / length), xx (normal[2] / length)];
    }

    append_shader_vertices :: (vertices: [] backend.Shader_Vertex, texture_id: u64 = 0, depth := false, lines := false) {
        setup := prepared_setup();
        array_add(*frame.shaders.vertices, ..vertices);
        first_in_window := depth && !frame.output_id && !frame.window_has_depth;
        if frame.batches.count && !first_in_window {
            last := *frame.batches[frame.batches.count - 1];
            if last.shader_setup == setup && last.depth == depth && last.lines == lines && last.count && !last.closed &&
               last.output_id == frame.output_id && last.texture_id == texture_id &&
               backend.same_clip(last.clip, frame.clip) && backend.same_blend(last.blend, frame.blend) {
                last.count += xx vertices.count;
                return;
            }
        }
        if first_in_window frame.window_has_depth = true;
        array_add(*frame.batches, .{output_id = frame.output_id, texture_id = texture_id, count = xx vertices.count, clip = frame.clip,
                                    sampling = backend.texture_sampling(texture_id, queued = true), blend = frame.blend,
                                    shader_setup = setup, depth = depth, lines = lines, clear_depth = first_in_window});
    }

    prepared_setup :: () -> u32 {
        program := programs.find(frame.shader.id);
        backend.queue_shader(program.id);
        using frame.prepared;
        same_values := setup && shader.id == program.id && version == program.version && width == frame.width && height == frame.height &&
            shader.pixel_width == frame.shader.pixel_width && shader.pixel_height == frame.shader.pixel_height &&
            !memcmp(*shader.automatic, *frame.shader.automatic, size_of(Automatic_Locations)) &&
            same_camera(camera, frame.camera) && same_view(view, frame.view);
        textures: [programs.MAX_TEXTURES] backend.Shader_Texture;
        for program.samplers textures[it_index] = .{backend.queue_texture(it.texture_id), backend.texture_sampling(it.texture_id)};
        used := array_view(textures, 0, program.samplers.count);
        if same_values && same_textures(used) return setup;

        added := add_setup(program, frame.shader, used, .{});
        frame.prepared = .{added, program.version, frame.shader, frame.width, frame.height, frame.camera, frame.view};
        return setup;
    }

    add_setup :: (program: *programs.Program, shader: Active_Shader, textures: [] backend.Shader_Texture, surface: Surface) -> u32 {
        first_byte, first_texture := frame.shaders.values.count, frame.shaders.textures.count;
        array_add(*frame.shaders.values, ..program.values);
        array_add(*frame.shaders.textures, ..textures);
        write_automatic_values(program, shader, surface, frame.shaders.values.data + first_byte);
        array_add(*frame.shaders.setups, .{program.id, first_byte, first_texture});
        return xx frame.shaders.setups.count;
    }

    same_textures :: (textures: [] backend.Shader_Texture) -> bool {
        first := frame.shaders.setups[frame.prepared.setup - 1].first_texture;
        for textures {
            earlier := *frame.shaders.textures[first + it_index];
            if earlier.picture_id != it.picture_id || memcmp(*earlier.sampling, *it.sampling, size_of(backend.Sampling)) return false;
        }
        return true;
    }

    same_camera :: (a: Camera_Placement, b: Camera_Placement) -> bool {
        if !a.active && !b.active return true;
        return a.active == b.active && same_numbers(a.x_axis, b.x_axis) && same_numbers(a.y_axis, b.y_axis) && same_numbers(a.offset, b.offset);
    }

    same_view :: (a: View_3D, b: View_3D) -> bool {
        if !a.active && !b.active return true;
        numbers :: (using view: View_3D) -> [17] float64 {
            return .[position.x, position.y, position.z, right.x, right.y, right.z, up.x, up.y, up.z, forward.x, forward.y, forward.z,
                     scale_x, scale_y, near, scale_z, ifx orthographic then 1 else 0];
        }
        return a.active == b.active && same_numbers(numbers(a), numbers(b));
    }

    same_numbers :: (a: [] float64, b: [] float64) -> bool {
        for a if it != b[it_index] return false;
        return true;
    }

    Row :: [4] float64;
    Rows :: [4] Row;
    IDENTITY :: Row.[.[1, 0, 0, 0], .[0, 1, 0, 0], .[0, 0, 1, 0], .[0, 0, 0, 1]];

    Surface :: struct {
        model := IDENTITY;
        normal := IDENTITY;
        diffuse := float32.[1, 1, 1, 1];
        specular := float32.[1, 1, 1, 1];
    }

    rows_of :: (matrix: Matrix4) -> Rows {
        rows: Rows;
        for * row, y: rows for * row.* it.* = matrix.coef[y][it_index];
        return rows;
    }

    write_automatic_values :: (program: *programs.Program, shader: Active_Shader, surface: Surface, values: *u8) {
        using shader.automatic;
        seen_from, projected := camera_matrices();
        write_matrix(program, values, mvp, product(projected, product(seen_from, surface.model)));
        write_matrix(program, values, view, seen_from);
        write_matrix(program, values, projection, projected);
        write_matrix(program, values, model, surface.model);
        write_matrix(program, values, normal, surface.normal);
        write_vector(program, values, diffuse_color, surface.diffuse);
        write_vector(program, values, specular_color, surface.specular);
        width: float64 = frame.width;
        height: float64 = frame.height;
        write_vector(program, values, programs.find_location(program, programs.OUTPUT_AREA),
                     .[xx (width / shader.pixel_width), xx (height / shader.pixel_height), frame.height, 0]);
    }

    write_matrix :: (program: *programs.Program, values: *u8, location: s64, rows: Rows) {
        uniform, element := programs.find_uniform(program, location);
        if !uniform || uniform.type.base != .FLOAT || uniform.type.rows != 4 || uniform.type.columns != 4 return;
        columns: [4] [4] float32;
        for * column, x: columns for * column.* it.* = xx rows[it_index][x];
        programs.write(program, values, uniform, element, 1, columns.data);
    }

    write_vector :: (program: *programs.Program, values: *u8, location: s64, numbers: [4] float32) {
        uniform, element := programs.find_uniform(program, location);
        if !uniform || uniform.type.base != .FLOAT || uniform.type.rows != 4 || uniform.type.columns != 1 return;
        copy := numbers;
        programs.write(program, values, uniform, element, 1, copy.data);
    }

    camera_matrices :: () -> view: Rows, projection: Rows {
        if frame.view.active {
            using frame.view;
            row :: (axis: Direction, sign := 1.0) -> Row #expand {
                return .[sign * axis.x, sign * axis.y, sign * axis.z, -sign * (axis.x * position.x + axis.y * position.y + axis.z * position.z)];
            }
            view := Row.[row(right), row(up), row(forward, -1), .[0, 0, 0, 1]];
            projection := Row.[.[scale_x, 0, 0, 0], .[0, -scale_y, 0, 0], .[0, 0, 0, 0], .[0, 0, -1, 0]];
            if orthographic {
                projection[2] = .[0, 0, -2 * scale_z, -(2 * near * scale_z + 1)];
                projection[3] = .[0, 0, 0, 1];
            } else {
                projection[2] = .[0, 0, 1 - 2 * scale_z, -2 * near * scale_z];
            }
            return view, projection;
        }
        view := IDENTITY;
        if frame.camera.active {
            using frame.camera;
            view[0] = .[x_axis[0], y_axis[0], 0, offset[0]];
            view[1] = .[x_axis[1], y_axis[1], 0, offset[1]];
        }
        return view, .[.[2.0 / frame.width, 0, 0, -1], .[0, -2.0 / frame.height, 0, 1], .[0, 0, -2, -1], .[0, 0, 0, 1]];
    }

    product :: (a: Rows, b: Rows) -> Rows {
        result: Rows;
        for y: 0..3 for x: 0..3 for part: 0..3 result[y][x] += a[y][part] * b[part][x];
        return result;
    }
}
