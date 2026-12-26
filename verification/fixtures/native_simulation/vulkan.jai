#import "Basic";
#load "native_probe.jai";
#load "counters.jai";
#load "upload.jai";

VkDevice :: *void;
VkDeviceMemory :: *void;
VkCommandBuffer :: *void;
VkBuffer :: *void;
VkDeviceSize :: u64;
VkMemoryMapFlags :: u32;

VkResult :: enum s32 {
    SUCCESS :: 0;
}

VkBufferCopy :: struct {
    size: VkDeviceSize;
}

vkMapMemory :: (device: VkDevice, memory: VkDeviceMemory, offset: VkDeviceSize, size: VkDeviceSize, flags: VkMemoryMapFlags,
                data: **void) -> VkResult {
    return .SUCCESS;
}

vkCmdCopyBuffer :: (commands: VkCommandBuffer, source: VkBuffer, target: VkBuffer, count: u32, regions: *VkBufferCopy) {
}

main :: () {
    upload();
    print("% maps, % copies, % bytes\n", native.work.maps, native.work.copies, native.work.copied_buffer_bytes);
}
