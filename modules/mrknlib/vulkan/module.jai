present :: (window: *SDL.SDL_Window, width: s32, height: s32, rgba: [4] u8) -> bool, string {
    if renderer.retiring {
        reason := shutdown();
        if reason return false, reason;
    }
    drawable: VkExtent2D = .{cast(u32) width, cast(u32) height};
    error: string;
    presented: bool;
    for 0..1 {
        error = prepare_frame(window, drawable);
        if error || renderer.target.swapchain == null break;
        presented, error = draw(rgba);
        if presented || error break;
    }
    if error {
        reason := shutdown();
        if reason error = tprint("% %", error, reason);
    }
    return presented, error;
}

description :: () -> string {
    using renderer.target;
    if swapchain == null return "";
    properties: VkPhysicalDeviceProperties;
    vkGetPhysicalDeviceProperties(renderer.physical, *properties);
    return tprint("Vulkan % % %x%", to_string(properties.deviceName), format, extent.width, extent.height);
}

shutdown :: () -> string {
    using renderer;
    if device != null {
        result := wait_for_frame();
        if result != .SUCCESS && result != .ERROR_DEVICE_LOST {
            retiring = true;
            return tprint("Vulkan shutdown deferred (%). Retry drawing or close_window().", result);
        }
        vkDestroyCommandPool(device, pool, null);
        vkDestroyFence(device, acquisition, null);
        vkDestroyFence(device, finished, null);
        vkDestroyFence(device, presented, null);
        vkDestroySemaphore(device, acquired, null);
        vkDestroySemaphore(device, ready, null);
        destroy_swapchain();
        vkDestroyDevice(device, null);
    }
    if surface != null SDL.SDL_Vulkan_DestroySurface(xx instance, xx surface, null);
    if instance != null vkDestroyInstance(instance, null);
    renderer = .{};
    return "";
}

#scope_file

#import "Basic";
#import "Vulkan";
SDL :: #import "Extensions/SDL3";

Image :: struct {
    view: VkImageView;
    framebuffer: VkFramebuffer;
}

Swapchain :: struct {
    swapchain: VkSwapchainKHR;
    format: VkFormat;
    extent: VkExtent2D;
    pass: VkRenderPass;
    images: [..] Image;
    refresh: bool;
}

Renderer :: struct {
    instance: VkInstance;
    surface: VkSurfaceKHR;
    physical: VkPhysicalDevice;
    device: VkDevice;
    queue: VkQueue;
    target: Swapchain;
    pool: VkCommandPool;
    commands: VkCommandBuffer;
    acquired, ready: VkSemaphore;
    acquisition, finished, presented: VkFence;
    pending: [3] VkFence;
    pending_count: u32;
    retiring: bool;
}

renderer: Renderer;

track_fence :: (fence: VkFence) {
    using renderer;
    pending[pending_count] = fence;
    pending_count += 1;
}

wait_for_frame :: () -> VkResult {
    using renderer;
    if pending_count == 0 return .SUCCESS;
    result := vkWaitForFences(device, pending_count, pending.data, VK_TRUE, 0xffffffffffffffff);
    if result == .SUCCESS || result == .ERROR_DEVICE_LOST return result;
    for i: 0..pending_count-1 {
        status := vkGetFenceStatus(device, pending[i]);
        if status == .ERROR_DEVICE_LOST return status;
        if status != .SUCCESS return result;
    }
    return .SUCCESS;
}

destroy_swapchain :: () {
    using renderer;
    for image: target.images {
        vkDestroyFramebuffer(device, image.framebuffer, null);
        vkDestroyImageView(device, image.view, null);
    }
    array_free(target.images);
    vkDestroyRenderPass(device, target.pass, null);
    vkDestroySwapchainKHR(device, target.swapchain, null);
    target = .{};
}

prepare_frame :: (window: *SDL.SDL_Window, drawable: VkExtent2D) -> string {
    using renderer;
    if device == null return initialize(window, drawable);
    if pending_count {
        result := wait_for_frame();
        if result != .SUCCESS return failure("frame fence wait", result);
        result = vkResetFences(device, pending_count, pending.data);
        pending_count = 0;
        if result != .SUCCESS return failure("frame fence reset", result);
    }
    if target.swapchain != null && !target.refresh &&
        target.extent.width == drawable.width && target.extent.height == drawable.height return "";

    support, error := query_surface(physical, surface);
    if error return error;
    destroy_swapchain();
    return create_swapchain(support, drawable);
}

failure :: (operation: string, result: VkResult) -> string {
    return tprint("Vulkan % failed (%).", operation, result);
}

creation_failure :: (operation: string, result: VkResult, output: *$Handle) -> string {
    output.* = null;
    return failure(operation, result);
}

