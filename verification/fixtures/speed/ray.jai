#import "ReleaseRaylib";

motion: *ModelAnimation;
animations: s32;

checks :: (tint: Color, side: s32 = 16, cell: s32 = 4) -> Texture2D {
    image := GenImageChecked(side, side, cell, cell, tint, INK);
    defer UnloadImage(image);
    texture := LoadTextureFromImage(image);
    require(IsTextureValid(texture), "texture");
    return texture;
}

rotate_x :: (angle: float32) -> Matrix {
    Math :: #import "Math";
    c, s := Math.cos(angle), Math.sin(angle);
    return .{m0 = 1, m5 = c, m6 = s, m9 = -s, m10 = c, m15 = 1};
}

shader :: (vertex: string, fragment: string) -> Shader {
    result := LoadShaderFromMemory(temp_c_string(vertex), temp_c_string(fragment));
    require(IsShaderValid(result) && result.id != rlGetShaderIdDefault(), "compile shader");
    return result;
}

prepare_models :: () {
    target = LoadRenderTexture(WIDTH, HEIGHT);
    require(IsRenderTextureValid(target), "target");
    cube = LoadModelFromMesh(GenMeshCube(2, 2, 2));
    require(IsModelValid(cube) && cube.meshes[0].triangleCount == 12, "cube");
    instances = LoadMaterialDefault();
    instances.shader = shader(INSTANCE_VERTEX, INSTANCE_FRAGMENT);
    location := GetShaderLocationAttrib(instances.shader, "instanceTransform");
    require(location >= 0, "instanceTransform");
    instances.shader.locs[SHADER_LOC_VERTEX_INSTANCETRANSFORM] = location;
    lamp = LoadModelFromMesh(GenMeshCube(14, 14, 14));
    require(IsModelValid(lamp), "lit model");
    lamp.transform = rotate_x(TILT);
    lamp.materials[0].shader = shader(LIT_VERTEX, LIT_FRAGMENT);
    motion = LoadModelAnimations(MOTION, *animations);
    require(motion != null && animations > 0, "motion");
    for * actors {
        it.* = LoadModel(ACTOR);
        require(IsModelValid(it.*) && IsModelAnimationValid(it.*, motion[0]), "actor");
        it.transform = rotate_x(-90 * DEG2RAD);
    }
}

release_models :: () {
    for textures UnloadTexture(it);
    UnloadTexture(sheet);
    UnloadRenderTexture(target);
    UnloadMaterial(instances);
    UnloadShader(lamp.materials[0].shader);
    UnloadModel(cube);
    UnloadModel(lamp);
    for actors UnloadModel(it);
    UnloadModelAnimations(motion, animations);
}

open_window :: () {
    SetTraceLogLevel(xx LOG_WARNING);
    InitWindow(WIDTH, HEIGHT, TITLE);
    if GetRenderWidth() != WIDTH || GetRenderHeight() != HEIGHT SetWindowSize(WIDTH, HEIGHT);
    require(IsWindowReady() && rlGetVersion() == RL_OPENGL_33 && !IsWindowState(FLAG_VSYNC_HINT), "OpenGL 3.3 without vsync");
}

close_window :: SpeedCloseWindow;

check_window :: () {
    get_error: () -> u32 #c_call = xx rlGetProcAddress("glGetError");
    require(get_error && get_error() == 0, "OpenGL error");
    require(!WindowShouldClose() && GetRenderWidth() == WIDTH && GetRenderHeight() == HEIGHT, "window changed");
}

picture :: (path: string) {
    rlDrawRenderBatchActive();
    image := LoadImageFromScreen();
    defer UnloadImage(image);
    require(image.width == WIDTH && image.height == HEIGHT, tprint("image % x %", image.width, image.height));
    require(image.data != null && File.write_entire_file(path, image.data, WIDTH * HEIGHT * 4), path);
    EndDrawing();
}

GL_TIME_ELAPSED :: 0x88BF;
GL_QUERY_RESULT :: 0x8866;
queries: [SAMPLES + 1] u32;
finish: () #c_call;
flush: () #c_call;
memory_barrier: (bits: u32) #c_call;

begin_gpu_frame :: (index: int) {
    finish();
    begin_query(GL_TIME_ELAPSED, queries[SAMPLES]);
    for 1..2500 DrawRectangle(0, 0, WIDTH, HEIGHT, .{1, 2, 3, 100});
    rlDrawRenderBatchActive();
    end_query(GL_TIME_ELAPSED);
    GL_ALL_BARRIER_BITS :: 0xffffffff;
    memory_barrier(GL_ALL_BARRIER_BITS);
    flush();
    begin_query(GL_TIME_ELAPSED, queries[index]);
}

end_gpu_frame :: () {
    rlDrawRenderBatchActive();
    end_query(GL_TIME_ELAPSED);
    flush();
    GL_QUERY_RESULT_AVAILABLE :: 0x8867;
    done: u64;
    read_query(queries[SAMPLES], GL_QUERY_RESULT_AVAILABLE, *done);
    require(!done, "OpenGL queue drained before the frame was submitted");
}

generate: (n: s32, ids: *u32) #c_call;
begin_query: (kind: u32, id: u32) #c_call;
end_query: (kind: u32) #c_call;
read_query: (id: u32, what: u32, result: *u64) #c_call;
delete_queries: (n: s32, ids: *u32) #c_call;

start_queries :: () {
    finish = xx rlGetProcAddress("glFinish");
    flush = xx rlGetProcAddress("glFlush");
    memory_barrier = xx rlGetProcAddress("glMemoryBarrier");
    require(finish && flush && memory_barrier, "OpenGL queue control requires glMemoryBarrier");
    generate = xx rlGetProcAddress("glGenQueries");
    begin_query = xx rlGetProcAddress("glBeginQuery");
    end_query = xx rlGetProcAddress("glEndQuery");
    read_query = xx rlGetProcAddress("glGetQueryObjectui64v");
    delete_queries = xx rlGetProcAddress("glDeleteQueries");
    require(generate && begin_query && end_query && read_query && delete_queries, "OpenGL timer queries");
    query_info: (target: u32, parameter: u32, bits: *s32) #c_call = xx rlGetProcAddress("glGetQueryiv");
    bits: s32;
    require(query_info != null, "OpenGL query size");
    GL_QUERY_COUNTER_BITS :: 0x8864;
    query_info(GL_TIME_ELAPSED, GL_QUERY_COUNTER_BITS, *bits);
    require(bits > 0, "OpenGL timer disabled");
    generate(queries.count, queries.data);
}
