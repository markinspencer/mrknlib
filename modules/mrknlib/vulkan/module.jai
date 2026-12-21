present :: (window: *SDL.SDL_Window, width: s32, height: s32, rgba: [4] u8) -> bool, string {
    error: string;
    if renderer.device == null {
        error = initialize(window, .{cast(u32) width, cast(u32) height});
    }
    if !error error = draw(rgba);
    if error {
        shutdown();
        return false, error;
    }
    return true, "";
}

description :: () -> string {
    if renderer.device == null return "";
    properties: VkPhysicalDeviceProperties;
    vkGetPhysicalDeviceProperties(renderer.physical, *properties);
    return tprint("Vulkan % % %x%", to_string(properties.deviceName), renderer.format,
        renderer.extent.width, renderer.extent.height);
}

shutdown :: () {
    using renderer;
    if device != null {
        vkDeviceWaitIdle(device);
        vkDestroyCommandPool(device, pool, null);
        vkDestroyFence(device, finished, null);
        vkDestroySemaphore(device, acquired, null);
        for image: images {
            vkDestroyFramebuffer(device, image.framebuffer, null);
            vkDestroyImageView(device, image.view, null);
            vkDestroySemaphore(device, image.ready, null);
        }
        array_free(images);
        vkDestroyRenderPass(device, pass, null);
        vkDestroySwapchainKHR(device, swapchain, null);
        vkDestroyDevice(device, null);
    }
    if surface != null SDL.SDL_Vulkan_DestroySurface(xx instance, xx surface, null);
    if instance != null vkDestroyInstance(instance, null);
    renderer = .{};
}

#scope_file

#import "Basic";
#import "Vulkan";
SDL :: #import "Extensions/SDL3";

Image :: struct {
    view: VkImageView;
    framebuffer: VkFramebuffer;
    ready: VkSemaphore;
}

Renderer :: struct {
    instance: VkInstance;
    surface: VkSurfaceKHR;
    physical: VkPhysicalDevice;
    device: VkDevice;
    queue: VkQueue;
    swapchain: VkSwapchainKHR;
    format: VkFormat;
    extent: VkExtent2D;
    pass: VkRenderPass;
    images: [..] Image;
    pool: VkCommandPool;
    commands: VkCommandBuffer;
    acquired: VkSemaphore;
    finished: VkFence;
}

renderer: Renderer;

failure :: (operation: string, result: VkResult) -> string {
    return tprint("Vulkan % failed (%).", operation, result);
}

creation_failure :: (operation: string, result: VkResult, output: *$Handle) -> string {
    output.* = null;
    return failure(operation, result);
}

initialize :: (window: *SDL.SDL_Window, drawable: VkExtent2D) -> string {
    using renderer;
    info: VkInstanceCreateInfo = .{sType = .INSTANCE_CREATE_INFO};
    info.ppEnabledExtensionNames = SDL.SDL_Vulkan_GetInstanceExtensions(*info.enabledExtensionCount);
    if info.ppEnabledExtensionNames == null {
        return tprint("SDL Vulkan extension query failed (%).", to_string(SDL.SDL_GetError()));
    }

    result := vkCreateInstance(*info, null, *instance);
    if result != .SUCCESS return creation_failure("instance creation", result, *instance);

    if !SDL.SDL_Vulkan_CreateSurface(window, xx instance, null, xx *surface) {
        surface = null;
        return tprint("SDL Vulkan surface creation failed (%).", to_string(SDL.SDL_GetError()));
    }

    count: u32;
    result = vkEnumeratePhysicalDevices(instance, *count, null);
    if result != .SUCCESS return failure("device enumeration", result);
    devices := NewArray(count, VkPhysicalDevice, allocator = temp);
    result = vkEnumeratePhysicalDevices(instance, *count, devices.data);
    if result != .SUCCESS return failure("device enumeration", result);

    devices.count = count;
    reason := "Vulkan device selection failed. No devices were found.";
    for candidate: devices {
        support, error := query_device(candidate, surface);
        if error {
            reason = error;
            continue;
        }
        physical = candidate;
        format = support.format;
        caps := support.caps;
        extent = caps.currentExtent;
        if extent.width == 0xffffffff {
            extent.width = clamp(drawable.width, caps.minImageExtent.width, caps.maxImageExtent.width);
            extent.height = clamp(drawable.height, caps.minImageExtent.height, caps.maxImageExtent.height);
        }
        if !extent.width || !extent.height return "Vulkan surface has zero extent.";
        return create_device(support.family, caps);
    }
    return reason;
}

