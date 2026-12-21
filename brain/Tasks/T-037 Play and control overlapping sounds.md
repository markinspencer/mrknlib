---
status: Ready
priority: Normal
milestone: M8 Audio
depends_on: [T-036]
owner:
question:
reviewer:
---

## Outcome

A user can play, stop and adjust short overlapping effects while drawing.

## Scope

Define clip and playback handles, volume, completion and safe resource release. Defer music streaming and spatial sound.

## Acceptance checks

- [ ] Compare captured output for known tones, silence, independent volume changes and stopping one of two voices. Check duration and channel behavior.
- [ ] Close with playback active and release a clip in use. Verify safe shutdown, responsive input and no stale playback handle affecting the next sound.

## Context

[Release backlog](../Plans/Backlog.md) · [Specification](../Plans/Specification.md) · [Architecture](../Plans/Architecture.md)

## Human input

## Checkpoint

## Progress and verification
