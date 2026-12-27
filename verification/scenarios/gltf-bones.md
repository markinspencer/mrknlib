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

The next cases have a root and an arm, both at the origin. They look at the pose half way
between two frames, because the frames alone do not show a wrong turn between them. The
expected X and Y axes of the arm are the middle between the axes in both frames.

| Case | Expected half way |
| --- | --- |
| A root turned by 90 degrees around Z grows from the size 0 to 1 | X at (0, 0.5, 0), Y at (-0.5, 0, 0) |
| The same around X, with an arm turned by 90 degrees around Z | X at (0, 0, 0.5), Y at (-0.5, 0, 0) |
| An arm turned by 90 degrees grows from a line along Z, and from one along X below a mirrored root | Half as large in the missing directions, without a turn |
| The scale of the root changes from (1, 1, 1) to (-1, 1, 1), with an arm turned by 90 degrees | X stays at (0, 1, 0), Y passes through 0 |
| The same while the arm swings from 80 to 100 degrees | X stays at (0.174, 0.985, 0) |
| The same with the arm mirrored in the same frame | X and Y pass through 0 |
| The arm turns from 30 to 60 and from 30 to 150 degrees below a root that is always mirrored | The mirror image of 45 and of 90 degrees. Nothing gets smaller. |
| A root without a parent turns by 120 degrees while its scale changes to (-1, 1, 1) | Half the turn, X at 0, as in the file |
| The scale of the root goes from 1 through 0 to -1 along X, with an arm at 45 degrees | The tip never sinks below 0.7. After the mirror it stands still. |

## Skins and hanging meshes

| Case | Expected |
| --- | --- |
| Four skins with the same two joints. The second binds one joint elsewhere, the fourth turned. | Four bones. The first and the third skin share theirs. |
| Two skins on a joint at the height 1000000 that they bind 2 units apart | A bone for each. Their corners are 2 units apart. |
| Two small skins that bind a joint 0.125 units apart, beside a skin 100000 units high | A bone for each. The tall skin changes nothing. |
| A flag on that tall skin, whose bind place for the top is off by 0.008 | One bone for the top |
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
| Let the largest skin of the file decide how far two bind places can be apart | The two small skins |
| Leave the signs of the scales to the matrix | The wide root that is mirrored along X |
| Leave out `keep_turn_at_mirrors`, or call it for bones without a parent too | The arm at 90 degrees, the root that turns by 120 |
| Choose the turn that is nearest to the one in the file, not to the frame before | The arm from 30 to 60 degrees |
| Leave out the part for flat scales in `transform_of` | The root that grows from the size 0 |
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
