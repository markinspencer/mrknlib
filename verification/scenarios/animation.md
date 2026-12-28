# Verify playing animations on Windows

This checks in a real window that bones move, turn and scale a mesh, that two animations
blend, and what happens with wrong frames, bones and meshes. The [IQM](iqm.md) scenario
checks the reader itself.

Use a connected x64 desktop at 100% scale. Follow the
[Jacket and MSVC setup](../../README.md#build-the-standalone-consumer) and the
[graphics setup](../../README.md#set-up-window-and-graphics-tools). Run this from
the project root in PowerShell. Leave the window visible until it closes.

```powershell
$run = New-Item -ItemType Directory -Force "verification/runs/animation/$(Get-Date -Format yyyyMMdd-HHmmss)"
$env:VK_ADD_LAYER_PATH = "$env:VULKAN_SDK\Bin"
$env:VK_INSTANCE_LAYERS = 'VK_LAYER_KHRONOS_validation'
$env:VK_LAYER_VALIDATE_SYNC = '1'
$env:VK_KHRONOS_VALIDATION_REPORT_FLAGS = 'error,warn,info'
$env:VK_LOADER_DEBUG = 'layer'
$env:MRKN_D3D12_DEBUG = '1'

foreach ($backend in 'vulkan', 'd3d12') {
    $output = New-Item -ItemType Directory "$run/$backend"
    $package = "build/animation-$backend"
    powershell.exe -NoProfile -File tools/build-shaders.ps1 -Backend $backend -OutputDirectory $package
    if ($LASTEXITCODE) { throw "Shader build failed for $backend" }
    jaic verification/fixtures/animation.jai -import_dir modules -exe "$package/animation.exe" - "mrkn_backend=$backend"
    if ($LASTEXITCODE) { throw "Fixture build failed for $backend" }
    & "$package/animation.exe" $output.FullName > "$output/scene.log" 2>&1
    if ($LASTEXITCODE) { throw "Check $output/scene.log" }
    Select-String -LiteralPath "$output/scene.log" -Pattern '^PASS|matched$|Insert instance layer "VK_LAYER_KHRONOS_validation"|VUID|SYNC-HAZARD|Validation (Error|Warning)|Direct3D 12 debug layer enabled|Direct3D 12 (ERROR|WARNING|CORRUPTION)'
}
```

On Direct3D 12, check for `Direct3D 12 debug layer enabled.`
The only allowed Direct3D 12 message is warning 820 about a clear value.

Expect 4 matches on each renderer, `PASS animations`, the line that loads
`VK_LAYER_KHRONOS_validation` on Vulkan and no Vulkan validation errors or warnings. The
[fixture](../fixtures/animation.jai) compares every pixel with zero tolerance, once in a
first window and once more after it was closed and opened again.

## The bar

The model is a bar with two bones, one unit wide. The lower bone at (0, 0) holds the red
square below. The upper bone at (0, 1) holds the green part from there to the height 4. A
blue square beside it has no bones.

If the upper bone turns by 90 degrees counterclockwise, a point (x, y) of the green part
goes to (1 - y, 1 + x). All places below follow from that by hand.

| Case | Expected |
| --- | --- |
| The upper bone turns by 90 degrees | The tip (0, 4) is at (-3, 1), the corner (1, 4) at (-3, 2). The red square stays. |
| A vertex at (1, 1) with half its weight on each bone | (0.5, 1.5), in the middle between (1, 1) and (0, 2). With two weights of 0.25 it is the same place. |
| A vertex without weight | Stays at (5, 6, 7) and keeps its normal |
| Each of the four weights used once, a bone 200 with the weight 0 | The same turn for all, and the bone 200 does not matter |
| The normal (0.71, 0.71) after the turn | (-0.71, 0.71). With half the weight on each bone (1, 0) becomes (0.71, 0.71), with the length 1. |
| The upper bone twice as wide | The corner (1, 4) is at (2, 4). The normal (0.71, 0.71) leans to (0.45, 0.89), not to (0.89, 0.45). |
| Twice as wide and turned | The corner is at (-3, 3), the normal is (-0.89, 0.45) |
| The upper bone with the size 0 | The green part is in one point. The normals are those of the file. |
| A bone that rests at (1, 2), turned and twice as large, moves to (10, 0) without a turn | The corner (1, 4) is at (11, 0) |
| The tip at x = 0, 10 and 40 in three frames | 2.5 in frame 0.25, 20 in frame 2.5, 10 in frame 2.75, 0 in frame 3, 40 in the frames 302, -1 and -301, 20 in frame -0.5 |
| Halfway through a turn by 90 degrees that also makes the bone three times as long | Turned by 45 degrees, twice as long |
| Two animations with the blend 0, 0.5 and 1 | The first one, the middle and the second one |

## Pictures

| Picture | Expected result |
| --- | --- |
| `moments-in-one-frame` | Four bars from one model in one frame: straight, bent, stretched and away from the red square, bent again. Two of them are updated or drawn through a copy of the model. |
| `the-last-moment-stays` | The next frame shows the bent bar without an update. |

## Refused updates

Every call with one mistake gives its documented error. The places, the pose and the
matrices stay as they were.

- The frame is not a number or infinite, also in the second animation
- The blend is -0.01, 1.01 or not a number
- A model without bones, an animation without frames or for three bones, a frame with one
  bone
- A model with a list for one bone only
- A mesh with an array that is too short, another number of vertices, no upload, or a
  vertex on the bone 200
- A bone that is so large that its vertices are not finite. In the first update of a model
  `anim_vertices` and `anim_normals` stay empty.
- A model after `unload_model`

`is_model_animation_valid` is true for two bones and an animation for two bones, also without
frames and without the lists for playing. It is false for three bones, and for a loaded
animation after `unload_model_animations`.

Twenty models are loaded, moved twice and unloaded, two times in a row. The memory
debugger of Jai's `Basic` module finds no array that is left and none that is freed twice.

## Check that the fixture catches mistakes

In a disposable copy of `modules`, make one of these changes at a time in `animation.jai`.

| Change | What fails |
| --- | --- |
| Leave out the inverse of the bind pose, or multiply in the other order | The bent bar |
| Turn normals with the matrix of the bone instead of its inverse transpose | The wider bone |
| Leave out the length of the normals or the sum of the weights | The vertices with two bones |
| Leave out the fraction, or let the last frame stand still | The three frames |
| Round negative frames towards 0 | Frame -0.5 |
| Swap the two animations or their frames | The blend |
| Leave out one of the four weights | The bent bar |
| Change the matrices before all vertices are checked | A refused update changes something |
| Leave out the upload | `moments-in-one-frame` |
| Make the arrays before all vertices are checked | A refused first update leaves arrays behind |
| Do not give the new arrays to the mesh | The twenty models |

## Check the example

Build and run the [animation example](../../README.md#play-an-animation) on both renderers.

1. The figure jumps, again and again. It does not jerk when the animation starts again.
2. Press **Space**. Within half a second the figure goes over into the dance, in which it
   grows and shrinks. The first line says `dance`.
3. Press **Down** four times. The figure stands still. Press **Up**, and it goes on.

## Compare with raylib

On 2026-12-26 a comparison program loaded `guy.iqm` here and in raylib 6.2 and compared
the 224 vertices and the 14 bone matrices, number by number. It compared the normals after
giving those of raylib the length 1.

| Animation of `guyanim.iqm` | Frames | Largest difference |
| --- | --- | --- |
| `jump` and `dance`, both programs with the poses that raylib read | Every quarter frame from 0 to 62.25 | 0.000004 for a vertex, 0.000001 for a normal, 0.000007 for a matrix |
| The same poses, `jump` blended into `dance` in 201 steps | `jump` 0.3 and `dance` 0.7 frames further in each step | 0.005 for a vertex, 0.001 for a normal, 0.009 for a matrix. raylib only comes near the exact angle in small turns. |
| `jump`, each program with its own reader | Every quarter frame from 0 to 60.75 | 0.000004 for a vertex, 0.000007 for a matrix |
| `dance`, each program with its own reader | The same | 3.41 for vertex 119 in frame 30. Its Z is 10.56 here and 7.15 in raylib. |

`dance` makes parent bones larger. Here their children move along, in raylib they do not. The
[IQM guide](../../modules/mrknlib/iqm.md#differences-from-raylib) explains this difference.

The pictures of the frames 0, 12.5 and 40 of `dance` and of a half blend at frame 20, with
the poses that raylib read, looked the same. Two updates of the same mesh in one frame had no
validation message.

The normals are checked as numbers here. On 2026-12-26 a shader compared the normal of each pixel
of the guy with the direction of the face it lies on, in nine frames of `dance` from two sides.
They pointed the same way in all of the 723,751 pixels.
