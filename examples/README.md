# Examples

Each file is one program. The [main README](../README.md#run-the-pointer-example) shows how to build and run them.

## Snake

[snake.jai](snake.jai) is a translation of raylib's
[classic game: snake](https://github.com/raysan5/raylib-games/blob/7b449169987dd034e3d46a23b9924ea651781566/classics/src/snake.c)
from C to Jai. It is an altered version, not the original software. The original names its authors:

> Sample game developed by Ian Eito, Albert Martos and Ramon Santamaria
>
> Copyright (c) 2015 Ramon Santamaria (@raysan5)

The original comes under this license:

> Copyright (c) 2013-2024 Ramon Santamaria (@raysan5)
>
> This software is provided "as-is", without any express or implied warranty. In no event
> will the authors be held liable for any damages arising from the use of this software.
>
> Permission is granted to anyone to use this software for any purpose, including commercial
> applications, and to alter it and redistribute it freely, subject to the following restrictions:
>
> 1. The origin of this software must not be misrepresented; you must not claim that you
>    wrote the original software. If you use this software in a product, an acknowledgment
>    in the product documentation would be appreciated but is not required.
> 2. Altered source versions must be plainly marked as such, and must not be misrepresented
>    as being the original software.
> 3. This notice may not be removed or altered from any source distribution.

Steer with the arrow keys. **P** pauses and **Enter** starts again after a loss.

## Bricks

[bricks.jai](bricks.jai) is a small Breakout written for mrknlib. Move the paddle with the mouse or the arrow
keys. **Space** or a click starts the ball.

## Shapes in 3D

[shapes_3d.jai](shapes_3d.jai) shows every call of the [3D shapes guide](../modules/mrknlib/shapes-3d.md).
The camera moves around the shapes. **Space** stops it and starts it again.

## Models

[models.jai](models.jai) loads a model, turns it, and draws its box and a sign that always faces you. The
[main README](../README.md#load-a-model) lists the keys. The [model guide](../modules/mrknlib/models.md) explains
the calls.

## Animation

[animation.jai](animation.jai) plays the animations of a model. **Space** blends into the other one, and up and
down change the speed. It needs Vulkan. The [model](../assets/models/guy/README.md) is by @culacant and free
(CC0). The [animation guide](../modules/mrknlib/animation.md) explains the calls.

## Sky

[sky.jai](sky.jai) paints a sky, puts it around the camera and reflects it in a ball, a ring and a knot. **Space** stops the
camera. It needs Vulkan. The [main README](../README.md#show-a-sky) shows how to build it, and the
[cubemap guide](../modules/mrknlib/cubemaps.md) explains the calls.

## Lights

[lights.jai](lights.jai) shows four lamps on a floor, a cube and a dancing figure. **Y**, **R**, **G** and **B**
turn them off and on. It needs Vulkan. The [main README](../README.md#light-a-scene) shows how to build it, and the
[lighting guide](../modules/mrknlib/lighting.md) explains the calls.

It is a translation of raylib's
[basic lighting](https://github.com/raysan5/raylib/blob/6.2/examples/shaders/shaders_basic_lighting.c) from C to Jai.
[rlights.jai](rlights.jai) is one of
[rlights.h](https://github.com/raysan5/raylib/blob/6.2/examples/shaders/rlights.h). Both are altered versions, not the
original software. The originals name their authors:

> Example contributed by Chris Camacho (@chriscamacho) and reviewed by Ramon Santamaria (@raysan5)
>
> Copyright (c) 2019-2025 Chris Camacho (@chriscamacho) and Ramon Santamaria (@raysan5)

> raylib.lights - Some useful functions to deal with lights data
>
> Copyright (c) 2017-2024 Victor Fisac (@victorfisac) and Ramon Santamaria (@raysan5)

They come under the [license of Snake](#snake) above. The [figure](../assets/models/guy/README.md) and the
[shader](../assets/shaders/README.md) have notes of their own.

## Cubes and balls

[cubes_and_balls.jai](cubes_and_balls.jai) is a small 3D game written for mrknlib. Move the cube with the arrow
keys or **WASD** and collect gold balls. After every third one another red ball appears. If one touches you,
**Space** starts again.
