---
status: Complete
priority: High
milestone: M1 Window, input and drawing
depends_on: [T-004]
owner:
question:
reviewer:
---

## Outcome

A developer can import mrknlib into a separate program and rebuild it from a clean checkout.

## Scope

Define the Jai module, minimal consumer and documented build entry point. Identify the Windows compiler, bindings and SDK versions available for the first build. Do not bundle proprietary tools or claim untested support.

## Acceptance checks

- [x] From a clean copy on Windows, follow the documented prerequisites and one build command. Launch a separate consumer that imports the module and exits successfully.
- [x] Repeat from a directory containing a space. With a missing prerequisite, verify a useful diagnostic and a failing exit code.
- [x] Record the tested Windows configuration and tool versions. Keep machine paths and build products out of Git.

## Context

[Release backlog](../Plans/Backlog.md) · [Specification](../Plans/Specification.md) · [Architecture](../Plans/Architecture.md)

## Human input

## Checkpoint

Release 1 is authorized through T-045 for local Windows development only.
The module, separate example, build instructions and verification guide
passed at eceee5f. Workers released their assignments. The coordinator
owns the board and integration on main.

## Progress and verification

- Windows x64, build 26200. Installed per-user Python 3.14.11 and PyYAML
  6.0.3 in the verification environment. From the root, run the README
  board and unittest commands. The setup worker and coordinator each
  verified 49 valid notes and 15 passing tests. Local evidence is in
  `verification/runs/T-005/setup/python-checks.txt`.
- The fresh shell used Jacket 0.47.0, MSVC 14.44.35207 and Windows SDK
  10.0.26100.0. Dot-source `verification/runs/T-005/setup/toolchain.ps1`
  on this machine. The Jai SDL3 probe returned event code 972, reported
  version 3.4.22 for both bindings and runtime and loaded the matching
  x64 VC DLL. Setting LIB alone selected the bundled static library.
  Scope JAIC_NATIVE_LIBS to the VC library directory for the DLL build.
- The Vulkan SDK 1.4.370.0 core provides validation and the import library.
  Jacket bindings use header 371 and request vulkan.lib. A local copy of
  vulkan-1.lib under that name linked successfully. The loader query passed.
  `vulkaninfo --summary` found a GeForce RTX 2060 with driver 610.88.
  The Windows SDK headers and D3D12 library passed a feature level 11_0
  query. Neither backend has a verified rendered frame yet.
- DXC 1.8.2502.11 from the Windows SDK produced DXIL but failed SPIR-V.
  Using the Vulkan SDK DXC 1.10.0.5607 by full path with `-E color -T ps_6_0`
  produced DXIL (2,564 bytes) and, with `-spirv`, SPIR-V (368 bytes).
  DXC dump and spirv-val passed on the fresh outputs. Keep all SDKs,
  native libraries and compiler distributions external to the checkout.
- Reproduce with the [consumer scenario](../../verification/scenarios/consumer.md).
  The build command was `jaic examples/consumer.jai -import_dir modules -exe build/consumer.exe`.
  Both clean copies, including a path with spaces, and a standalone copy
  printed `RGBA 17 83 211 255` and exited 0. The dependency file identified
  this module. Missing mrknlib exited 1 and left no executable. The explicit
  alpha probe printed `RGBA 255 3 129 0`.
- The code reviewer t005_code_review passed blobs 44511be and 223d7d1.
  Independent reviewer t005_review repeated the clean builds and the
  failure check on tree `c2dbaadd7bf3aae555de948c61de69f0b904cdac`
  and passed all six files. The coordinator reran the consumer, board
  checker and 15 tests. Local receipts are under `verification/runs/T-005/`
  in setup, consumer, docs and review. Repeat fresh dependency probes with
  `powershell.exe -NoProfile -File verification\runs\T-005\setup\verify.ps1`.
- Validation layer discovery used VK_ADD_LAYER_PATH despite a loader
  registry warning. The consumer imports VCRUNTIME140.dll. Redistribution
  without the VC runtime was outside the development build check.
