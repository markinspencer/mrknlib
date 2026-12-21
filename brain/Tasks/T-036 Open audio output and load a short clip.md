---
status: Ready
priority: Normal
milestone: M8 Audio
depends_on: [T-035]
owner:
question:
reviewer:
---

## Outcome

A caller can initialize optional audio and load a small sound without affecting rendering.

## Scope

Define device ownership, sample format, conversion and cleanup. Begin with a known PCM WAV fixture. Keep the device adapter replaceable.

## Acceptance checks

- [ ] Open, close and reopen output. Verify a fixture of known frames, channels and sample rate, and reject truncated input cleanly.
- [ ] Exercise missing output hardware. Report the audio failure while the drawing example continues to present and accept input.

## Context

[Release backlog](../Plans/Backlog.md) · [Specification](../Plans/Specification.md) · [Architecture](../Plans/Architecture.md)

## Human input

## Checkpoint

## Progress and verification
