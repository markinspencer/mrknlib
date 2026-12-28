# Lighting shaders

`sun.vs` and `sun.fs` light a mesh with one sun, for the [lighting example](../../examples/external/lighting/main.jai)
and [Signal Ridge](../../examples/external/ridge/README.md). They are part of mrknlib. The
[lighting guide](../../modules/mrknlib/lighting.md) explains their values.

`lighting.vs` and `lighting.fs` light a scene with up to four lamps, for the
[lights example](../../examples/lights.jai).

`lighting.vs` and `lighting.fs` come from
[raylib 6.2](https://github.com/raysan5/raylib/tree/6.2/examples/shaders/resources/shaders/glsl330)
without a change to the text.

They come under this license:

> Copyright (c) 2013-2026 Ramon Santamaria (@raysan5)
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
