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

## Check callers before adding a public field

On 2026-12-21, Jacket 0.47.0 rejected a two-value positional literal
after a third field was added to `Frame_Stats`. The failure also occurred
with an explicit default on the new field. Keep the two-field layout
for existing callers. Check positional uses when changing any public
struct, including the [batching fixture](../verification/fixtures/batching.jai).

To recheck, compile a small program with two `s64` fields named
`rectangle_calls` and `native_draws`. Print both values from
`Frame_Stats.{1, 1}`. It printed 1 and 1. Adding `sprite_calls: s64 = 0;`
to the type caused `positional-literal-defaults`. Changing the initializer
to `Frame_Stats.{rectangle_calls = 1, native_draws = 1}` restored both
values while leaving the third field at its default.