has_extension :: (extensions: [] VkExtensionProperties, name: string) -> bool {
    for extension: extensions if to_string(extension.extensionName) == name return true;
    return false;
}

Surface_Maintenance :: struct {
    khr, ext: bool;
}

create_instance :: () -> Surface_Maintenance, string {
    count: u32;
    result := vkEnumerateInstanceExtensionProperties(null, *count, null);
    if result != .SUCCESS return .{}, failure("instance extension query", result);
    extensions := NewArray(count, VkExtensionProperties, allocator = temp);
    result = vkEnumerateInstanceExtensionProperties(null, *count, extensions.data);
    if result != .SUCCESS return .{}, failure("instance extension query", result);
    extensions.count = count;
    maintenance: Surface_Maintenance;
    maintenance.khr = has_extension(extensions, VK_KHR_SURFACE_MAINTENANCE_1_EXTENSION_NAME);
    maintenance.ext = has_extension(extensions, VK_EXT_SURFACE_MAINTENANCE_1_EXTENSION_NAME);
    if !has_extension(extensions, VK_KHR_GET_SURFACE_CAPABILITIES_2_EXTENSION_NAME) ||
        (!maintenance.khr && !maintenance.ext) {
        return .{}, "Vulkan needs VK_KHR_get_surface_capabilities2 and either VK_KHR_surface_maintenance1 or VK_EXT_surface_maintenance1.";
    }

    sdl_names := SDL.SDL_Vulkan_GetInstanceExtensions(*count);
    if sdl_names == null {
        return .{}, tprint("SDL Vulkan extension query failed (%).", to_string(SDL.SDL_GetError()));
    }
    names: [..] *u8;
    names.allocator = temp;
    for i: 0..cast(s64) count - 1 array_add(*names, sdl_names[i]);
    array_add(*names, temp_c_string(VK_KHR_GET_SURFACE_CAPABILITIES_2_EXTENSION_NAME));
    if maintenance.khr array_add(*names, temp_c_string(VK_KHR_SURFACE_MAINTENANCE_1_EXTENSION_NAME));
    if maintenance.ext array_add(*names, temp_c_string(VK_EXT_SURFACE_MAINTENANCE_1_EXTENSION_NAME));

    app: VkApplicationInfo = .{sType = .APPLICATION_INFO, apiVersion = VK_API_VERSION_1_1};
    info: VkInstanceCreateInfo = .{
        sType = .INSTANCE_CREATE_INFO, pApplicationInfo = *app,
        enabledExtensionCount = xx names.count, ppEnabledExtensionNames = names.data
    };
    result = vkCreateInstance(*info, null, *renderer.instance);
    if result != .SUCCESS return .{}, creation_failure("instance creation", result, *renderer.instance);
    return maintenance, "";
}

initialize :: (window: *SDL.SDL_Window, drawable: VkExtent2D) -> string {
    using renderer;
    maintenance, reason := create_instance();
    if reason return reason;

    if !SDL.SDL_Vulkan_CreateSurface(window, xx instance, null, xx *surface) {
        surface = null;
        return tprint("SDL Vulkan surface creation failed (%).", to_string(SDL.SDL_GetError()));
    }

    count: u32;
    result := vkEnumeratePhysicalDevices(instance, *count, null);
    if result != .SUCCESS return failure("device enumeration", result);
    devices := NewArray(count, VkPhysicalDevice, allocator = temp);
    result = vkEnumeratePhysicalDevices(instance, *count, devices.data);
    if result != .SUCCESS return failure("device enumeration", result);

    devices.count = count;
    reason = "Vulkan device selection failed. No devices were found.";
    for candidate: devices {
        support, error := query_device(candidate, surface, maintenance);
        if error {
            reason = error;
            continue;
        }
        physical = candidate;
        error = create_device(support.family, support.maintenance);
        if error return error;
        return create_swapchain(support.surface, drawable);
    }
    return reason;
}

Device_Support :: struct {
    family: u32;
    maintenance: string;
    surface: Surface_Support;
}

Surface_Support :: struct {
    caps: VkSurfaceCapabilitiesKHR;
    format: VkFormat;
}

