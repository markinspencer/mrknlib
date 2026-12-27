#scope_module

Mesh_Samplers :: struct {
    layout: VkDescriptorSetLayout;
    pool: VkDescriptorPool;
    samplers: [MESH_SAMPLERS] VkSampler;
    sets: [MESH_SAMPLERS] VkDescriptorSet;
}

mesh_sampler_index :: (sampling: Sampling) -> s64 {
    return (cast(s64) sampling.filter * WRAPS + cast(s64) sampling.wrap) * 2 + ifx sampling.smaller_levels then 1 else 0;
}

prepare_mesh_sampler :: (device: VkDevice, output: *Mesh_Samplers, sampling: Sampling, strongest_anisotropy: float32) -> error: string {
    if !output.layout {
        binding: VkDescriptorSetLayoutBinding = .{descriptorType = .SAMPLER, descriptorCount = 1, stageFlags = .FRAGMENT_BIT};
        info: VkDescriptorSetLayoutCreateInfo = .{
            sType = .DESCRIPTOR_SET_LAYOUT_CREATE_INFO, bindingCount = 1, pBindings = *binding
        };
        result := vkCreateDescriptorSetLayout(device, *info, null, *output.layout);
        if result != .SUCCESS return creation_failure("mesh sampler layout creation", result, *output.layout);
    }
    if !output.pool {
        size: VkDescriptorPoolSize = .{type = .SAMPLER, descriptorCount = MESH_SAMPLERS};
        info: VkDescriptorPoolCreateInfo = .{
            sType = .DESCRIPTOR_POOL_CREATE_INFO, maxSets = MESH_SAMPLERS, poolSizeCount = 1, pPoolSizes = *size
        };
        result := vkCreateDescriptorPool(device, *info, null, *output.pool);
        if result != .SUCCESS return creation_failure("mesh sampler pool creation", result, *output.pool);
    }

    index := mesh_sampler_index(sampling);
    if !output.samplers[index] {
        info := sampler_info(sampling, strongest_anisotropy);
        result := vkCreateSampler(device, *info, null, *output.samplers[index]);
        if result != .SUCCESS return creation_failure("mesh sampler creation", result, *output.samplers[index]);
    }
    if output.sets[index] return "";
    allocation: VkDescriptorSetAllocateInfo = .{
        sType = .DESCRIPTOR_SET_ALLOCATE_INFO, descriptorPool = output.pool, descriptorSetCount = 1, pSetLayouts = *output.layout
    };
    result := vkAllocateDescriptorSets(device, *allocation, *output.sets[index]);
    if result != .SUCCESS return creation_failure("mesh sampler descriptor allocation", result, *output.sets[index]);
    image: VkDescriptorImageInfo = .{sampler = output.samplers[index]};
    descriptor: VkWriteDescriptorSet = .{
        sType = .WRITE_DESCRIPTOR_SET, dstSet = output.sets[index], descriptorCount = 1,
        descriptorType = .SAMPLER, pImageInfo = *image
    };
    vkUpdateDescriptorSets(device, 1, *descriptor, 0, null);
    return "";
}

destroy_mesh_samplers :: (device: VkDevice, samplers: *Mesh_Samplers) {
    vkDestroyDescriptorPool(device, samplers.pool, null);
    for sampler: samplers.samplers vkDestroySampler(device, sampler, null);
    vkDestroyDescriptorSetLayout(device, samplers.layout, null);
    samplers.* = .{};
}

#scope_file

FILTERS :: 6;
WRAPS :: 4;
MESH_SAMPLERS :: FILTERS * WRAPS * 2;

sampler_info :: (sampling: Sampling, strongest_anisotropy: float32) -> VkSamplerCreateInfo {
    texels: VkFilter = ifx sampling.filter == .POINT then .NEAREST else .LINEAR;
    info: VkSamplerCreateInfo = .{
        sType = .SAMPLER_CREATE_INFO, magFilter = texels, minFilter = texels,
        mipmapMode = ifx sampling.filter < .TRILINEAR then .NEAREST else .LINEAR,
        maxLod = ifx sampling.smaller_levels then VK_LOD_CLAMP_NONE else 0
    };
    outside: VkSamplerAddressMode = .CLAMP_TO_EDGE;
    if sampling.wrap == {
        case .REPEAT;        outside = .REPEAT;
        case .MIRROR_REPEAT; outside = .MIRRORED_REPEAT;
    }
    info.addressModeU = outside;
    info.addressModeV = outside;
    info.addressModeW = outside;
    if sampling.filter >= .ANISOTROPIC_4X {
        wanted := cast(float32) (4 << (cast(s32) sampling.filter - cast(s32) TextureFilter.ANISOTROPIC_4X));
        info.maxAnisotropy = min(wanted, strongest_anisotropy);
        info.anisotropyEnable = ifx info.maxAnisotropy > 1 then VK_TRUE else VK_FALSE;
    }
    return info;
}

#import "Basic";
#import "Vulkan";
