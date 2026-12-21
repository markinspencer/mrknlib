# Jai toolchain

Local observations on 2026-12-21

On Windows, check `jaic --version` for Jacket. It returned `0.32.0` here. Searching only for `jai` missed the installed compiler.

A temporary Jai program used SDL3 to initialize both Vulkan and Direct3D 12 devices. The test stopped before drawing a frame.

## Check private names from an external program

On 2026-12-21 the Windows release setup used Jacket 0.47.0. A separate
consumer could read `mrknlib.window.handle` and call
`mrknlib.backend.description()` when those names used `#scope_module`.
Moving them to `#scope_file` made both lookups fail with
`unknown-module-member`. Keep native state file-private on this toolchain.

When changing compiler versions or moving a declaration, build an external
program that prints `mrknlib.renderer_info()` with the [graphics setup](../README.md#set-up-window-and-graphics-tools).
Then replace the expression with each private lookup in turn. Expect the
public build to succeed and both private lookups to fail by name.
An unused alias can compile without checking the member.
