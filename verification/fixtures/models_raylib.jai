#import "Basic";
#import "File";
#import "Math";
#import "String";
#import "mrknlib";
Raylib :: #import "Extensions/Raylib";

SIZE :: 480;
PAPER :: Color.{40, 60, 90, 255};
CLOSE :: 0.00001;

require :: (condition: bool, format: string, args: ..Any) {
    if condition return;
    print("FAIL %\n", tprint(format, ..args));
    exit(1);
}

row :: (name: string, values: s64, different: s64, note: string) {
    print("  %", name);
    for name.count..29 print(" ");
    print("% values, % differ%\n", values, different, note);
}

compare_counts :: (name: string, ours: s64, theirs: s64) {
    row(name, 1, xx (ours != theirs), tprint(" (% and %)", ours, theirs));
}

compare_floats :: (name: string, ours: [] float32, theirs: *float32, count: s64) {
    if !theirs {
        row(name, ours.count, ours.count, ifx ours then " (raylib has none)" else "");
        return;
    }
    if ours.count != count {
        row(name, count, count, tprint(" (here are %)", ours.count));
        return;
    }
    different, largest := 0, 0.0;
    for ours {
        away := abs(it - theirs[it_index]);
        largest = max(largest, away);
        if !(away <= CLOSE) different += 1;
    }
    row(name, count, different, tprint(", largest difference %", formatFloat(largest, trailing_width = 7, zero_removal = .NO)));
}

compare_colors :: (ours: [] u8, theirs: *u8, vertices: s64) {
    different, invisible := 0, 0;
    for 0..vertices - 1 {
        mine := ifx ours then (cast(*Color) *ours[4 * it]).* else WHITE;
        other := ifx theirs then (cast(*Color) (theirs + 4 * it)).* else WHITE;
        if !other.a invisible += 1;
        if mine != other different += 1;
    }
    row("colors", vertices, different, ifx invisible then tprint(", % are invisible in raylib", invisible) else "");
}

compare_indices :: (ours: [] u32, theirs: *u16, count: s64) {
    different := 0;
    for ours if !theirs || it != theirs[it_index] different += 1;
    row("indices", ifx theirs then count else 0, ifx theirs && ours.count != count then count else different, "");
}

compare_weights :: (ours: Mesh, theirs: Raylib.Mesh) {
    count := 4 * theirs.vertexCount;
    compare_floats("bone weights", ours.bone_weights, theirs.boneWeights, count);
    if !theirs.boneIndices || ours.bone_indices.count != count || ours.bone_weights.count != count return;
    different := 0;
    for ours.bone_weights if it && ours.bone_indices[it_index] != theirs.boneIndices[it_index] different += 1;
    row("bone numbers", count, different, "");
}

compare_poses :: (name: string, ours: [] ModelAnimPose, theirs: [] *Raylib.Transform) {
    values, different := 0, 0;
    farthest, widest, stretched: float64;
    for pose, frame: ours for place, bone: pose {
        other := theirs[frame][bone];
        values += 1;
        away := length(place.translation - to_vector(other.translation));
        turned := degrees_between(place.rotation, (cast(*Quaternion) *other.rotation).*);
        size := length(place.scale - to_vector(other.scale));
        if !(away <= CLOSE && size <= CLOSE && turned <= 0.001) different += 1;
        farthest, widest, stretched = max(farthest, away), max(widest, turned), max(stretched, size);
    }
    digits :: (number: float64) -> string { return tprint("%", formatFloat(number, trailing_width = 6, zero_removal = .NO)); }
    row(name, values, different, tprint(", up to % away, % degrees, size %", digits(farthest), digits(widest), digits(stretched)));
}

degrees_between :: (a: Quaternion, b: Quaternion) -> float64 {
    apart, apart_from_opposite: float64;
    for a.component {
        apart += (cast(float64) it - b.component[it_index]) * (it - b.component[it_index]);
        apart_from_opposite += (cast(float64) it + b.component[it_index]) * (it + b.component[it_index]);
    }
    return 4 * asin(min(sqrt(min(apart, apart_from_opposite)) / 2, 1.0)) * 180 / PI;
}

to_vector :: (v: Raylib.Vector3) -> Vector3 { return .{v.x, v.y, v.z}; }

compare_meshes :: (ours: Model, theirs: Raylib.Model) {
    compare_counts("meshes", ours.meshes.count, theirs.meshCount);
    for mesh, i: ours.meshes {
        if i == theirs.meshCount break;
        other := theirs.meshes[i];
        count := cast(s64) other.vertexCount;
        print(" mesh %\n", i);
        compare_counts("vertices", mesh.vertex_count, count);
        compare_counts("triangles", mesh.triangle_count, other.triangleCount);
        compare_counts("material", ours.mesh_material[i], theirs.meshMaterial[i]);
        if mesh.vertex_count != count continue;
        compare_floats("positions", mesh.vertices, other.vertices, 3 * count);
        compare_floats("normals", mesh.normals, other.normals, 3 * count);
        texcoords := mesh.texcoords;
        if !texcoords && other.texcoords texcoords = NewArray(2 * count, float32,, temp);
        compare_floats("texture coordinates", texcoords, other.texcoords, 2 * count);
        compare_colors(mesh.colors, other.colors, count);
        compare_indices(mesh.indices, other.indices, 3 * other.triangleCount);
        compare_weights(mesh, other);
    }
}