query_device :: (candidate: VkPhysicalDevice, surface: VkSurfaceKHR, available: Surface_Maintenance) -> Device_Support, string {
    properties: VkPhysicalDeviceProperties;
    vkGetPhysicalDeviceProperties(candidate, *properties);
    if properties.apiVersion < VK_API_VERSION_1_1 return .{}, "Vulkan presentation needs a Vulkan 1.1 device.";

    count: u32;
    result := vkEnumerateDeviceExtensionProperties(candidate, null, *count, null);
    if result != .SUCCESS return .{}, failure("device extension query", result);
    extensions := NewArray(count, VkExtensionProperties, allocator = temp);
    result = vkEnumerateDeviceExtensionProperties(candidate, null, *count, extensions.data);
    if result != .SUCCESS return .{}, failure("device extension query", result);
    extensions.count = count;
    if !has_extension(extensions, VK_KHR_SWAPCHAIN_EXTENSION_NAME) {
        return .{}, "Vulkan device does not support VK_KHR_swapchain.";
    }
    maintenance: string;
    if available.khr && has_extension(extensions, VK_KHR_SWAPCHAIN_MAINTENANCE_1_EXTENSION_NAME) {
        maintenance = VK_KHR_SWAPCHAIN_MAINTENANCE_1_EXTENSION_NAME;
    } else if available.ext && has_extension(extensions, VK_EXT_SWAPCHAIN_MAINTENANCE_1_EXTENSION_NAME) {
        maintenance = VK_EXT_SWAPCHAIN_MAINTENANCE_1_EXTENSION_NAME;
    } else {
        return .{}, "Vulkan presentation fences need VK_KHR_swapchain_maintenance1 or VK_EXT_swapchain_maintenance1.";
    }
    fences: VkPhysicalDeviceSwapchainMaintenance1FeaturesKHR = .{
        sType = .PHYSICAL_DEVICE_SWAPCHAIN_MAINTENANCE_1_FEATURES_KHR
    };
    features: VkPhysicalDeviceFeatures2 = .{sType = .PHYSICAL_DEVICE_FEATURES_2, pNext = *fences};
    vkGetPhysicalDeviceFeatures2(candidate, *features);
    if !fences.swapchainMaintenance1 {
        return .{}, "Vulkan presentation fences need the swapchainMaintenance1 feature.";
    }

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

    support, error := query_surface(candidate, surface);
    return .{family_index, maintenance, support}, error;
}

query_surface :: (candidate: VkPhysicalDevice, surface: VkSurfaceKHR) -> Surface_Support, string {
    caps: VkSurfaceCapabilitiesKHR;
    result := vkGetPhysicalDeviceSurfaceCapabilitiesKHR(candidate, surface, *caps);
    if result != .SUCCESS return .{}, failure("surface capabilities query", result);
    if !(caps.supportedUsageFlags & .COLOR_ATTACHMENT_BIT) || !(caps.supportedCompositeAlpha & .OPAQUE_BIT_KHR) {
        return .{}, "Vulkan surface must support opaque color attachments.";
    }

    count: u32;
    result = vkGetPhysicalDeviceSurfaceFormatsKHR(candidate, surface, *count, null);
    if result != .SUCCESS return .{}, failure("surface format query", result);
    formats := NewArray(count, VkSurfaceFormatKHR, allocator = temp);
    result = vkGetPhysicalDeviceSurfaceFormatsKHR(candidate, surface, *count, formats.data);
    if result != .SUCCESS return .{}, failure("surface format query", result);
    formats.count = count;
    for choice: formats {
        if choice.colorSpace != .COLOR_SPACE_SRGB_NONLINEAR_KHR continue;
        if choice.format == .UNDEFINED return .{caps, .B8G8R8A8_UNORM}, "";
        if choice.format == .B8G8R8A8_UNORM || choice.format == .R8G8B8A8_UNORM {
            return .{caps, choice.format}, "";
        }
    }
    return .{}, "Vulkan surface needs an 8-bit BGRA or RGBA UNORM format in the sRGB color space.";
}

