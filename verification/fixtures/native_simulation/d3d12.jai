#import "Basic";
#load "native_probe.jai";
#load "counters.jai";
#load "upload.jai";

ID3D12Resource :: struct {
    handle: u64;
}

ID3D12GraphicsCommandList :: struct {
    handle: u64;
}

D3D12_RANGE :: struct {
    begin, end: u64;
}

ID3D12Resource_Map :: (resource: *ID3D12Resource, part: u32, range: *D3D12_RANGE, data: **void) -> s32 {
    return 0;
}

ID3D12GraphicsCommandList_CopyBufferRegion :: (commands: *ID3D12GraphicsCommandList, target: *ID3D12Resource, target_offset: u64,
                                               source: *ID3D12Resource, source_offset: u64, bytes: u64) {
}

main :: () {
    upload();
    print("% maps, % copies, % bytes\n", native.work.maps, native.work.copies, native.work.copied_buffer_bytes);
}
