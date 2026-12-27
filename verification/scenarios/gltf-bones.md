# Verify bones and animations of glTF on Windows

Follow the [Jacket and MSVC setup](../../README.md#build-the-standalone-consumer) and the
[graphics setup](../../README.md#set-up-window-and-graphics-tools) in the same PowerShell. The
link step needs `SDL3.lib` and `vulkan.lib` from there.
Run the [fixture](../fixtures/gltf_bones.jai) from the project root in PowerShell. It
needs no window and builds its own files in memory.

```powershell
foreach ($backend in 'vulkan', 'd3d12') {
    jaic verification/fixtures/gltf_bones.jai -import_dir modules -exe build/gltf_bones.exe - "mrkn_backend=$backend"
    if ($LASTEXITCODE) { throw "The fixture build failed for $backend" }
    .\build\gltf_bones.exe
    if ($LASTEXITCODE) { throw "The check failed for $backend" }
}
```

Expect `10670 changed bits refused, 5106 still a model with animations` and then
`PASS bones and animations of glTF` after about ten seconds. The program exits with code
`0` on success. The first mismatch prints `FAIL` with the values and exits with code `1`.
A read outside the file data hits a protected page and ends the program.
The counts are those of 2026-12-26. A change to the reader can move them.

The [models scenario](models-3d.md) plays animations of a GLB in a window.

## The leg

Most cases use a leg with a hip and a knee. The hip stands on a node at (10, 0, 0) that
makes everything twice as large. The knee is 2 units above the hip. Half of that comes
from a node between them that is no joint. The skin lists the knee before the hip.

| Case | Expected |
| --- | --- |
| The bones | `knee` with the parent 1, then `hip` without a parent |
| The bind pose | The hip at (10, 0, 0), the knee at (10, 4, 0), both with the size 2 |
| The corners (0, 0, 0), (0, 3, 0) and (1, 1, 0) | (10, 0, 0), (10, 6, 0) and (12, 2, 0). The place of the node that has the mesh does not count. |
| The knee turns by 90 degrees | (0, 3, 0) is at (8, 4, 0). Halfway it is at (8.59, 5.41, 0). (1, 1, 0) hangs on the knee with a fifth of its weight and is at (12, 2.8, 0). |
| The node between them jumps up by 2 after half a second | (0, 3, 0) is at (10, 6, 0) in frame 29 and at (10, 10, 0) in frame 30 |
| Joints as `u8` and `u16`, weights as `float32`, `u8` and `u16` | The same leg |
| A joint 200 or 60000 with the weight 0 | Does not matter |

## Movement

| Case | Expected |
| --- | --- |
| `LINEAR` with times from 0.5 to 2 | The first place until 0.5, the middle at 1, 121 frames |
| `STEP` with changes at 0.5 and 1 second | The old place in frame 29, the new one in the frames 30 and 59, the last one in frame 60 |
| `CUBICSPLINE` over 2 seconds from 0 to 2, leaving with 4 and arriving with -4 per second | 1.8125 after half a second, 3 after one |
| `CUBICSPLINE` for a turn | The curve of all four numbers, with the length 1 |
| A turn to the negative of a rotation, a rotation of zeros | The short way, no turn |
| Sizes, turns as whole numbers, two times that are the same, a single time | Each value at its frame |
| A scale from 1 to -1 along X, and one from 1 to -3 along Y and to -1 along Z | Only these axes change. The bone never turns. |
| 0.51 and 0.35 seconds | 31 and 22 frames, as in raylib |
| A root twice and three times as wide, with a child turned by 90 degrees and a tip at 1 from the child, also mirrored along X | The tip at (2, 1, 0) and (3, 1, 0), mirrored at (-2, 1, 0) and (-3, 1, 0) |

The next cases have a root and an arm, both at the origin. Whole frames do not show a wrong
turn between them, so `update_model_animation` plays each case three times: half way between
its two frames, half way from the last frame back to the first, and as a blend of both frames
with 0.5. The expected axes of the arm are the middle between the axes in both frames. A blend
of 1 has to give the place, the rotation and the scale of the second frame, in both directions.
Direct3D 12 does not play animations yet, so these cases run on Vulkan only.

| Case | Expected half way |
| --- | --- |
| A root turned by 90 degrees around Z grows from the size 0 to 1 | X at (0, 0.5, 0), Y at (-0.5, 0, 0) |
| The same around X, with an arm turned by 90 degrees around Z | X at (0, 0, 0.5), Y at (-0.5, 0, 0) |
| An arm turned by 90 degrees grows from a line along Z, and from one along X below a mirrored root | Half as large in the missing directions, without a turn |
| The arm turns by 120 degrees while the root grows from the size 0, and from a line along Z | X at (0.25, 0.433, 0), so turned by 60 degrees and half as large |
| The scale of the root changes from (1, 1, 1) to (-1, 1, 1), with an arm turned by 90 degrees | X stays at (0, 1, 0), Y passes through 0 |
| The same below a root turned by 90 degrees around X | X stays at (0, 0, 1), Y passes through 0 |
| The same with the scale (-1, 1, -1) at the end | X stays at (0, 1, 0), Y and Z pass through 0 |
| The same with an arm that swings from 80 to 100 degrees | X stays at (0.174, 0.985, 0) |
| An arm turned by 90 degrees below a mirrored root that shrinks to the size 0 | Half as large, without a turn |
| The scale of the root goes from 1 to 0 along X, with an arm turned by 180 degrees as `float32` | X at (-0.5, 0, 0). Y and Z keep their length. |
| The same with a hand that is turned by 180 degrees around X | The same with Y and Z the other way round |
| The arm turns from 30 to 60 and from 30 to 150 degrees below a root that is always mirrored | The mirror image of 45 and of 90 degrees. Nothing gets smaller. |
| The root turns by 60 degrees while its scale changes to (-1, 1, 1) | X at 0, Y at (-0.5, 0.866, 0) for the root and for the arm |
| The same by 120 degrees | The root and the arm have the same axes |
| The scale of the root goes from 1 through 0 to -1 along X, with an arm at 45 degrees | The tip never sinks below 0.7. After the mirror it stands still. |
| The arm swings to 90 degrees, the root is mirrored, the arm swings back, the mirror goes away | Nothing moves from the last frame to the first, which is the same |
| The last frame after a mirror goes away, blended with the same pose from another animation | Nothing moves |
| The first frame of that animation, blended with the same pose at 1. Two mirrors along X and Y, blended at 1 with half a turn instead. | The second pose itself, with its rotation and its scale |
| An arm at 90 degrees, blended half with one at -30 degrees. The root of the first is on its way from a mirror to its normal size or to three times the width, or back. Seven moments shortly before and after a mirror, also over the end | The arm at 30 degrees, at its full length |
| An arm at 90 degrees that grows from the size 0 below a mirrored root, blended half with one at -30 degrees below the same mirror | The mirror image of 30 degrees, three quarters as large |
| An arm turns by 120 degrees while it grows from the size 0, below a node that always has the scale (-1, 1, 1). Also as a blend from an arm that stays at the size 0. | The mirror image of 60 degrees, half as large |
| An arm at 90 degrees that always has the scale (-1, 1, 1), while its root goes from (0, 0, 1) to (-1, 1, 1) | X at (0, -0.5, 0), Y at (0.5, 0, 0) |
| The scale of the root goes from (-1, 0, 0) to (1, 1, 1), with an arm turned by 90 degrees | X at (0, 0.5, 0). Y passes through 0. |
| A root turned by 40 degrees around X with the scale 0 along X, with an arm at 30 degrees | X and Z of the arm lie in the flat plane. Z keeps its length. |
| A mesh turned by 180 degrees on a slanted root that has the scale (0, 1, 1) at first and (1, 1, 1) after a second | Its full size in the last frame |

## Skins and hanging meshes

| Case | Expected |
| --- | --- |
| Four skins with the same two joints. The second binds one joint elsewhere, the fourth turned. | Four bones. The first and the third skin share theirs. |
| Two skins on a joint at the height 1000000 that they bind 2 units apart | A bone for each. Their corners are 2 units apart. |
| Two small skins that bind a joint 0.125 units apart, and a skin 100000 units high that binds it like the first, in all six orders | Four bones. Each mesh stands where its own skin binds it. |
| Two skins whose bind matrices are 0.99864781 and 0.99863786 wide, in both orders | One bone for each joint |
| Three skins 100000 units high that bind a joint at 0, 1.5 and 0.875, the first two in both orders | The third uses the bone at 1.5, which is nearer |
| A hat two nodes below a joint, bound at another place than its node | Rests at the bound place, follows the joint |
| A shoe on a joint that nothing moves | Hangs on that joint |
| A cap on a wheel that turns without a skin | Follows a bone `wheel` |
| A floor whose only channel is `weights` | No bone |
| A mesh that starts with the size 0 | One point in the first frame, its full size in the last |
| A file whose animation only moves a camera | A model without bones, and an error for the animations |
| A skin beside animations that only move a camera, a morph target or a node below the joint | An error for the animations |
| The same camera beside an animation that moves the parent of the joint | Both animations. The figure stands still in the first. |
| A skin without bind matrices | The identity matrix for each joint |
| Eight bones for a corner | The four strongest and one warning, which names the limit of eight |
| 256 and 257 joints | 256 bones. Then none, a warning, and an error for the animations. |

## Damaged files

| Input | Expected |
| --- | --- |
| 17 wrong numbers in the skin or the mesh | An error that names the place, nothing left in memory |
| 16 wrong numbers in the animations | The same error for the animations. The model still loads. |
| Every limit of memory from 0 bytes up to what the leg needs | An error about 1 GiB, nothing left in memory |
| The GLB cut at every length | An error |
| Each bit flipped | An error, or a model whose vertices and bones exist. Nothing left in memory. |

## Files that repeat their parts

These files are small, but want gigabytes or minutes. Each one has to end after less than a
second of processor time, request less than 200 MB and leave nothing in memory. The other
three rows set a lower limit.

| File | Expected |
| --- | --- |
| An animation of 1048577 frames and one of 300000 seconds | An error with the limit of 1,048,576 frames |
| 1000 channels over 50 minutes | An error with the limit of 134,217,728 steps |
| 17 bones, and 43 channels, both over 4.7 hours | An error with the limit of 134,217,728 steps |
| Two bones, one channel and 61 frames, with 1281 and 1282 steps allowed | An error with the limit, then the animation |
| 50001 nodes and 201 animations, of which only the first moves a node | All animations. The node is back at rest in the last one. |
| A name of 5 MB on a node that 256 bones share | An error about 1 GiB |
| The leg with 91 and 92 frames allowed | An error for the second animation, then both animations |
| Ten skins that share 256 joints, with room for nine and for ten | An error with the limit of steps, then 256 bones |

A last file has 20000 nodes, joints, skins, parts, materials and channels. It is read with
rising limits of memory until it loads. It must never request more than the limit and 1 MiB.

## Check that the fixture catches mistakes

Make one of these changes at a time in a disposable copy of `modules`.

| Change | What fails |
| --- | --- |
| Take the place of the node as the bind pose, or leave out `transpose` | The leg |
| Move a skinned mesh with its node | The leg |
| Look only at the direct parent of a joint | The parent of the knee |
| Leave out `* seconds` at a tangent | `CUBICSPLINE` |
| Compute the number of frames with `float64` | 0.35 seconds |
| Take the length of the first channel | The hat and the wheel, which move for one and two seconds |
| Share a bone without comparing the bind place | The four skins |
| Let the allowed difference between two bind places grow with the distance from the origin | The skins at the height 1000000 |
| Let the larger of two skins decide how far two bind places can be apart | The two small skins and the tall one |
| Compare a bind matrix with the size of the first one only | The two skins of nearly the same width |
| Take the first or the last bone that is near enough | The three tall skins |
| Leave the signs of the scales to the matrix | The wide root that is mirrored along X |
| Leave out the half turn in `between` of `animation.jai` | The arm at 90 degrees below the mirror |
| Look for a half turn although both poses have the same signs | The arm that turns by 120 degrees while the root grows, and the arm from 30 to 150 degrees |
| Take `-0` for `0` in `has_minus` | The arm below the node with the scale (-1, 1, 1) |
| Leave out `with_zeros_of` | The blend from an arm that stays at the size 0 there |
| Leave out `amount == 1` | The end of a blend with the mirrored root that shrinks |
| Leave out `leaves_signs`, or turn back always | The arm between 90 and -30 degrees, and the end of a blend |
| Let a start of 0 not count there | The arm that grows below a mirrored root |
| Multiply the half turn from the other side | The root turned around X |
| Leave out the part for flat poses in `transform_of` | The root that grows from the size 0 |
| Leave the missing axes in the matrix there | The arm turned by 180 degrees |
| Compare only the lengths of the axes there | The arm at 30 degrees on the flat root |
| Keep sizes there that are only rounding | The mesh turned by 180 degrees |
| Multiply the scales axis by axis | The wide root |
| Leave out one `array_free` | The damaged files |

## Look at models on the screen

Build a small program that plays an animation, as in the
[guide](../../modules/mrknlib/gltf.md#animations), with `tools/build-project.ps1` and
[Vulkan validation](clear.md). Load these files from the
[raylib examples](https://github.com/raysan5/raylib/tree/6.2/examples/models/resources/models/gltf)
and the [Khronos sample assets](https://github.com/KhronosGroup/glTF-Sample-Assets). Do not
add them to the repository.

| File | Expected |
| --- | --- |
| `robot.glb`, the animations 10 and 6 with a blend of two seconds | The robot walks and then runs, without a jump between them |
| `greenman.glb` with `greenman_hat.glb`, `greenman_sword.glb` and `greenman_shield.glb`, as in raylib's `models_bone_socket` | The helmet stays on the head, the sword and the shield in the hands, in every animation and while the figure turns |
| `CesiumMan.glb` | A figure with a round helmet walks upright |
| `InterpolationTest.glb`, animation 0 | In whole frames the lower cube above `STEP` disappears at once. Between two frames it shrinks for a sixtieth of a second. The other eight stand still. |

Expect no validation message until the program has exited.

## Compare with other calculations

On 2026-12-26 two comparisons ran outside the repository.

- raylib 6.2 read the bones, the bind pose and all frames of `robot.glb`, `greenman.glb`
  and `Fox.glb`. The names, bind poses and numbers of frames are the same. Places in the
  animations differ by at most 0.002 for the robot and 0.034 for the fox, which is 96
  units large, because raylib only comes near the exact turn between two poses.
- A separate calculation with matrices, written in Python from the glTF format alone, gave
  the places of all vertices of 11 files in several frames. `update_model_animation` was off
  by at most 0.00003. The files are `robot`, `greenman` and from Khronos `Fox`, `CesiumMan`,
  `BrainStem`, `RiggedSimple`, `RiggedFigure`, `CesiumMilkTruck`, `BoxAnimated`,
  `InterpolationTest` and `SimpleSkin`.
