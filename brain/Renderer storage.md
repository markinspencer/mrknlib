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

## Keep the slot while a resource gets a new version

When a mesh changes on Direct3D 12, the old and the new version carry the same ID for a moment. A lookup by ID may
then return either one. On 2026-12-29 a faster lookup guessed the slot from the previous one before it asked the table, and found the empty new version. The change
was lost, although the call returned `true`. Look up the slot before the new version exists and pass its number on. Do not
keep a pointer, because the array of slots can move.

The fixtures passed with this mistake. A random program that loads, changes, draws and releases eight meshes failed in 2 of 40
runs when its pictures were compared with those of `main`. Run such a comparison after a change to lookups or lifetimes. The
[mesh shader fixture](../verification/fixtures/mesh_shaders.jai) now covers this case. To recheck it, make
`change_a_new_version` look up the mesh by ID after `new_mesh`. The fixture must fail on Direct3D 12.
