---
status: In progress
priority: High
milestone: M1 Window, input and drawing
depends_on: [T-004]
owner: Windows toolchain
question:
reviewer:
---

## Outcome

A developer can import mrknlib into a separate program and rebuild it from a clean checkout.

## Scope

Define the Jai module, minimal consumer and documented build entry point. Identify the Windows compiler, bindings and SDK versions available for the first build. Do not bundle proprietary tools or claim untested support.

## Acceptance checks

- [ ] From a clean copy on Windows, follow the documented prerequisites and one build command. Launch a separate consumer that imports the module and exits successfully.
- [ ] Repeat from a directory containing a space. With a missing prerequisite, verify a useful diagnostic and a failing exit code.
- [ ] Record the tested Windows configuration and tool versions. Keep machine paths and build products out of Git.

## Context

[Release backlog](../Plans/Backlog.md) · [Specification](../Plans/Specification.md) · [Architecture](../Plans/Architecture.md)

## Human input

## Checkpoint

Release 1 is authorized through T-045 for local Windows development only.
The coordinator owns the board and integration on main. Baseline 5cf56e8
was clean. T-004 passed and no earlier release work was active.

The setup worker owns dependency installation and disposable probes in
mrkn-r1-a. Two read-only assignments cover the Jai build design and
dependency distribution. Keep library implementation on hold until the
fresh-shell checks in Start pass. Then build the separate consumer, verify
clean and spaced paths and a missing prerequisite, and review the result.
Keep setup receipts in verification/runs/T-005 locally.

## Progress and verification

- Windows x64, build 26200. Installed per-user Python 3.14.11 and PyYAML
  6.0.3 in the verification environment. From the root, run the README
  board and unittest commands. The setup worker and coordinator each
  verified 49 valid notes and 15 passing tests. Local evidence is in
  `verification/runs/T-005/setup/python-checks.txt`.
