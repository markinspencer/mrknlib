# VOX models

`load_model` reads voxel models with the ending `.vox`, as [MagicaVoxel](https://ephtracy.github.io)
saves them. Open the window first.

```jai
#import "Basic";
#import "mrknlib";

main :: () {
    ok, error := init_window(800, 450, "Knight");
    if !ok { print("%\n", error); return; }
    defer close_window();

    knight:, error = load_model("knight.vox");
    defer unload_model(knight);
    if error { print("%\n", error); return; }

    box := get_model_bounding_box(knight);
    middle := (box.min + box.max) * 0.5;
    camera := Camera3D.{position = middle + .{4, 3, 8}, target = middle};
    while !window_should_close() {
        begin_drawing();
        clear_background(DARKBLUE);
        begin_mode_3d(camera);
        draw_model(knight, .{0, 0, 0}, 1);
        end_mode_3d();
        end_drawing();
    }
}
```

The model does not stand around `(0, 0, 0)`. That is why the camera looks at the middle of
its box.

## Model

- Only the sides of voxels that you can see from outside become triangles. A side between
  two voxels is left out, also if one of them is transparent.
- A mesh holds up to 16,383 sides. A model with more sides gets several meshes. They share
  the only material, which is white.
- `mesh.vertices`, `mesh.normals`, `mesh.colors` and `mesh.indices` are filled. Each side has
  four vertices of its own with the color of its voxel.
- There are no texture coordinates, bones or animations.

Each voxel is a cube with edges of 0.25. In MagicaVoxel Z points up, here it is Y.

| MagicaVoxel | Position in the model |
| --- | --- |
| X | `x` starts at `0.25 * X` |
| Z | `y` starts at `0.25 * Z` |
| Y | `z` starts at `0.25 * (depth - 1 - Y)`. `depth` is the size of the model along Y, rounded up to a multiple of 16. |

This is the same place as in raylib. To put the middle of the model at the origin, move it
by `model.transform`:

```jai
knight.transform = matrix_translate(-middle.x, -middle.y, -middle.z);
```

## Colors

The colors come from the palette in the file. A file without a palette gets MagicaVoxel's
usual 255 colors. A material that MagicaVoxel gives to a color, such as glass or light, does
not count, and neither do the scene with its groups and layers, the cameras and the notes.

## Errors

After an error `load_model` returns a model with one material and no mesh. `unload_model`
frees it too, so you can write `defer unload_model(model);` directly after the call. The
text names the file and the reason, and is also printed:

```text
Could not load knight.vox. Its model promises 3 voxels, but has only 2.
```

These files are refused:

- Files of another type, and versions other than 150 and 200
- Files that are cut off
- Files without a model, or whose model has no voxels
- Sizes of 0 or more than 256 voxels
- Models that need more than 1 GiB of memory. The finished data counts. For a moment, reading
  can take two to three times as much.

The log shows a warning and the rest of the model loads if

- the file has several models. Only the last one is loaded, as in raylib.
- a voxel lies outside the size of the model. It is left out. The size counts rounded up to a
  multiple of 16 in each direction, so a voxel at `x = 1` stays in a model of 1 by 1 by 1
  voxels, as in raylib.

## Differences from raylib

- raylib only writes a line into the log if a file cannot be read. Here you get an error
  too.
- raylib loads a cut file as far as it goes, and leaves out models and voxels without a
  message.
- raylib gives all voxels of a file without a palette the color `(0, 0, 0, 0)`, so the model
  is invisible.
- raylib loses the last side of a model with 49,150 sides, and a few sides at some larger
  sizes. It counts the meshes with another limit than it fills them.
- raylib also loads sizes above 256 voxels.

The [checks](../../verification/scenarios/vox.md) show the expected results.
