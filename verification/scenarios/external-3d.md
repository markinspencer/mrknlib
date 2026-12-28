# Verify the external 3D project

Use a connected Windows x64 desktop at 100% display scale. Use the
[R2 Vulkan checklist](release-2.md) for R2 and the
[Windows checklist](windows.md) for R2b. R2b requires every step below on
Vulkan and on Direct3D 12 at the same revision. Build
[Signal Ridge](../../examples/external/ridge/README.md) from the public
Jai sources in a clean project folder with a space in its name. Keep
the build command, package contents, compiler, OS, renderer information,
GPU and driver. In the session that runs the application, enable the
[Vulkan validation and loader
diagnostics](renderers.md#check-the-selection-and-dependencies) or the
[Direct3D 12 debug layer](../../modules/mrknlib/renderers.md#direct3d-12).
Check that the program prints the renderer you selected.

## Inspect the packaged scene

1. Start at 900 × 540 client pixels. Capture the model and its 24 separate
   markers. The JPEG on the left shows red, green and blue over gold,
   purple and cyan. The blue rail crosses the bottom of the model. The
   backplate is behind the model and must show around its edges. The
   default-font title and right-aligned sampling label appear above the view.
2. Press L. The left facet should darken and the right facet should brighten.
   The texture orientation and the unlit markers and rail stay the same.
   Press L again. Switch to nearest with F. The markers now show sharp
   checker texels or aliasing instead of the even mip color. The base-level
   JPEG uses nearest in this mode. Press F again to restore smooth sampling.
3. Hold the right arrow and then W. The viewpoint should change and the
   model should grow as the camera approaches it. Home resets the view.
   Save two frames showing the footer PNG at different positions.
4. Press R once. Save the frame with the ridge missing, the solid and
   instanced meshes still present and the orange
   `Draw rejected - press R to retry` label. Find the diagnostic
   `The transform of a mesh must be finite.` once in the terminal log. Press R again
   on the same window. Save the restored model and `Draw recovered` label.
5. Resize the client to 800 × 480 while leaving the camera at Home.
   Capture the updated 3D projection and measured label. Minimize, restore
   and check that the 3D view and recovery state persist and the sprite
   moves again. Press Escape and expect exit code 0.

## Relocate and extend the project

Move the package and launch from a directory outside it as described in the
[project guide](../../examples/external/ridge/README.md#move-the-package-and-recover-from-errors).
Try the missing JPEG, restore it and launch successfully from the same
location. Save the failure exit code and diagnostic and compare the
recovered frame with the initial scene. Close this run with the window
close button and expect exit code 0. Check the renderer's diagnostics through
shutdown.

Have a fresh reader use the project guide to add one textured copy and
change its sampling. Capture the added lower marker twice. It should
change from a sharp checker to the even mip color. The original 24 markers
should keep their original sampling. Record the reader's commands and any
lookup or correction needed. Confirm the unmodified
[pointer quickstart](first-use.md#start-the-pointer) still builds without
assets or 3D calls.

Record compared images, frame and cleanup diagnostics, exit codes, and
where to reproduce them. Keep the [timing](timing.md),
[image formats](image-formats.md), [loop](loop.md), [lighting](lighting.md)
and [filtering](filtering.md) fixtures for isolated behavioral checks.
