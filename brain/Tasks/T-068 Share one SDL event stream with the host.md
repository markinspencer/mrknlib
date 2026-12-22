---
status: Ready
priority: High
milestone: M11 Developer experience
depends_on: [T-083]
owner:
question:
reviewer:
---

## Outcome

Keep gamepad, wheel and relative motion events available to a host that also wants mrknlib's input snapshot and close handling.

## Scope

Support a single event reader with an optional SDL integration path. Make ordinary polling one obvious call that needs no event callbacks or SDL imports. Specify who drains the queue, when edges reset, event lifetime, window filtering and how to avoid mixing modes. Keep SDL-specific types out of the common drawing interface.

## Acceptance checks

- [ ] Replay the same ordered sequence through the minimal library-managed loop and a separate host. Include two taps in one poll, repeat, focus loss, mouse buttons and movement. Verify counts and held state match and edges reset once per poll.
- [ ] Deliver wheel, relative motion and gamepad add, button and remove events. Show the host receives each event once in order while mrknlib updates its own state. Verify unrelated window events cannot close the active window.
- [ ] Check resize, minimize, restore, quit and reopen with host audio and gamepad subsystems active. Confirm normal polling still works on both renderers. Distinguish injected events from physical-device checks.

## Context

[Release 2](../Plans/Release-2.md) · [API and performance review](../Plans/API-review.md) · [Input checks](../../verification/scenarios/input.md) · [Window checks](../../verification/scenarios/window.md) · [Playback checks](../../verification/scenarios/playback.md)

## Human input

## Checkpoint

## Progress and verification
