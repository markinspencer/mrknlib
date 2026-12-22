# Release 1 first-use results

The [replay](../scenarios/first-use-reference.md) used commit
`761be0835c0f784cf1ea2663028c60ae75ad6a67` in a folder named `Release 1`.
All 191 tracked files matched the Git archive after the run. The 14 examples
exited with code 0 on both build selections under the documented conditions.

## Windows environment

| Component | Reference run |
| --- | --- |
| Desktop | Windows x64 build 26200, 96 DPI, PowerShell 7.7.0 |
| Graphics | GeForce RTX 2060, driver 610.88 |
| Jai | Jacket 0.47.0, MSVC 14.44.35207, linker 14.44.35229, Windows SDK 10.0.26100.0 |
| Dependencies | SDL 3.4.22, Vulkan SDK 1.4.370.0, Python 3.14.11 |
| Shader builds | DXC 1.10.0.5607 from the Vulkan SDK for both outputs, SPIRV-Tools 2026.5 |
| Renderers | Vulkan `B8G8R8A8_UNORM`, Direct3D 12 `DXGI_FORMAT_R8G8B8A8_UNORM` |

The external import used only a copy of `examples/consumer.jai`. An empty
module directory gave `error[module-not]` naming `mrknlib`, exit 1, and no
executable. With `-import_dir` pointing to the exported `modules` directory,
the dependency list named that copy and the exported `mrknlib/module.jai`.

The installation supplied `vulkan-1.lib` as `vulkan.lib` on `LIB`. Jacket
placed a hard link to the x64 `SDL3.dll` beside the executable. The builder wrote 11
SPIR-V files and `effects.sha256` under `build/shaders`. It wrote 11 DXIL
files, `defaults.sha256`, and `effects.sha256` under `build/dxil`.
The working directory supplied these folders, `verification/fixtures/texture.bmp`,
`assets/fonts/6x13.bdf`, and `assets/models/cabin.obj`.
The sound example used a generated 441 Hz left-channel WAV.

## Frames and native draws

The run sent mouse and close messages directly to the example windows.
The renderers matched all 19,375,104 pixels across [69 captures](release-1-rgb.tsv)
per renderer. Each traced run also matched 26 original captures, or 4,245,504
pixels per renderer. The counts below apply to one successful presentation at
the initial size. The table lists vertex counts unless it says indices.

| Example | Draws | Native work | Observed result on both selections |
| --- | ---: | --- | --- |
| `consumer` | None | No window | `RGBA 17 83 211 255` |
| `pointer` | 1 | 6 | A 64 by 40 rectangle changed from blue (56, 189, 248) to orange (251, 146, 60). Drag and release kept orange. At (8, 7) the blue patch measured 40 by 27. |
| `camera` | 1 | 18 | The center marker turned orange. The other two stayed blue. |
| `shapes` | 1 | 90 | Four teal rings led to the orange destination at (536, 104). |
| `texture` | None | Uploads only | Released the 2 by 1 RGBA and 3 by 2 BMP textures. No presentation. |
| `sprites` | 1 | 12 | RGB (255, 17, 3) at (112, 148) became (128, 17, 3) at (496, 148) after rotation and tint. The transparent cell showed the background at (496, 212). |
| `effects` | 3 | 6, 6, 6 | The middle disk had RGB (240, 84, 24). Both outer disks stayed peach (240, 168, 96). |
| `targets` | 2 | 66, 12 | A 48 by 32 sunset appeared at 2x and 8x. The lighthouse stayed on the left. |
| `measure` | None | No window | 36 by 26 at 1x with baselines 11 and 24. 72 by 52 at 2x with baselines 22 and 48. |
| `text` | 3 | 24, 6, 84 | Gold `Café`, mint `é`, and a fallback `?`. After resize the divider began at (256, 264). |
| `camera3` | 2 | 6, 12 | Coral covered teal at the overlap. The white cross stayed centered. |
| `mesh` | 2 | 36 indices twice | The mint arrow pointed up and the peach arrow pointed left. |
| `model` | 4 | 48 indices, then 6, 6, 54 vertices | The cabin hid the ground. The facade sprite and the 488 white pixels of `cabin.obj` stayed at the upper left. |
| `sound` | 1 | 12 | The idle pads matched with a clip, a missing file, and an unavailable device. |

The `instances` fixture matched all 98,304 pixels with eight draws. The first
two draws used six indices with one and five instances. A three-vertex triangle
preceded four more six-index draws with 1,024, 1, 1, and 1 instances.
A six-vertex overlay came last. Invalid input left no partial panels.

## Ownership and failure behavior

- The caller opened and closed the window and polled events once per loop.
  Only `begin_frame` returning `true, ""` started a frame. Closing the window
  discarded unfinished work. The examples had no explicit frame cancellation.
- The caller released textures, render targets, meshes, and fonts separately.
  `model` released the CPU model after mesh creation. `instances` reused
  temporary input and released queued resources before presentation.
  Further use of the released texture and mesh failed. The queued image still matched.
- In a working directory without the atlas, `sprites` printed
  `Could not open verification/fixtures/texture.bmp` and exited 1.
  The same executable drew both sprites from the export root.
  In the source, `sprites` replaces draw failures with a generic message.
  `model` calls `draw_sprite_error()` for the reason.
- The `frames` fixture made three attempts during each of four 0 by 0
  suspensions. All 12 returned `false, ""` per renderer. The traces showed
  no submission or presentation during suspension and no Vulkan acquisition.
  Both runs presented 82 clear frames across two sessions. Restored frames
  were green at 520 by 320 and purple at 360 by 200.
- `sound` closed audio before the window. The missing file and unavailable
  driver both produced `Drawing without sound.` and a reason. The disk runs
  wrote silence in S16LE stereo at 44,100 Hz. SDL prefixed both disk driver
  announcements with `ERROR`. This run checked idle pads and fallback drawing.
  It did not exercise keyboard controls, active mixing, or physical devices.

## Diagnostics

Vulkan synchronization and object lifetime checks ran through shutdown.
On the cold start the validation layer reported a missing shader cache.
The next run used the newly created cache and logged no warnings or errors.
An extra traced `targets` resize returned `VK_ERROR_OUT_OF_DATE_KHR` once.
The next swapchain creation and presentations succeeded. All three images
matched the untraced run. The fixed-size trace ran cleanly.

Windows reported `DXGI_ERROR_SDK_COMPONENT_MISSING` (0x887A002D) for the
Direct3D 12 debug layer. Debug messages from that layer were unavailable.
All logged shutdown fences matched the submitted values and all device
reference counts reached zero. The original pointer run ended at 428 of 428.
