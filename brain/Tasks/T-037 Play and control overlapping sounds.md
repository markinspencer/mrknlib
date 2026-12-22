---
status: In progress
priority: Normal
milestone: M8 Audio
depends_on: [T-036]
owner: Short sound playback team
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

Begin from verified output and clips on main d503ac8. play_api
owns voice control and lifetime in mrkn-r1-a on codex/t037-voices.
play_signals owns the generated tones, output analysis and guide in
mrkn-r1-b on codex/t037-signals. play_fixture owns public callers,
drawing and input in mrkn-r1-c on codex/t037-playback. Capture only
synthesized output on isolated devices. Verify the mixed signal,
shutdown and restart, including input while playing. Obtain fresh
review of the combined result.

## Progress and verification
