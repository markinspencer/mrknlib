#scope_module

Mesh_Samplers :: struct {
    layout: VkDescriptorSetLayout;
    pool: VkDescriptorPool;
    samplers: [2] VkSampler;
    sets: [2] VkDescriptorSet;
}

prepare_mesh_samplers :: (device: VkDevice, output: *Mesh_Samplers) -> string {
    if output.pool return "";
    pending: Mesh_Samplers;
    committed := false;
    defer if !committed destroy_mesh_samplers(device, *pending);

    binding: VkDescriptorSetLayoutBinding = .{descriptorType = .SAMPLER, descriptorCount = 1, stageFlags = .FRAGMENT_BIT};
    layout_info: VkDescriptorSetLayoutCreateInfo = .{
        sType = .DESCRIPTOR_SET_LAYOUT_CREATE_INFO, bindingCount = 1, pBindings = *binding
    };
    layout: VkDescriptorSetLayout;
    result := vkCreateDescriptorSetLayout(device, *layout_info, null, *layout);
    if result != .SUCCESS return failure("mesh sampler layout creation", result);
    pending.layout = layout;

    sampler_info: VkSamplerCreateInfo = .{
        sType = .SAMPLER_CREATE_INFO, magFilter = .LINEAR, minFilter = .LINEAR, mipmapMode = .NEAREST,
        addressModeU = .CLAMP_TO_EDGE, addressModeV = .CLAMP_TO_EDGE, addressModeW = .CLAMP_TO_EDGE
    };
    for *handle, index: pending.samplers {
        if index == 1 {
            sampler_info.mipmapMode = .LINEAR;
            sampler_info.maxLod = VK_LOD_CLAMP_NONE;
        }
        sampler: VkSampler;
        result = vkCreateSampler(device, *sampler_info, null, *sampler);
        if result != .SUCCESS return failure("mesh sampler creation", result);
        handle.* = sampler;
    }

    size: VkDescriptorPoolSize = .{type = .SAMPLER, descriptorCount = pending.sets.count};
    pool_info: VkDescriptorPoolCreateInfo = .{
        sType = .DESCRIPTOR_POOL_CREATE_INFO, maxSets = pending.sets.count, poolSizeCount = 1, pPoolSizes = *size
    };
    pool: VkDescriptorPool;
    result = vkCreateDescriptorPool(device, *pool_info, null, *pool);
    if result != .SUCCESS return failure("mesh sampler pool creation", result);
    pending.pool = pool;
    layouts := VkDescriptorSetLayout.[layout, layout];
    allocation: VkDescriptorSetAllocateInfo = .{
        sType = .DESCRIPTOR_SET_ALLOCATE_INFO, descriptorPool = pool,
        descriptorSetCount = layouts.count, pSetLayouts = layouts.data
    };
    result = vkAllocateDescriptorSets(device, *allocation, pending.sets.data);
    if result != .SUCCESS return failure("mesh sampler descriptor allocation", result);
    for set, index: pending.sets {
        image: VkDescriptorImageInfo = .{sampler = pending.samplers[index]};
        descriptor: VkWriteDescriptorSet = .{
            sType = .WRITE_DESCRIPTOR_SET, dstSet = set, descriptorCount = 1,
            descriptorType = .SAMPLER, pImageInfo = *image
        };
        vkUpdateDescriptorSets(device, 1, *descriptor, 0, null);
    }
    output.* = pending;
    committed = true;
    return "";
}

destroy_mesh_samplers :: (device: VkDevice, samplers: *Mesh_Samplers) {
    vkDestroyDescriptorPool(device, samplers.pool, null);
    for sampler: samplers.samplers vkDestroySampler(device, sampler, null);
    vkDestroyDescriptorSetLayout(device, samplers.layout, null);
    samplers.* = .{};
}

#scope_file

#import "Basic";
#import "Vulkan";