Surface_Support :: struct {
    family: u32;
    caps: VkSurfaceCapabilitiesKHR;
    format: VkFormat;
}

query_device :: (candidate: VkPhysicalDevice, surface: VkSurfaceKHR) -> Surface_Support, string {
    count: u32;
    result := vkEnumerateDeviceExtensionProperties(candidate, null, *count, null);
    if result != .SUCCESS return .{}, failure("device extension query", result);
    extensions := NewArray(count, VkExtensionProperties, allocator = temp);
    result = vkEnumerateDeviceExtensionProperties(candidate, null, *count, extensions.data);
    if result != .SUCCESS return .{}, failure("device extension query", result);
    extensions.count = count;
    supported := false;
    for extension: extensions {
        if to_string(extension.extensionName) == VK_KHR_SWAPCHAIN_EXTENSION_NAME supported = true;
    }
    if !supported return .{}, "Vulkan device does not support VK_KHR_swapchain.";

    vkGetPhysicalDeviceQueueFamilyProperties(candidate, *count, null);
    families := NewArray(count, VkQueueFamilyProperties, allocator = temp);
    vkGetPhysicalDeviceQueueFamilyProperties(candidate, *count, families.data);
    family_index := VK_QUEUE_FAMILY_IGNORED;
    for family, index: families {
        if !(family.queueFlags & .GRAPHICS_BIT) || !family.queueCount continue;
        presents: VkBool32;
        result = vkGetPhysicalDeviceSurfaceSupportKHR(candidate, xx index, surface, *presents);
        if result != .SUCCESS return .{}, failure("queue presentation support query", result);
        if presents {
            family_index = xx index;
            break;
        }
    }
    if family_index == VK_QUEUE_FAMILY_IGNORED return .{}, "Vulkan needs a graphics queue that can present to this window.";

    caps: VkSurfaceCapabilitiesKHR;
    result = vkGetPhysicalDeviceSurfaceCapabilitiesKHR(candidate, surface, *caps);
    if result != .SUCCESS return .{}, failure("surface capabilities query", result);
    if !(caps.supportedUsageFlags & .COLOR_ATTACHMENT_BIT) || !(caps.supportedCompositeAlpha & .OPAQUE_BIT_KHR) {
        return .{}, "Vulkan surface must support opaque color attachments.";
    }

    result = vkGetPhysicalDeviceSurfaceFormatsKHR(candidate, surface, *count, null);
    if result != .SUCCESS return .{}, failure("surface format query", result);
    formats := NewArray(count, VkSurfaceFormatKHR, allocator = temp);
    result = vkGetPhysicalDeviceSurfaceFormatsKHR(candidate, surface, *count, formats.data);
    if result != .SUCCESS return .{}, failure("surface format query", result);
    formats.count = count;
    for choice: formats {
        if choice.colorSpace != .COLOR_SPACE_SRGB_NONLINEAR_KHR continue;
        if choice.format == .UNDEFINED return .{family_index, caps, .B8G8R8A8_UNORM}, "";
        if choice.format == .B8G8R8A8_UNORM || choice.format == .R8G8B8A8_UNORM {
            return .{family_index, caps, choice.format}, "";
        }
    }
    return .{}, "Vulkan surface needs an 8-bit BGRA or RGBA UNORM format in the sRGB color space.";
}

