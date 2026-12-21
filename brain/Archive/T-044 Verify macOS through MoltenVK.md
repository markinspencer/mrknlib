# T-044 Verify macOS through MoltenVK

Archived before development. This work is outside Release 1 and has no scheduled milestone.

## Outcome

A macOS developer can build and run the same public examples on a Metal-backed Vulkan device.

## Scope

Verify native macOS startup, MoltenVK loading, required capabilities and shader translation. Document tested OS and CPU architecture and any portability limits.

## Original verification ideas

- Build and run the public examples on macOS. Inspect output on a scaled display, pointer alignment, texture orientation, 3D depth and custom shader results.
- Check the failure path for a missing runtime or unsupported feature. Verify safe shutdown, audio and benchmark results on the real host.
