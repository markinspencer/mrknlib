DRIVER = "verification/fixtures/compare_startup.jai"
VULKAN = "modules/mrknlib/vulkan/module.jai"
D3D12 = "modules/mrknlib/d3d12/module.jai"

MAIN = "main :: () {\n"
FRAMES = "    for *sample, i: samples {\n"
FRAME = "        sample.* = scene_frame(scene, frame_background(marker), serialized = true);\n"
RELEASE = "    for scene.meshes release_scene_mesh(it);\n"


def late_upload(upload):
    return {DRIVER: [
        (FRAME, f"""        if number == 3 {{
            late, failure := {upload};
            check(late.id && !failure, failure);
        }}
""" + FRAME),
    ]}


CONTROLS = {
    "frame-2-delay": {DRIVER: [
        (MAIN, """Delayed_Scene :: struct {
    scene: Scene;
}

draw :: (delayed: Delayed_Scene) {
    spin_until(ticks() + in_ticks(1.5));
    draw(delayed.scene);
}

""" + MAIN),
        (FRAME, """        if number == 2 {
            sample.* = scene_frame(Delayed_Scene.{scene}, frame_background(marker), serialized = true);
        } else {
            sample.* = scene_frame(scene, frame_background(marker), serialized = true);
        }
"""),
    ]},
    "missing-mesh": {DRIVER: [
        (FRAMES, "    scene.meshes.count = 7;\n" + FRAMES),
        (RELEASE, "    scene.meshes.count = 8;\n" + RELEASE),
    ]},
    "repeated-mesh": {DRIVER: [
        (FRAMES, "    eighth := scene.meshes[7];\n    scene.meshes[7] = scene.meshes[0];\n" + FRAMES),
        (RELEASE, "    scene.meshes[7] = eighth;\n" + RELEASE),
    ]},
    "late-mesh": {DRIVER: [
        (FRAME, "        scene.meshes.count = ifx number == 1 then 7 else 8;\n" + FRAME),
    ]},
    "recurring-upload": {DRIVER: [
        (FRAME, """        if number > 1 {
            release_scene_mesh(scene.meshes[0]);
            scene.meshes[0] = create_scene_mesh(input);
        }
""" + FRAME),
    ]},
    "late-upload": late_upload("mrknlib.load_texture_from_image(.{data = source.pixels, width = 3, height = 2})"),
    "mapped-mesh": {D3D12: [("    counted_ID3D12Resource_Unmap(mesh.storage, 0, null);\n", "")]},
}
OWNER_CONTROLS = {
    **CONTROLS,
    "late-upload": late_upload("mrknlib.create_texture(3, 2, source.pixels)"),
    "mapped-mesh": {
        VULKAN: [("    counted_vkUnmapMemory(renderer.device, mesh.storage.memory);\n", "")],
        D3D12: [("            counted_ID3D12Resource_Unmap(storage, 0, null);\n", "")],
    },
}
