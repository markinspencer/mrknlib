# T-043 Verify Linux on Vulkan

Archived before development. This work is outside Release 1 and has no scheduled milestone.

## Outcome

A Linux developer can build and run the release examples from a clean checkout.

## Scope

Run natively on Linux with the documented Jai tools, SDL3 and Vulkan. Record the window system and driver actually tested. Include case-sensitive assets.

## Original verification ideas

- Build and run the public examples on the target system. Inspect real frames, shader artifacts and input before and after resize. Record which display system was exercised.
- Exercise a missing dependency and an unsupported backend request. Verify useful error messages, clean exit, working audio and benchmark results.