compare_materials :: (ours: Model, theirs: Raylib.Model) {
    MAPS :: 11;
    compare_counts("materials", ours.materials.count, theirs.materialCount);
    colors, values, pictures: s64;
    for material, i: ours.materials {
        if i == theirs.materialCount break;
        for map, m: material.maps {
            if m == MAPS break;
            other := theirs.materials[i].maps[m];
            if map.color != (cast(*Color) *other.color).* colors += 1;
            if map.value != other.value values += 1;
            default := other.texture.id == Raylib.rlGetTextureIdDefault();
            if (map.texture.id != 0) == (other.texture.id != 0 && !default) {
                if map.texture.id compare_pictures(map.texture, other.texture);
            } else pictures += 1;
        }
    }
    row("material colors", MAPS * ours.materials.count, colors, "");
    row("material values", MAPS * ours.materials.count, values, "");
    row("material pictures", MAPS * ours.materials.count, pictures, "");
}

compare_pictures :: (ours: Texture2D, theirs: Raylib.Texture2D) {
    mine, error := load_image_from_texture(ours);
    require(!error, error);
    defer unload_image(mine);
    other := Raylib.LoadImageFromTexture(theirs);
    defer Raylib.UnloadImage(other);
    Raylib.ImageFormat(*other, xx Raylib.PIXELFORMAT_UNCOMPRESSED_R8G8B8A8);
    count, different := cast(s64) mine.width * mine.height, 0;
    if mine.width != other.width || mine.height != other.height different = count;
    else for 0..count - 1 if (cast(*Color) mine.data.data)[it] != (cast(*Color) other.data)[it] different += 1;
    row("pixels of a picture", count, different, "");
}

compare_bones :: (ours: Model, theirs: Raylib.Model) {
    bones := ours.skeleton.bones;
    compare_counts("bones", bones.count, theirs.skeleton.boneCount);
    if bones.count != theirs.skeleton.boneCount || !bones return;
    names, parents: s64;
    for bones {
        other := *theirs.skeleton.bones[it_index];
        if it.name != to_string(other.name.data) names += 1;
        if it.parent != other.parent parents += 1;
    }
    row("bone names", bones.count, names, "");
    row("bone parents", bones.count, parents, "");
    poses, others := ModelAnimPose.[ours.skeleton.bind_pose], (*Raylib.Transform).[theirs.skeleton.bindPose];
    compare_poses("bind pose", poses, others);
}

compare_animations :: (ours: [] ModelAnimation, theirs: *Raylib.ModelAnimation, count: s64) {
    compare_counts("animations", ours.count, count);
    for animation, i: ours {
        if i == count break;
        other := *theirs[i];
        name := to_string(other.name.data);
        print(" animation \"%\"%\n", animation.name, ifx name == animation.name then "" else tprint(" (\"%\" in raylib)", name));
        compare_counts("frames", animation.keyframe_poses.count, other.keyframeCount);
        compare_counts("moving bones", animation.bone_count, other.boneCount);
        if animation.keyframe_poses.count != other.keyframeCount || animation.bone_count != other.boneCount continue;
        poses: [] *Raylib.Transform = .{other.keyframeCount, xx other.keyframePoses};
        compare_poses("poses", animation.keyframe_poses, poses);
    }
}

draw_with_raylib :: (model: Raylib.Model, camera: Camera3D) -> Raylib.Image {
    target := Raylib.LoadRenderTexture(SIZE, SIZE);
    defer Raylib.UnloadRenderTexture(target);
    view: Raylib.Camera3D;
    view.position, view.target = .{camera.position.x, camera.position.y, camera.position.z}, .{camera.target.x, camera.target.y, camera.target.z};
    view.up, view.fovy = .{0, 1, 0}, camera.fovy;
    Raylib.BeginTextureMode(target);
    Raylib.ClearBackground(.{PAPER.r, PAPER.g, PAPER.b, PAPER.a});
    Raylib.BeginMode3D(view);
    Raylib.DrawModel(model, .{0, 0, 0}, 1, .{255, 255, 255, 255});
    Raylib.EndMode3D();
    Raylib.EndTextureMode();
    image := Raylib.LoadImageFromTexture(target.texture);
    Raylib.ImageFlipVertical(*image);
    return image;
}

