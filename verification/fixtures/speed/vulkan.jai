speed :: #import "speed_clock";
timer: VkQueryPool;
period: float64;
pending_time: bool;

begin_timer :: (framebuffer: VkFramebuffer) {
    using renderer;
    if !speed.active return;
    if !timer {
        properties: VkPhysicalDeviceProperties;
        vkGetPhysicalDeviceProperties(physical, *properties);
        period = properties.limits.timestampPeriod;
        info := VkQueryPoolCreateInfo.{sType = .QUERY_POOL_CREATE_INFO, queryType = .TIMESTAMP, queryCount = 2};
        if !properties.limits.timestampComputeAndGraphics || vkCreateQueryPool(device, *info, null, *timer) != .SUCCESS {
            print("FAIL Vulkan timestamp queries\n");
            exit(1);
        }
    }
    begin_pass(target.passes.clear, framebuffer, target.extent, .[0, 0, 0, 255]);
    for 1..2500 clear_clip(.{}, .[xx (it % 255), 1, 2, 255], true, false);
    end_pass();
    vkCmdPipelineBarrier(commands, .ALL_COMMANDS_BIT, .ALL_COMMANDS_BIT, 0, 0, null, 0, null, 0, null);
    vkCmdResetQueryPool(commands, timer, 0, 2);
    vkCmdWriteTimestamp(commands, .TOP_OF_PIPE_BIT, timer, 0);
}

end_timer :: () {
    if !speed.active return;
    vkCmdWriteTimestamp(renderer.commands, .BOTTOM_OF_PIPE_BIT, timer, 1);
    pending_time = true;
}

read_timer :: () {
    if !pending_time return;
    times: [2] u64;
    if vkGetQueryPoolResults(renderer.device, timer, 0, 2, size_of(times), times.data, 8, ._64_BIT) != .SUCCESS {
        print("FAIL Vulkan timestamp result\n");
        exit(1);
    }
    speed.record(cast(float64) (times[1] - times[0]) * period);
    pending_time = false;
}
