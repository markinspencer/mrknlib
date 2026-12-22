---
status: Ready
priority: High
milestone: M11 Developer experience
depends_on: [T-064]
owner:
question:
reviewer:
---

## Outcome

A developer can pass an image file to the public texture loader and use it immediately in an external project.

## Scope

Extend `load_texture` to PNG and JPEG. Preserve BMP and raw RGBA uploads. Define supported encodings, row orientation, color conversion, alpha, size limits and asset path rules. Record fixture rights and dependency setup. General image editing remains in R4.

## Acceptance checks

- [ ] Use an asymmetric PNG with transparent, translucent and opaque pixels. Compare decoded channels, orientation and compositing against known pixels over two backgrounds. Keep the existing BMP and stride checks.
- [ ] Check an independent JPEG reference with color patches and an opaque alpha channel. Fix error bounds before comparison. Explain any differences due to decoding. Inspect actual sprites on both renderers.
- [ ] Try a missing file, truncated data, an invalid signature and unsupported dimensions. Return an actionable diagnostic and no live handle. Reload a corrected asset without restarting the window.
- [ ] Move the sample package and run with unrelated files of the same name in the working directory. Verify the intended images, release while queued and a clean reopen. Update the texture tracker with the exact subset covered.

## Context

[Release 2](../Plans/Release-2.md) · [Parity tracker](../Plans/Parity.md) · [Textures](../../verification/scenarios/textures.md) · [Sprites](../../verification/scenarios/sprites.md) · [External caller](../../verification/scenarios/first-use.md)

## Human input

## Checkpoint

## Progress and verification
