---
status: Complete
priority: Normal
milestone: Project setup
depends_on: [T-048]
question:
reviewer:
---

## Outcome

A future agent starting Release 1 can install and verify the Windows dependencies
before writing library code.

## Scope

Update the [launch prompt](../Plans/Start.md) only. Keep setup within T-005.
Leave the current machine, implementation tickets and library untouched.

## Acceptance checks

- [x] Verify that the copied launch message covers the required tools, setup checks and recovery from missing prerequisites.
- [x] Confirm that reading the prompt does not start work and that the 39 release tickets and nine reviews remain unchanged.
- [x] Check the documentation links, board and workspace tests.

## Context

The [dependency guide](../../README.md#dependencies-and-downloads) supplies download
links and workspace commands. The compiler notes describe a previously observed
difference between DXC installations.

## Human input

## Progress and verification

Baseline `c1e102d` passed the task checker and 15 tests.

The copied message includes Python, the pinned requirements and all five
Windows tool groups from the README. Its setup step covers existing installs,
missing dependencies, required permissions and output checks in a fresh shell.

The independent prompt reviewer verified tree
`af55c9a4166e9328b4a17bd522734036d07cf813` before closure, including the
SDL3 package selection and explicit DXC path checks. No findings remain.

The board checker accepted 47 notes. All 15 tests passed and 211 internal
links resolved. All 39 release tickets remained Ready, with nine review gates.
This checks the instructions only. No installs or development ran.
