# Verify cubemaps on Windows

Follow the [Jacket and MSVC setup](../../README.md#build-the-standalone-consumer) and the
[graphics setup](../../README.md#set-up-window-and-graphics-tools) in the same PowerShell.
Close other programs that open windows and run the [fixture](../fixtures/cubemaps.jai) from the
project root.

```powershell
$output = New-Item -ItemType Directory -Force "verification/runs/cubemaps/$(Get-Date -Format yyyyMMdd-HHmmss)"
$env:VK_ADD_LAYER_PATH = "$env:VULKAN_SDK\Bin"
$env:VK_INSTANCE_LAYERS = 'VK_LAYER_KHRONOS_validation'
$env:VK_LOADER_DEBUG = 'layer'
foreach ($backend in 'vulkan', 'd3d12') {
    & .\tools\build-project.ps1 -Source verification\fixtures\cubemaps.jai -OutputDirectory "build\cubemaps-$backend" -Backend $backend
    $folder = New-Item -ItemType Directory -Force "$output\$backend"
    & ".\build\cubemaps-$backend\cubemaps.exe" $folder.FullName
    if ($LASTEXITCODE) { throw "The cubemap check failed for $backend" }
}
```

Expect 23 lines with `pixels matched` on Vulkan and 15 on Direct3D 12, then `PASS cubemaps`. The
loader log names `VK_LAYER_KHRONOS_validation`, and there is no validation message until the
program exits. The program checks everything in a new window, in a resized one and after reopening.
It prints the errors of the refused images. The first mismatch prints `FAIL` with the pixel and
exits with code `1`.

The expected colors come from raylib's description of the layouts and from the rule for the sides
of a cubemap, which OpenGL and Vulkan share.

Direct3D 12 draws all pictures except the two of the sky and `maps-of-a-material`, because a shader in a
material needs Vulkan.

| Picture | Expected |
| --- | --- |
| `layouts` | Each of the four quarters of all six sides, for four layouts, each named and detected. The image is unchanged afterwards. |
| `sky-in-every-direction` | From a place far from the origin the camera sees the right side in all six directions, mirrored as in raylib. A box is in front of the sky, no matter which was drawn first. |
| `sky-in-the-window` | The same without a render texture |
| `maps-of-a-material` | One shader reads a flat `.DIFFUSE` map, `.CUBEMAP`, `.IRRADIANCE` and level 1 of `.PREFILTER`. Without a cubemap a `samplerCube` is black. |
| `levels-and-filters` | A mixed color halfway between two pixels, pure colors with `.POINT`, painted levels, levels of a side of 3 pixels and a gray image |
| `stages` | Both stages read one cubemap. `textureCube` works too. |
| `life-of-a-cubemap` | What was drawn before `unload_texture` still appears. After it every use is an error. |
| `flat-calls` | Ten calls for flat pictures refuse a cubemap, also a mesh whose `.DIFFUSE` map it is. A cubemap in the `.CUBEMAP` map of a material without a shader does not change the picture. A `samplerCube` refuses a flat picture, and a `sampler2D` a cubemap. |

Wrong sizes, a wrong layout and too little data return an error and no texture. The
[shader checks](own-shaders.md) refuse other kinds of samplers, and one name for both kinds. The
[guide](../../modules/mrknlib/cubemaps.md) defines the behavior.

## See the example

```powershell
& .\tools\build-project.ps1 -Source examples\sky.jai -OutputDirectory build\sky
.\build\sky\sky.exe
```

Expect a blue sky with clouds and a sun, a grid and three mirrors that show the same sky. No edges
show in the sky. It stays far away while the camera turns around the mirrors.