create_device :: (family: u32, maintenance: string) -> string {
    using renderer;
    priority: float32 = 1;
    queue_info: VkDeviceQueueCreateInfo = .{
        sType = .DEVICE_QUEUE_CREATE_INFO, queueFamilyIndex = family, queueCount = 1, pQueuePriorities = *priority
    };
    extensions: [2] *u8 = .[temp_c_string(VK_KHR_SWAPCHAIN_EXTENSION_NAME), temp_c_string(maintenance)];
    fences: VkPhysicalDeviceSwapchainMaintenance1FeaturesKHR = .{
        sType = .PHYSICAL_DEVICE_SWAPCHAIN_MAINTENANCE_1_FEATURES_KHR, swapchainMaintenance1 = VK_TRUE
    };
    device_info: VkDeviceCreateInfo = .{
        sType = .DEVICE_CREATE_INFO, queueCreateInfoCount = 1, pQueueCreateInfos = *queue_info,
        enabledExtensionCount = 2, ppEnabledExtensionNames = extensions.data, pNext = *fences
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
    fence_info: VkFenceCreateInfo = .{sType = .FENCE_CREATE_INFO};
    result = vkCreateFence(device, *fence_info, null, *acquisition);
    if result != .SUCCESS return creation_failure("acquisition fence creation", result, *acquisition);
    result = vkCreateFence(device, *fence_info, null, *finished);
    if result != .SUCCESS return creation_failure("frame fence creation", result, *finished);
    result = vkCreateFence(device, *fence_info, null, *presented);
    if result != .SUCCESS return creation_failure("presentation fence creation", result, *presented);
    semaphore_info: VkSemaphoreCreateInfo = .{sType = .SEMAPHORE_CREATE_INFO};
    result = vkCreateSemaphore(device, *semaphore_info, null, *acquired);
    if result != .SUCCESS return creation_failure("acquire semaphore creation", result, *acquired);
    result = vkCreateSemaphore(device, *semaphore_info, null, *ready);
    if result != .SUCCESS return creation_failure("present semaphore creation", result, *ready);
    return "";
}

create_swapchain :: (support: Surface_Support, drawable: VkExtent2D) -> string {
    using renderer;
    using target;
    caps := support.caps;
    extent = caps.currentExtent;
    if extent.width == 0xffffffff {
        extent.width = clamp(drawable.width, caps.minImageExtent.width, caps.maxImageExtent.width);
        extent.height = clamp(drawable.height, caps.minImageExtent.height, caps.maxImageExtent.height);
    }
    if !extent.width || !extent.height return "";
    format = support.format;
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
    }
    return "";
}

swapchain_result :: (operation: string, result: VkResult) -> bool, string {
    if result == .SUCCESS return true, "";
    if result != .SUBOPTIMAL_KHR && result != .ERROR_OUT_OF_DATE_KHR {
        return false, failure(operation, result);
    }
    renderer.target.refresh = true;
    return result == .SUBOPTIMAL_KHR, "";
}

draw :: (rgba: [4] u8) -> bool, string {
    using renderer;
    using target;
    index: u32;
    result := vkAcquireNextImageKHR(device, swapchain, 0xffffffffffffffff, acquired, acquisition, *index);
    usable, error := swapchain_result("image acquisition", result);
    if !usable return false, error;
    track_fence(acquisition);
    image := *images[index];

    result = vkResetCommandBuffer(commands, 0);
    if result != .SUCCESS return false, failure("command buffer reset", result);
    begin: VkCommandBufferBeginInfo = .{sType = .COMMAND_BUFFER_BEGIN_INFO, flags = .ONE_TIME_SUBMIT_BIT};
    result = vkBeginCommandBuffer(commands, *begin);
    if result != .SUCCESS return false, failure("begin recording", result);

    clear: VkClearValue;
    for channel, i: rgba clear.color._float32[i] = cast(float32) channel / 255.0;
    render: VkRenderPassBeginInfo = .{
        sType = .RENDER_PASS_BEGIN_INFO, renderPass = pass, framebuffer = image.framebuffer,
        renderArea = .{extent = extent}, clearValueCount = 1, pClearValues = *clear
    };
    vkCmdBeginRenderPass(commands, *render, .INLINE);
    vkCmdEndRenderPass(commands);
    result = vkEndCommandBuffer(commands);
    if result != .SUCCESS return false, failure("end recording", result);

    wait_stage: VkPipelineStageFlags = .COLOR_ATTACHMENT_OUTPUT_BIT;
    submit: VkSubmitInfo = .{
        sType = .SUBMIT_INFO, waitSemaphoreCount = 1, pWaitSemaphores = *acquired, pWaitDstStageMask = *wait_stage,
        commandBufferCount = 1, pCommandBuffers = *commands, signalSemaphoreCount = 1, pSignalSemaphores = *ready
    };
    result = vkQueueSubmit(queue, 1, *submit, finished);
    if result != .SUCCESS return false, failure("queue submission", result);
    track_fence(finished);

    fence_info: VkSwapchainPresentFenceInfoKHR = .{
        sType = .SWAPCHAIN_PRESENT_FENCE_INFO_KHR, swapchainCount = 1, pFences = *presented
    };
    presentation: VkPresentInfoKHR = .{
        sType = .PRESENT_INFO_KHR, pNext = *fence_info, waitSemaphoreCount = 1, pWaitSemaphores = *ready,
        swapchainCount = 1, pSwapchains = *swapchain, pImageIndices = *index
    };
    result = vkQueuePresentKHR(queue, *presentation);
    if result == .SUCCESS || result == .SUBOPTIMAL_KHR ||
        result == .ERROR_OUT_OF_DATE_KHR || result == .ERROR_SURFACE_LOST_KHR {
        track_fence(presented);
    }
    return swapchain_result("presentation", result);
}