create_device :: (family: u32, caps: VkSurfaceCapabilitiesKHR) -> string {
    using renderer;
    priority: float32 = 1;
    queue_info: VkDeviceQueueCreateInfo = .{
        sType = .DEVICE_QUEUE_CREATE_INFO, queueFamilyIndex = family, queueCount = 1, pQueuePriorities = *priority
    };
    extension := temp_c_string(VK_KHR_SWAPCHAIN_EXTENSION_NAME);
    device_info: VkDeviceCreateInfo = .{
        sType = .DEVICE_CREATE_INFO, queueCreateInfoCount = 1, pQueueCreateInfos = *queue_info,
        enabledExtensionCount = 1, ppEnabledExtensionNames = *extension
    };
    result := vkCreateDevice(physical, *device_info, null, *device);
    if result != .SUCCESS return creation_failure("device creation", result, *device);
    vkGetDeviceQueue(device, family, 0, *queue);

    pool_info: VkCommandPoolCreateInfo = .{
        sType = .COMMAND_POOL_CREATE_INFO, queueFamilyIndex = family, flags = .RESET_COMMAND_BUFFER_BIT
    };
    result = vkCreateCommandPool(device, *pool_info, null, *pool);
    if result != .SUCCESS return creation_failure("command pool creation", result, *pool);
    buffer_info: VkCommandBufferAllocateInfo = .{
        sType = .COMMAND_BUFFER_ALLOCATE_INFO, commandPool = pool, level = .PRIMARY, commandBufferCount = 1
    };
    result = vkAllocateCommandBuffers(device, *buffer_info, *commands);
    if result != .SUCCESS return failure("command buffer allocation", result);
    fence_info: VkFenceCreateInfo = .{sType = .FENCE_CREATE_INFO, flags = .SIGNALED_BIT};
    result = vkCreateFence(device, *fence_info, null, *finished);
    if result != .SUCCESS return creation_failure("frame fence creation", result, *finished);
    semaphore_info: VkSemaphoreCreateInfo = .{sType = .SEMAPHORE_CREATE_INFO};
    result = vkCreateSemaphore(device, *semaphore_info, null, *acquired);
    if result != .SUCCESS return creation_failure("acquire semaphore creation", result, *acquired);

    return create_swapchain(caps);
}

create_swapchain :: (caps: VkSurfaceCapabilitiesKHR) -> string {
    using renderer;
    desired := caps.minImageCount + 1;
    if caps.maxImageCount && desired > caps.maxImageCount desired = caps.maxImageCount;
    swap_info: VkSwapchainCreateInfoKHR = .{
        sType = .SWAPCHAIN_CREATE_INFO_KHR, surface = surface, minImageCount = desired,
        imageFormat = format, imageColorSpace = .COLOR_SPACE_SRGB_NONLINEAR_KHR,
        imageExtent = extent, imageArrayLayers = 1, imageUsage = .COLOR_ATTACHMENT_BIT,
        imageSharingMode = .EXCLUSIVE, preTransform = caps.currentTransform, compositeAlpha = .OPAQUE_BIT_KHR,
        presentMode = .FIFO_KHR, clipped = VK_TRUE
    };
    result := vkCreateSwapchainKHR(device, *swap_info, null, *swapchain);
    if result != .SUCCESS return creation_failure("swapchain creation", result, *swapchain);

    attachment: VkAttachmentDescription = .{
        format = format, samples = ._1_BIT, loadOp = .CLEAR, storeOp = .STORE,
        stencilLoadOp = .DONT_CARE, stencilStoreOp = .DONT_CARE,
        initialLayout = .UNDEFINED, finalLayout = .PRESENT_SRC_KHR
    };
    reference: VkAttachmentReference = .{attachment = 0, layout = .COLOR_ATTACHMENT_OPTIMAL};
    subpass: VkSubpassDescription = .{
        pipelineBindPoint = .GRAPHICS, colorAttachmentCount = 1, pColorAttachments = *reference
    };
    dependency: VkSubpassDependency = .{
        srcSubpass = VK_SUBPASS_EXTERNAL, dstSubpass = 0, srcStageMask = .COLOR_ATTACHMENT_OUTPUT_BIT,
        dstStageMask = .COLOR_ATTACHMENT_OUTPUT_BIT, dstAccessMask = .COLOR_ATTACHMENT_WRITE_BIT
    };
    pass_info: VkRenderPassCreateInfo = .{
        sType = .RENDER_PASS_CREATE_INFO, attachmentCount = 1, pAttachments = *attachment,
        subpassCount = 1, pSubpasses = *subpass, dependencyCount = 1, pDependencies = *dependency
    };
    result = vkCreateRenderPass(device, *pass_info, null, *pass);
    if result != .SUCCESS return creation_failure("render pass creation", result, *pass);

    count: u32;
    result = vkGetSwapchainImagesKHR(device, swapchain, *count, null);
    if result != .SUCCESS return failure("swapchain image count", result);
    handles := NewArray(count, VkImage, allocator = temp);
    result = vkGetSwapchainImagesKHR(device, swapchain, *count, handles.data);
    if result != .SUCCESS return failure("swapchain image enumeration", result);
    images.allocator = context.default_allocator;
    array_resize(*images, count);
    for *image, i: images {
        view_info: VkImageViewCreateInfo = .{
            sType = .IMAGE_VIEW_CREATE_INFO, image = handles[i], viewType = ._2D, format = format,
            subresourceRange = .{aspectMask = .COLOR_BIT, levelCount = 1, layerCount = 1}
        };
        result = vkCreateImageView(device, *view_info, null, *image.view);
        if result != .SUCCESS return creation_failure("image view creation", result, *image.view);

        frame_info: VkFramebufferCreateInfo = .{
            sType = .FRAMEBUFFER_CREATE_INFO, renderPass = pass, attachmentCount = 1, pAttachments = *image.view,
            width = extent.width, height = extent.height, layers = 1
        };
        result = vkCreateFramebuffer(device, *frame_info, null, *image.framebuffer);
        if result != .SUCCESS return creation_failure("framebuffer creation", result, *image.framebuffer);

        semaphore_info: VkSemaphoreCreateInfo = .{sType = .SEMAPHORE_CREATE_INFO};
        result = vkCreateSemaphore(device, *semaphore_info, null, *image.ready);
        if result != .SUCCESS return creation_failure("present semaphore creation", result, *image.ready);
    }
    return "";
}

