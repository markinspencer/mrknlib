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

## Cubes and balls

[cubes_and_balls.jai](cubes_and_balls.jai) is a small 3D game written for mrknlib. Move the cube with the arrow
keys or **WASD** and collect gold balls. After every third one another red ball appears. If one touches you,
**Space** starts again.
