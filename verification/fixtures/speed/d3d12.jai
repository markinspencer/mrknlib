speed :: #import "speed_clock";
timer: *ID3D12QueryHeap;
results: *ID3D12Resource;
period: float64;
pending_time: bool;

begin_timer :: () {
    using renderer;
    if !speed.active return;
    if !timer {
        frequency: u64;
        desc := D3D12_QUERY_HEAP_DESC.{Type = .TIMESTAMP, Count = 2};
        iid := #run guid_from_text(ID3D12QueryHeap_UUID);
        if ID3D12CommandQueue_GetTimestampFrequency(queue, *frequency) < 0 ||
           ID3D12Device_CreateQueryHeap(device, *desc, *iid, xx *timer) < 0 {
            print("FAIL Direct3D timestamp queries\n");
            exit(1);
        }
        period = 1.0e9 / frequency;
        error: string;
        results, error = create_buffer(16, .READBACK);
        if error {
            print("FAIL %\n", error);
            exit(1);
        }
    }
    ahead := drawn_picture();
    move(ahead, .RENDER_TARGET);
    area := D3D12_RECT.{1, 1, xx (width - 1), xx (height - 1)};
    for 1..500 clear(ahead.view, .[xx (it % 255), 1, 2, 255], false, *area);
    move(ahead, .PRESENT);
    ID3D12GraphicsCommandList_EndQuery(commands, timer, .TIMESTAMP, 0);
}

end_timer :: () {
    if !speed.active return;
    ID3D12GraphicsCommandList_EndQuery(renderer.commands, timer, .TIMESTAMP, 1);
    ID3D12GraphicsCommandList_ResolveQueryData(renderer.commands, timer, .TIMESTAMP, 0, 2, results, 0);
    pending_time = true;
}

read_timer :: () {
    if !pending_time return;
    times: *u64;
    range := D3D12_RANGE.{End = 16};
    if ID3D12Resource_Map(results, 0, *range, xx *times) < 0 {
        print("FAIL Direct3D timestamp result\n");
        exit(1);
    }
    speed.record(cast(float64) (times[1] - times[0]) * period);
    empty: D3D12_RANGE;
    ID3D12Resource_Unmap(results, 0, *empty);
    pending_time = false;
}
