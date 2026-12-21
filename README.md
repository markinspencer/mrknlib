# mrknlib

mrknlib is a planned Jai library for drawing, input and audio. Its first release
targets **Windows only**, with Vulkan and Direct3D 12. The goal is a small
public API with enough rendering capacity for large scenes.

**Planning only.** There is no library to build yet. An explicit instruction
from the user is required before development begins.

## Dependencies and downloads

You can read the plans and edit tasks as plain Markdown. For a visual task board,
[download Obsidian](https://obsidian.md/download) and open `brain/` as a vault.

### Run the workspace checks

Install [Python 3.12 or newer](https://www.python.org/downloads/) with `venv` and
`pip`. The commands below create an isolated environment and install
[PyYAML](https://pypi.org/project/PyYAML/) from the
[pinned requirements](verification/requirements.txt). Run them from the repository
root. You can skip the graphics tools for these checks.

**Windows (PowerShell)**

```powershell
py -3 -m venv verification\.venv
.\verification\.venv\Scripts\python.exe -m pip install -r verification\requirements.txt
.\verification\.venv\Scripts\python.exe verification\check_tasks.py
.\verification\.venv\Scripts\python.exe -m unittest discover -s verification
```

A successful run prints `Task board valid` and ends with `OK`. For subsequent
checks, rerun the last two commands. The [verification guide](verification/README.md#optional-workspace-checks)
also covers running these Markdown checks on other systems.

### Planned Windows development tools

These downloads follow the [Release 1 architecture](brain/Plans/Architecture.md).
The first build milestone will establish supported versions and build commands.

| Tool | Purpose | How to get it |
| --- | --- | --- |
| [Jacket](https://github.com/matteopolak/jacket/releases) | Independent Jai toolchain used in the [initial Windows check](brain/Jai%20toolchain.md) | Extract the Windows archive for your CPU. Add the directory containing `jaic` to `PATH` and run `jaic --version`. |
| [SDL3](https://github.com/libsdl-org/SDL/releases) | Window creation and input | Choose the `SDL3-devel` package for your Windows toolchain. |
| [Vulkan SDK](https://vulkan.lunarg.com/sdk/home) | Vulkan development and validation | Select Windows and follow the SDK setup guide. Run `vulkaninfo --summary` to check which devices are available. |
| [DirectX Shader Compiler (DXC)](https://github.com/microsoft/DirectXShaderCompiler/releases) | Compile HLSL to SPIR-V for Vulkan and DXIL for Direct3D 12 | Check the Vulkan SDK for `dxc` or download the Windows binary. Verify [SPIR-V support](brain/Shader%20compiler.md) before using it. |
| [Windows SDK](https://learn.microsoft.com/en-us/windows/apps/windows-sdk/downloads) | Direct3D 12 headers and libraries for milestone 9 | On Windows, run the stable SDK installer. |

## Release 1

| If you want to | Read |
| --- | --- |
| Understand the library and release criteria | [Product specification](brain/Plans/Specification.md) |
| Follow a frame and see what each backend owns | [Architecture](brain/Plans/Architecture.md) |
| Inspect the nine milestones and their tickets | [Release backlog](brain/Plans/Backlog.md) |
| Start or resume authorized development | [Agent prompt](brain/Plans/Start.md) |

## Workspace

Open [the project index](brain/Index.md) or open the `brain` folder as an
Obsidian vault and select [Dashboard](brain/Dashboard.base). The task notes
hold live status and evidence. The backlog defines the release scope.

See the [verification guide](verification/README.md) for workspace checks.
