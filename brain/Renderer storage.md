# Renderer storage

Give renderer-owned arrays that outlive a frame a persistent allocator
before their first allocation. For the Vulkan swapchain, set
`images.allocator = context.default_allocator` before `array_resize`.
Release the records after the GPU finishes using the resources they track.

On Windows x64 with Jacket 0.47.0 on 2026-12-21, a new dynamic array
inherited the active allocator on first growth. Under `push_allocator(temp)`,
resetting temporary storage let the next allocation reuse the same 96 bytes.
The array with an explicit default allocator retained its contents.

To recheck, run the [Vulkan clear scenario](../verification/scenarios/clear.md).
The caller presents under the temporary allocator, resets and overwrites
that storage, then presents a different color. At revision `223ba49`,
both frames matched every pixel and shutdown passed lifetime validation.
