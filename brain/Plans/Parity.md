# Raylib feature parity tracker

**765 reference functions.** The tables show for each function of raylib 6.2 what a Jai program calls instead and
whether that works today. A call keeps raylib's name in lower case with underscores. The endings `V`, `Rec`, `Ex`
and `Pro` go away, so several functions can share one call with different forms.

[Product goal](Specification.md) · [Roadmap](Roadmap.md) · [Release 3 and 4 work](Release-3-4.md) · [Recount the inventory](Parity/Audit.md)

## What Jai might supply

The [Jai library audit](Parity/Jai.md) assigns a first step to every function and supporting group. It identifies where to check for an existing operation, where to adapt a primitive and where mrknlib owns the behavior. Start with the [source register](Parity/Jai-sources.md) for first-party examples, tutorial leads and unresolved questions.

No current official Jai module match is confirmed. The states below describe mrknlib and Jai on the recorded toolchain. Keep proposed reuse separate from the totals.

## Find a feature

Open a category and search for the exact raylib name. Each row names the call, its state, the release that answers for the full check, and what is missing. The [module guide](../../modules/mrknlib/README.md) explains the calls with examples.

| Area | Functions | Both | Vulkan | Jai | Later |
| --- | ---: | ---: | ---: | ---: | ---: |
| [Core, input, gestures and cameras](Parity/Core.md) | 221 | 176 | 17 | 23 | 5 |
| [2D shapes and collisions](Parity/Shapes.md) | 75 | 75 | 0 | 0 | 0 |
| [Images, textures and colors](Parity/Textures.md) | 125 | 110 | 7 | 2 | 6 |
| [Fonts, Unicode and strings](Parity/Text.md) | 59 | 11 | 0 | 3 | 45 |
| [3D models, animation and collision](Parity/Models.md) | 73 | 68 | 5 | 0 | 0 |
| [Audio and streaming](Parity/Audio.md) | 66 | 14 | 0 | 0 | 52 |
| **raylib.h** | **619** | **454** | **29** | **28** | **108** |
| [Math](Parity/Math.md) | 146 | 81 | 0 | 65 | 0 |
| **Combined** | **765** | **535** | **29** | **93** | **108** |

The [supporting contracts](Parity/Support.md) track public types, callbacks, enum options, named colors, math constants and 32 format switches separately. They do not count as functions.

## Coverage rules

| State | What a developer can rely on |
| --- | --- |
| Both | The call works on Vulkan and on Direct3D 12. The note names what is missing. |
| Vulkan | The call works on Vulkan. On Direct3D 12 it returns an error that says so, and changes nothing. [#110](https://github.com/markinspencer/mrknlib/issues/110) adds what R3 and R4 lack there, and [#123](https://github.com/markinspencer/mrknlib/issues/123) what R6 lacks. |
| Later | There is no such call yet. It comes with the release in the next column. The note says what it has to do, or what to use until then. |
| Jai | Jai or one of its modules has it already, so mrknlib adds no call. |
| Left out | Not planned, with the reason in the note. No function is left out. |

A state says what works, not that a review is done. **Verified** means more. A reviewer reproduced the behavior from
the documented Jai example on both renderers, and the note links that review. No function is verified under its present
name. The [R2 review](https://github.com/markinspencer/mrknlib/issues/93) covered `BeginDrawing`, `GetTime` and `GetFPS`
under the names of that time, and these calls have changed since. The [named colors](Parity/Support.md#named-colors)
are verified.

- A call that can fail returns the reason after its result, for example `ok, error` or `texture, error`. The tables
  mention only other results.
- What a call does differently than in raylib stands in its guide, which the page links. A difference that no guide
  names is a mistake. Please report it.
- `Both` rests on the [checks](../../verification/README.md) of both renderers. Where a check ran in one build only or
  a device was missing, the page says so.
- Several rows can share a call. Each form needs its own check. A row is a lookup unit, not an estimate of effort.
- The [task board](https://github.com/markinspencer/mrknlib/issues?q=is%3Aissue%20label%3Atask) records the work itself.

## Find the release responsible

| Release | Rows | Responsibility |
| --- | ---: | --- |
| [R2](Release-2.md#what-counts-toward-parity) | 7 | Frame begin and end, four timing functions and default font access. Additional R2 work supplies named colors and parts of later rows. |
| R3 | 333 | 187 core operations and all 146 math functions. |
| R4 | 211 | 18 core drawing operations, 75 shapes and 118 image and texture operations. |
| R5 | 64 | 58 text operations and six image text operations. |
| R6 | 79 | Five core 3D or shader operations, one cubemap loader and 73 model operations. |
| R7 | 66 | All sound, music, stream and processor operations. |
| R8 | 5 | Four stereo operations and separate buffer presentation. PEP, KTX, ASTC, PKM and PVR also target R8. They count as format switches only. Recheck the entire inventory at the final review. |

## Record a result

1. Name the public call with its parameters in the row, and what is still missing. The commits name the ticket.
2. Add a small standalone example and a repeatable check with independent expected output, an edge case and a failure that the check detects. Use the group's suggested example where applicable.
3. Link the review record in the last cell. Include the revision, compiler and module versions, commands, fixtures, expected and observed results, limitations and reviewer. Inspect rendered output on Vulkan and Direct3D 12. New R4 drawing gets its Direct3D 12 part [with #110](Release-3-4.md#release-checks). Use the actual public result for nonvisual behavior, such as a time interval, transformed point or captured audio.
4. A row counts as verified only after the entire behavior passes. Remove the review link again when code or evidence changes. Refresh the totals and run the [inventory check](Parity/Audit.md). Review linked evidence separately.
5. At R8, require all 765 rows and every supporting contract on the same reviewed Windows candidate. Missing devices or untested variants leave the corresponding work open. A future raylib release needs a separate comparison.

## Reference versions

The reference is [raylib 6.2](https://github.com/raysan5/raylib/releases/tag/6.2), commit `02566453880e06bec97f5b8160fa6fe1e98397ca`. The tables describe the module beside them. The [inventory check](Parity/Audit.md) compares both.

The inventory follows [raylib.h](https://github.com/raysan5/raylib/blob/02566453880e06bec97f5b8160fa6fe1e98397ca/src/raylib.h), [raymath.h](https://github.com/raysan5/raylib/blob/02566453880e06bec97f5b8160fa6fe1e98397ca/src/raymath.h) and [config.h](https://github.com/raysan5/raylib/blob/02566453880e06bec97f5b8160fa6fe1e98397ca/src/config.h). Count public C functions once in declaration order. Aliases and C++ operators for the same behavior share the underlying check. The Windows target, exclusions and game development boundary are in the [specification](Specification.md#what-parity-means).
