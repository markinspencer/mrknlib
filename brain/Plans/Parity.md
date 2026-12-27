# Raylib feature parity tracker

**765 reference functions.** The table tracks current coverage. The planning comparison against the library at `f8eecb8` found 31 mapped calls or expressions, 85 partial matches and 649 gaps. The [Release 1 review](https://github.com/markinspencer/mrknlib/issues/42) verifies the existing library under its own requirements.

[Product goal](Specification.md) · [Roadmap](Roadmap.md) · [Release 3 and 4 work](Release-3-4.md) · [Recount the inventory](Parity/Audit.md)

## What Jai might supply

The [Jai library audit](Parity/Jai.md) assigns a first step to every function and supporting group. It identifies where to check for an existing operation, where to adapt a primitive and where mrknlib owns the behavior. Start with the [source register](Parity/Jai-sources.md) for first-party examples, tutorial leads and unresolved questions.

No current official Jai module match is confirmed. Coverage below describes mrknlib and its documented caller expressions on the recorded toolchain. Keep proposed reuse separate from the coverage totals.

## Find a feature

Open a category and search for the exact raylib name. Each row records current coverage, the release responsible for full verification and the behavior a caller needs. Use the [public module guide](../../modules/mrknlib/README.md) for working Jai calls.

| Area | Functions | Missing | Partial | Mapped | Verified |
| --- | ---: | ---: | ---: | ---: | ---: |
| [Core, input, gestures and cameras](Parity/Core.md) | 221 | 58 | 64 | 96 | 3 |
| [2D shapes and collisions](Parity/Shapes.md) | 75 | 37 | 13 | 25 | 0 |
| [Images, textures and colors](Parity/Textures.md) | 125 | 14 | 14 | 97 | 0 |
| [Fonts, Unicode and strings](Parity/Text.md) | 59 | 44 | 11 | 4 | 0 |
| [3D models, animation and collision](Parity/Models.md) | 73 | 62 | 10 | 1 | 0 |
| [Audio and streaming](Parity/Audio.md) | 66 | 58 | 6 | 2 | 0 |
| **raylib.h** | **619** | **273** | **118** | **225** | **3** |
| [Math](Parity/Math.md) | 146 | 0 | 0 | 146 | 0 |
| **Combined** | **765** | **273** | **118** | **371** | **3** |

The [supporting contracts](Parity/Support.md) track public types, callbacks, enum options, named colors, math constants and 32 format switches separately. An operation that accepts only one of several required formats is still partial. These requirements do not inflate the function count.

## Coverage rules

| Coverage | What a developer can rely on |
| --- | --- |
| Missing | No corresponding public behavior identified. Private helpers and experiments do not qualify. |
| Partial | An existing call covers a subset. The row identifies what the caller still needs. |
| Mapped | A credible public call or direct Jai expression exists. Equivalence still needs review. |
| Verified | A reviewer reproduced the behavior from the documented Jai example on the supported targets. The row links to that evidence. |

Coverage describes reference behavior. The [task board](https://github.com/markinspencer/mrknlib/issues?q=is%3Aissue%20label%3Atask) records work status. Several rows may share a Jai call. For example, `draw_rectangle` can accept dimensions supplied separately or taken from a vector. Each variant needs its own check. A row is a lookup unit, not an estimate of effort.

## Find the release responsible

| Target | Rows | Responsibility |
| --- | ---: | --- |
| [R2](Release-2.md#what-counts-toward-parity) | 7 | Frame begin and end, four timing functions and default font access. Additional R2 work supplies named colors and parts of later rows. |
| R3 | 333 | 187 core operations and all 146 math functions. |
| R4 | 211 | 18 core drawing operations, 75 shapes and 118 image and texture operations. |
| R5 | 64 | 58 text operations and six image text operations. |
| R6 | 79 | Five core 3D or shader operations, one cubemap loader and 73 model operations. |
| R7 | 66 | All sound, music, stream and processor operations. |
| R8 | 5 | Four stereo operations and separate buffer presentation. PEP, KTX, ASTC, PKM and PVR also target R8. They count as format switches only. Recheck the entire inventory at the final review. |

## Record a result

1. Link the implementation ticket from the relevant row. Name the public Jai call, arguments or documented recipe. Preserve the reference name and the remaining gap when only a subset works.
2. Add a small standalone example and a repeatable check with independent expected output, an edge case and a failure that the check detects. Use the group's suggested example where applicable.
3. Link the review record in the last cell. Include the revision, compiler and module versions, commands, fixtures, expected and observed results, limitations and reviewer. Inspect rendered output on Vulkan and Direct3D 12. New R4 drawing gets its Direct3D 12 part [with #110](Release-3-4.md#release-checks). Use the actual public result for nonvisual behavior, such as a time interval, transformed point or captured audio.
4. Mark the row Verified only after the entire behavior passes. Reopen stale rows when code or evidence changes. Refresh the totals and run the [inventory check](Parity/Audit.md). Review linked evidence separately.
5. At R8, require all 765 rows and every supporting contract on the same reviewed Windows candidate. Missing devices or untested variants leave the corresponding work open. A future raylib release needs a separate comparison.

## Reference versions

The baseline compares the public mrknlib module at `f8eecb8` with [raylib 6.2](https://github.com/raysan5/raylib/releases/tag/6.2), commit `02566453880e06bec97f5b8160fa6fe1e98397ca`. The public module matches the audited Release 1 source at `761be08`.

The inventory follows [raylib.h](https://github.com/raysan5/raylib/blob/02566453880e06bec97f5b8160fa6fe1e98397ca/src/raylib.h), [raymath.h](https://github.com/raysan5/raylib/blob/02566453880e06bec97f5b8160fa6fe1e98397ca/src/raymath.h) and [config.h](https://github.com/raysan5/raylib/blob/02566453880e06bec97f5b8160fa6fe1e98397ca/src/config.h). Count public C functions once in declaration order. Aliases and C++ operators for the same behavior share the underlying check. The Windows target, exclusions and game development boundary are in the [specification](Specification.md#what-parity-means).
