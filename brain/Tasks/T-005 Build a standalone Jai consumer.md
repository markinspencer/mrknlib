---
status: Ready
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

- [ ] From a clean copy on Windows, follow the documented prerequisites and one build command. Launch a separate consumer that imports the module and exits successfully.
- [ ] Repeat from a directory containing a space. With a missing prerequisite, verify a useful diagnostic and a failing exit code.
- [ ] Record the tested Windows configuration and tool versions. Keep machine paths and build products out of Git.

## Context

[Release backlog](../Plans/Backlog.md) · [Specification](../Plans/Specification.md) · [Architecture](../Plans/Architecture.md)

## Human input

## Checkpoint

## Progress and verification
