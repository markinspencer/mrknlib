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

The [[Plans/API-2D|2D]] and [[Plans/API-3D|3D interfaces]] have the shape of raylib's and are finished on both renderers.
[[Plans/Release-3-4|Release 3 and Release 4]] and [[Plans/Release-6|Release 6]] record how.
The [[Plans/Roadmap#Performance after 3D|performance after 3D]] is finished too.
[[Plans/Release-5-8|Release 5, 7 and 8]] added [[Plans/API-Text|text]], [[Plans/API-Audio|audio]] and the rest, and ended with a review of the whole library.
[[Plans/Speed|Speed beside raylib]] compares both renderers with raylib 6.2 and names the causes of slower results.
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
