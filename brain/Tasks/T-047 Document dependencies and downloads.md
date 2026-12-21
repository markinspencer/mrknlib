---
status: Complete
priority: Normal
milestone: Project setup
depends_on: [T-046]
question:
reviewer:
---

## Outcome

Readers can set up workspace checks and find the planned library tools by platform.

## Scope

Update the [README](../../README.md#dependencies-and-downloads). Keep the existing
requirements, verification tools and product roadmap unchanged.

## Acceptance checks

- [x] Check download links against the publishers and distinguish current requirements from future tools.
- [x] Run the documented Windows setup in a fresh copy and verify the board and tests.
- [x] Check the macOS and Linux instructions against the verification guide and record platform gaps.

## Context

The release is still in planning. Workspace checks use Python and PyYAML.

## Human input

## Progress and verification

The baseline at `1965f05` passed the board check and 15 regression tests.

All nine external download links returned HTTP 200. The publishers listed
platform archives for Jacket and SDL3, a macOS MoltenVK package, and DXC builds
for Windows and Linux. The README distinguishes planned tools from the
dependencies in `verification/requirements.txt`.

A fresh Windows export ran the PowerShell block with Python 3.14.3 and PyYAML
6.0.3. The default Ubuntu 24.04 WSL installation lacked ensurepip, so the
guide now covers that prerequisite. A temporary Python 3.12.16 distribution
in Ubuntu ran the complete Unix block with PyYAML 6.0.3. Both runs accepted
47 board notes and passed 15 tests. The temporary environments were removed.

The Unix paths match the verification guide. Native macOS execution and the
future library build remain unverified. No project requirements changed.