draw_here :: (model: Model, camera: Camera3D) -> Image {
    target, error := load_render_texture(SIZE, SIZE);
    require(!error, error);
    defer unload_render_texture(target);
    begin_drawing();
    begin_texture_mode(target);
    clear_background(PAPER);
    begin_mode_3d(camera);
    ok:, error = draw_model(model, .{0, 0, 0}, 1);
    require(ok, error);
    end_mode_3d();
    end_texture_mode();
    ok, error = end_drawing();
    require(ok, error);
    image:, error = load_image_from_texture(target.texture);
    require(!error, error);
    return image;
}

show_invisible_vertices :: (model: Raylib.Model) -> bool {
    COLORS :: 3;
    found := false;
    for 0..model.meshCount - 1 {
        mesh := model.meshes[it];
        if !mesh.colors continue;
        colors: [] Color = .{mesh.vertexCount, xx mesh.colors};
        for * colors if !it.a {
            it.* = WHITE;
            found = true;
        }
        if found Raylib.UpdateMeshBuffer(mesh, COLORS, mesh.colors, xx (colors.count * size_of(Color)), 0);
    }
    return found;
}

draw_both :: (file: string, ours: Model, theirs: Raylib.Model, camera: Camera3D) {
    NOTICEABLE :: 2;
    reference, picture := draw_with_raylib(theirs, camera), draw_here(ours, camera);
    defer Raylib.UnloadImage(reference);
    defer unload_image(picture);
    drawn, different: s64;
    for 0..SIZE * SIZE - 1 {
        mine, other := *(cast(*Color) picture.data.data)[it], *(cast(*Color) reference.data)[it];
        mine.a, other.a = 255, 255;
        if mine.* != PAPER drawn += 1;
        if abs(cast(s64) mine.r - other.r) > NOTICEABLE || abs(cast(s64) mine.g - other.g) > NOTICEABLE || abs(cast(s64) mine.b - other.b) > NOTICEABLE different += 1;
    }
    row("drawn pixels", drawn, different, "");
    pair, error := gen_image_color(2 * SIZE, SIZE, BLACK);
    require(!error, error);
    defer unload_image(pair);
    image_draw_image(*pair, .{data = .{4 * SIZE * SIZE, xx reference.data}, width = SIZE, height = SIZE}, 0, 0);
    image_draw_image(*pair, picture, SIZE, 0);
    ok:, error = export_image(pair, file);
    require(ok, error);
}

camera_for :: (model: Model) -> Camera3D {
    box := get_model_bounding_box(model);
    center, size := (box.min + box.max) * 0.5, length(box.max - box.min);
    return .{position = center + Vector3.{0.55, 0.45, 1} * size, target = center, fovy = 45};
}

compare_file :: (folder: string, file: string) {
    print("%\n", path_filename(file));
    Raylib.ChangeDirectory(temp_c_string(path_strip_filename(file)));
    theirs := Raylib.LoadModel(temp_c_string(file));
    ours, error := load_model(file);
    require(!error, error);
    defer unload_model(ours);
    defer Raylib.UnloadModel(theirs);
    compare_meshes(ours, theirs);
    compare_materials(ours, theirs);
    compare_bones(ours, theirs);
    camera := camera_for(ours);
    name := path_basename(file);
    draw_both(tprint("%/%.png", folder, name), ours, theirs, camera);
    if show_invisible_vertices(theirs) {
        print(" with raylib's invisible vertices in white\n");
        draw_both(tprint("%/%-visible.png", folder, name), ours, theirs, camera);
    }

    if path_extension(file) == "vox" return;
    count: s32;
    others := Raylib.LoadModelAnimations(temp_c_string(file), *count);
    if !count return;
    animations: [] ModelAnimation;
    animations, error = load_model_animations(file);
    require(!error, error);
    defer unload_model_animations(animations);
    defer Raylib.UnloadModelAnimations(others, count);
    compare_animations(animations, others, count);
    frame := cast(float32) (animations[0].keyframe_poses.count / 3);
    Raylib.UpdateModelAnimation(theirs, others[0], frame);
    ok:, error = update_model_animation(ours, animations[0], frame);
    require(ok, error);
    draw_both(tprint("%/%-moved.png", folder, name), ours, theirs, camera);
}

main :: () {
    args := get_command_line_arguments();
    require(args.count > 2, "usage: models-raylib.exe OUTPUT_DIRECTORY MODEL...");
    Raylib.SetTraceLogLevel(xx Raylib.LOG_WARNING);
    Raylib.SetConfigFlags(xx Raylib.FLAG_WINDOW_HIDDEN);
    Raylib.InitWindow(SIZE, SIZE, "models in raylib");
    require(Raylib.IsWindowReady(), "raylib's hidden window did not open");
    set_config_flags(.WINDOW_HIDDEN);
    ok, error := init_window(SIZE, SIZE, "models in mrknlib");
    require(ok, error);
    folder := get_absolute_path(args[1]);
    for i: 2..args.count - 1 args[i] = get_absolute_path(args[i]);
    for i: 2..args.count - 1 compare_file(folder, args[i]);
    close_window();
    Raylib.CloseWindow();
}
