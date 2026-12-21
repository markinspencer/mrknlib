---
status: Complete
priority: Normal
milestone: M1 Window, input and drawing
depends_on: [T-005]
owner:
question:
reviewer:
---

## Outcome

A clean build produces the shader artifacts for the first rectangle.

## Scope

Select DXC by its actual capabilities. Compile vertex and fragment entry points to SPIR-V and document the binding and vertex layout. Defer DXIL to M9.

## Acceptance checks

- [x] Compile both stages from source without stale outputs and validate their SPIR-V with a validator. Record the selected compiler version.
- [x] Introduce a broken shader in a disposable input. Confirm the build identifies the stage and location and cannot use a previous artifact as success.

## Context

[Release backlog](../Plans/Backlog.md) · [Specification](../Plans/Specification.md) · [Architecture](../Plans/Architecture.md)

## Human input

## Checkpoint

Release 1, Windows. The shader command, HLSL, interface and verification
instructions passed at a2399e6. The shader worker released mrkn-r1-b.
The [interface](../../shaders/README.md) defines a 12-byte vertex with
clip coordinates at offset 0 and straight RGBA bytes at offset 8.

## Progress and verification

- Run `powershell.exe -NoProfile -File tools\build-shaders.ps1` from the root.
  The [shader scenario](../../verification/scenarios/shaders.md) includes
  the fallback and failure checks. DXC 1.10.0.5607 compiled both main
  entry points. The Windows SDK DXC 1.8.2502.11 failed the SPIR-V probe
  and was skipped when first on PATH.
- In clean and spaced copies, 14 successful invocations reproduced the
  same 608-byte vertex and 368-byte fragment modules. SPIRV-Tools v2026.5
  validated both for Vulkan 1.0. Disassembly showed the expected input,
  output and color locations. No pixels are claimed by this check.
- All 10 intended failures left neither output. Cases covered invalid
  HLSL for either stage, invalid SPIR-V, a missing validator and a DXC
  without SPIR-V support. The coordinator repeated a failed rebuild and
  confirmed the fragment diagnostic on line 1, column 37 and zero outputs.
- Independent reviewer t009_review requested a link in the verification
  guide and passed the corrected tree
  `3acdc842eb2e955a44cd41aaae6c130c46ae7a91`. The reviewer verified
  clean builds, broken inputs, tool failures, recovery, the Jai consumer,
  the board and 15 tests. Local receipts are in `verification/runs/T-009/`,
  including `checks.txt`, `broken-check.txt` and `review/`.
