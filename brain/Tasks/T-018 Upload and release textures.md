---
status: Complete
priority: Normal
milestone: M3 Textures, sprites and shapes
depends_on: [T-017]
owner:
question:
reviewer:
---

## Outcome

An application can create a texture from RGBA pixels and load a documented image format.

## Scope

Start with RGBA8 and one common format such as PNG. Define ownership, origin, row stride, filtering and safe release.

## Acceptance checks

- [x] Use an asymmetric, odd-width image. Compare each corner to known pixel values after upload using a readback or diagnostic draw.
- [x] Reject truncated input without leaks. Release a referenced texture, finish pending frames and verify stale handles cannot alias a new texture.

## Context

[Release backlog](../Plans/Backlog.md) · [Specification](../Plans/Specification.md) · [Architecture](../Plans/Architecture.md)

## Human input

## Checkpoint

Texture upload and release passed at 8c05931. T-019 must also preserve textures used by draws that have yet to be submitted.

## Progress and verification

The coordinator combined codex/t018-gpu at 8663e12, codex/t018-api
at b9cc1ec and codex/t018-checks at b0797f4. The
[example](../../examples/texture.jai) uploads RGBA8 pixels and an
original 3 by 2 BMP before the first frame. Callers own the texture
and may change the source after the call. A probe of the SDL loader
turned fully transparent input opaque. Reading the documented BMP
rows directly preserved all four channels.

The [texture scenario](../../verification/scenarios/textures.md)
matched every byte of eight GPU readbacks. The mixed-alpha BMP
had (255, 17, 3, 255) at the top left and (2, 5, 9, 254) at the
bottom right. The 24-bit top-down version skipped row padding and
set alpha to 255. The all-transparent version kept every zero.
Raw input with stride 15 matched packed pixels after overwriting
the source and 32,768 bytes of temporary storage.

The trace showed a successful upload submission, release of public
ID 5 and rejection of that ID before the fence wait. Only after the
wait succeeded did the renderer free the GPU image. Replacement ID 6
had the expected pixels. Old IDs remained invalid after resize and
restart. The three window captures matched all pixels after upload,
resize and reopen. Texture content was verified by GPU readback.

The loader rejected all 78 truncated prefixes, 24 false file sizes
and 25 malformed headers. Across 1,408 SDL allocations the process
handle count stayed at 301 and live SDL allocations returned to 359.
A failed pixel allocation reported an error. A retry worked and
shutdown left zero SDL allocations. See `api/allocation/allocation.log`
and `checks/textures.log` under `verification/runs/T-018/`.

Independent reviewers passed `8c0593156685f631e885fc2679e43c5e209b060a` with
no blocking findings. See both verdicts in the same local run folder.

- review_texture_gpu in `native/` checked the integrated Windows build,
  65 live textures, minimized uploads, 17 failure and limit probes,
  four interrupted frame probes, 82 presentations and 47 captures.
  The texture trace accounted for all seven images, 15 buffers and
  22 memory allocations. Vulkan validation was clean on the RTX 2060.
  Device loss and memory failures were simulated. An oversized texture
  hit a real device limit.
- review_texture_api in `api-review/` checked 112 valid BMPs, 133
  malformed files and 8,778 row layouts using CPU probes. On the GPU,
  16 originals and 17 replacements retained exact pixels. The external
  consumer, private name checks, task check and 15 workspace tests
  passed. Both displays used 100% scaling.