draw :: (rgba: [4] u8) -> string {
    using renderer;
    result := vkWaitForFences(device, 1, *finished, VK_TRUE, 0xffffffffffffffff);
    if result != .SUCCESS return failure("frame fence wait", result);
    index: u32;
    result = vkAcquireNextImageKHR(device, swapchain, 0xffffffffffffffff, acquired, null, *index);
    if result != .SUCCESS && result != .SUBOPTIMAL_KHR return failure("image acquisition", result);
    image := *images[index];

    result = vkResetCommandBuffer(commands, 0);
    if result != .SUCCESS return failure("command buffer reset", result);
    begin: VkCommandBufferBeginInfo = .{sType = .COMMAND_BUFFER_BEGIN_INFO, flags = .ONE_TIME_SUBMIT_BIT};
    result = vkBeginCommandBuffer(commands, *begin);
    if result != .SUCCESS return failure("begin recording", result);

    clear: VkClearValue;
    for channel, i: rgba clear.color._float32[i] = cast(float32) channel / 255.0;
    render: VkRenderPassBeginInfo = .{
        sType = .RENDER_PASS_BEGIN_INFO, renderPass = pass, framebuffer = image.framebuffer,
        renderArea = .{extent = extent}, clearValueCount = 1, pClearValues = *clear
    };
    vkCmdBeginRenderPass(commands, *render, .INLINE);
    vkCmdEndRenderPass(commands);
    result = vkEndCommandBuffer(commands);
    if result != .SUCCESS return failure("end recording", result);

    wait_stage: VkPipelineStageFlags = .COLOR_ATTACHMENT_OUTPUT_BIT;
    submit: VkSubmitInfo = .{
        sType = .SUBMIT_INFO, waitSemaphoreCount = 1, pWaitSemaphores = *acquired, pWaitDstStageMask = *wait_stage,
        commandBufferCount = 1, pCommandBuffers = *commands, signalSemaphoreCount = 1, pSignalSemaphores = *image.ready
    };
    result = vkResetFences(device, 1, *finished);
    if result != .SUCCESS return failure("frame fence reset", result);
    result = vkQueueSubmit(queue, 1, *submit, finished);
    if result != .SUCCESS return failure("queue submission", result);

    presentation: VkPresentInfoKHR = .{
        sType = .PRESENT_INFO_KHR, waitSemaphoreCount = 1, pWaitSemaphores = *image.ready,
        swapchainCount = 1, pSwapchains = *swapchain, pImageIndices = *index
    };
    result = vkQueuePresentKHR(queue, *presentation);
    if result != .SUCCESS && result != .SUBOPTIMAL_KHR return failure("presentation", result);
    return "";
}
