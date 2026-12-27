ModelAnimation :: struct {
    name: string;
    bone_count: s64;
    keyframe_poses: [] ModelAnimPose;
    id: u64;
}

unload_model_animations :: (animations: [] ModelAnimation) -> bool, string {
    id := ownership.owner_of(animations.data);
    if ownership.items_of(id) == animations.count && ownership.release(id, .ANIMATIONS) return true, "";
    return false, "Provide the whole list from load_model_animations(). This one was never loaded or is already unloaded.";
}

#scope_module

adopt_animations :: (animations: [] ModelAnimation) -> error: string {
    if !animations.count return "This file has no animations.";
    id := renderer_types.take_ids();
    ownership.own(id, .ANIMATIONS, animations.count);
    ownership.keep(id, animations.data);
    for * animations {
        it.id = id;
        ownership.keep(id, it.name.data);
        ownership.keep(id, it.keyframe_poses.data);
        for pose: it.keyframe_poses ownership.keep(id, pose.data);
    }
    return "";
}

#scope_file

ownership :: #import "mrknlib/ownership";
renderer_types :: #import "mrknlib/renderer_types";
