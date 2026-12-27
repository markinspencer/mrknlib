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

## Check callers that store a procedure

On 2026-12-21, Jacket 0.47.0 on Windows rejected a stored three-argument
procedure after a fourth parameter with a default was added. A three-argument
overload restored the typed assignment but made an inferred assignment
ambiguous. That experiment used a disposable copy.

On 2026-12-23, Jacket 0.47.0 on Windows showed that overloaded names
were `draw_mesh`, `draw_mesh_instances` and
`draw_mesh_instances_in_view`. It rejected six inferred assignments
across Vulkan and Direct3D 12 with `ambiguous-procedure-value`. All twelve
typed solid and textured variants ran and reported the expected scope error
outside a view.

Since #117 these calls have one form each. The [lit mesh calls](../modules/mrknlib/lighting.md)
still have several, so recheck with them in a separate external consumer.
Import `mrknlib` as `m`. For example, store
`draw: (m.Lit_Mesh, m.Texture2D, [] m.Mesh_Instance, m.Directional_Light) -> bool, string = m.draw_lit_mesh_instances;`
and call it outside a view. Expect
`Call begin_mode_3d() before drawing a mesh.` Then repeat with
`draw := m.draw_lit_mesh_instances;` and expect `ambiguous-procedure-value`. Test
both backends.
Use a distinct name when extending an operation that must preserve an
unambiguous inferred assignment.

## Put parentheses around a remainder beside a product

On 2026-12-27, Jacket 0.47.0 on Windows gave 7 for `7 % 4 * 3`. It multiplies
first, as in `7 % (4 * 3)`. C and raylib's sources give 9. When you port C code, write
`(a % b) * c`. To recheck, print both forms with three variables.

## Check Direct3D bindings from a library

On 2026-12-22 with Jacket 0.47.0 for Windows x64, an entry point
could import `"d3d12"()(INCLUDE_DEBUG_BINDINGS = true)`. The same
import inside a library failed with `module-program-parameters`.
Only the main program can provide this program parameter.
The [Direct3D 12 module](../modules/mrknlib/d3d12/module.jai)
therefore keeps the debug interface declarations private. This lets
the application choose diagnostics without changing its imports.

To recheck on a new compiler, use a disposable checkout. Add the
parameter to the module's existing d3d12 import and build the
[clear fixture](../verification/fixtures/clear.jai) and a separate
external client with `- mrkn_backend=d3d12`. Check the resulting
types and vtable slots against the installed Windows SDK before
changing the declarations.

## Check which renderer a Windows build needs

Compare the build's module dependencies, `dumpbin /dependents` and
the [renderer checks](../verification/scenarios/renderers.md).
A DLL in the running process may have been loaded by the presentation
path. On 2026-12-22, Windows build 26200 with GeForce RTX 2060
driver 32.0.16.1088 first loaded `d3d12.dll` during
`vkCreateSwapchainKHR` in both a Vulkan-only build and a build
from which the Direct3D 12 module was omitted. Recheck on each
host before interpreting a loaded DLL as a library dependency.
