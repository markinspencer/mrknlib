---
status: In progress
priority: Normal
milestone: M8 Audio
depends_on: [T-035]
owner: Optional audio team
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

Begin from M7 approval on main 61d2aed. sound_device owns the
public API, device and clip lifetime in mrkn-r1-a on codex/t036-audio.
sound_wave owns bounded WAV decoding and checks in mrkn-r1-b on
codex/t036-wave. sound_checks owns the fixtures and Windows guide in
mrkn-r1-c on codex/t036-audio-check. Verify open, close, reopen and
known sample data. Prove rendering and input during output failure.
Serialize physical output and desktop work and obtain fresh review
of the combined revision. Playback belongs to T-037.

## Progress and verification
