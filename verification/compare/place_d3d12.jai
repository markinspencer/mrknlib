place_mesh :: (upload: *ID3D12Resource, bytes: u64) -> *ID3D12Resource, string {
    desc: D3D12_RESOURCE_DESC = .{
        Dimension = .BUFFER, Width = bytes, Height = 1, DepthOrArraySize = 1, MipLevels = 1,
        SampleDesc = .{Count = 1}, Layout = .ROW_MAJOR
    };
    placed, error := create_resource(.DEFAULT, *desc, .COMMON);
    if !error error = copy_mesh(upload, placed, bytes);
    if error {
        release(placed);
        return upload, error;
    }
    release(upload);
    return placed, "";
}

copy_mesh :: (source: *ID3D12Resource, target: *ID3D12Resource, bytes: u64) -> string {
    error := reset_commands();
    if error return error;
    ID3D12GraphicsCommandList_CopyBufferRegion(renderer.commands, target, 0, source, 0, bytes);
    error = submit_commands();
    if error return error;
    error = signal_frame();
    if error return error;
    return wait_for_frame();
}
