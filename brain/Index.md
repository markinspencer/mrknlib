# Project workspace

## Tasks

Open the [[Dashboard.base|task board]], [[Dashboard.base#Needs human input|decisions and reviews]]
or [[Dashboard.base#All tasks|all tasks]]. Each card opens its Markdown note.

Use **New** in the Ready column for a quick draft. For the full form, duplicate
[[Tasks/Template|the task template]] inside `Tasks` and rename the copy with the next ID
and a short title, such as `T-001 Export a report`. Fill in the outcome, scope and checks.
Moving a card changes its status. Tell the agent which goal or tasks to start.

## Project memory

Keep one linked note per topic. Record what changed a decision, the evidence and how to
check it again. Keep task progress on the corresponding card.

### mrknlib

Start with the [[Plans/Roadmap|library roadmap]] and [[Plans/Parity|raylib feature tracker]].
The target is Windows parity with raylib 6.2 and its bundled raymath before game development.
Use the [[Plans/Parity/Jai|Jai library audit]] before implementing a capability. Official Jai is the target. Jacket is temporary.

Open the [[Plans/Release-2|Release 2 backlog]] and [[Plans/API-review|API review]].
Planning does not start implementation.

Release 1 passed its [[Tasks/T-045 Review the Windows release|Windows review]].
Open the [[Plans/Specification|product specification]], [[Plans/Architecture|architecture]],
[[Plans/Backlog|Release 1 backlog]] or [[Plans/Start|Release 1 prompt]].

The following notes record earlier local tests. Check them against the current host.

- [[Jai toolchain|Find the Jai compiler and check what ran]]
- [[Shader compiler|Choose a shader compiler for DXIL and SPIR-V]]
- [[Renderer storage|Keep GPU resource records valid between frames]]
