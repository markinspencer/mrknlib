# Project workspace

## Tasks

[GitHub Issues](https://github.com/markinspencer/mrknlib/issues?q=is%3Aissue%20label%3Atask) holds the task records.
Open [human decisions](https://github.com/markinspencer/mrknlib/issues?q=is%3Aissue%20is%3Aopen%20label%3A%22status%3A%20needs%20input%22),
[milestones](https://github.com/markinspencer/mrknlib/milestones) or [new reports and requests](https://github.com/markinspencer/mrknlib/issues/new/choose).
Only a user instruction starts work. The [coordination guide](../tools/workflow.md)
covers assignment, review and recovery.

## Project memory

Keep one linked note per topic. Record what changed a decision, the evidence and how to
check it again. Keep task progress on the corresponding GitHub issue.

### mrknlib

Start with the [[Plans/Roadmap|library roadmap]] and [[Plans/Parity|raylib feature tracker]].
The target is Windows parity with raylib 6.2 and its bundled raymath before game development.
Use the [[Plans/Parity/Jai|Jai library audit]] before implementing a capability. Official Jai is the target. Jacket is temporary.

The current work is [[Plans/Release-3-4|Release 3 and Release 4]], with 2D drawing on Vulkan first.
It builds the [[Plans/API-2D|interface for 2D programs]] in the shape of raylib's.
[[Plans/Roadmap#What comes after 2D|3D follows on the same path]], with the [[Plans/API-3D|interface for 3D programs]]
and the [[Plans/Release-6|plan for Release 6]]. Then comes the performance work.
Open the [[Plans/Release-2|Vulkan first project]], [[Plans/Release-2b|Direct3D 12 and performance follow-up]],
[[Plans/Mesh-storage|static mesh storage]] and [[Plans/API-review|API review]].
Planning does not start implementation.

Release 1 passed its [Windows review](https://github.com/markinspencer/mrknlib/issues/42).
Open the [[Plans/Specification|product specification]], [[Plans/Architecture|architecture]],
[[Plans/Backlog|Release 1 backlog]] or [[Plans/Start|Release 1 prompt]].

The following notes record earlier local tests. Check them against the current host.

- [[Jai toolchain|Find the Jai compiler and check what ran]]
- [[Shader compiler|Choose a shader compiler for DXIL and SPIR-V]]
- [[Renderer storage|Keep GPU resource records valid between frames]]
- [[Benchmark verification|Choose when to run a full benchmark comparison]]
- [[Windows verification|Prepare Windows fixture and pointer checks]]
