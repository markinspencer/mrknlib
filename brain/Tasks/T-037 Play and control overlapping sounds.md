---
status: Complete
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

- [x] Compare captured output for known tones, silence, independent volume changes and stopping one of two voices. Check duration and channel behavior.
- [x] Close with playback active and release a clip in use. Verify safe shutdown, responsive input and no stale playback handle affecting the next sound.

## Context

[Release backlog](../Plans/Backlog.md) · [Specification](../Plans/Specification.md) · [Architecture](../Plans/Architecture.md)

## Human input

## Checkpoint

Independent playback and drawing checks passed on 8a3dac9. All three branches are integrated, with no devices held or findings open.

## Progress and verification

### Playback and release

The three worker branches supplied voice control (`102c6d5`),
waveform checks (`51bc7cf`) and the drawing fixture and example
(`d0aa12a`). See [playback and volume](../../modules/mrknlib/README.md#playback-and-volume),
the [sound example](../../examples/sound.jai) and the
[Windows procedure](../../verification/scenarios/playback.md).
Proof and commands are under `verification/runs/T-037/` in
`voices/`, `signals/` and `playback/` in the respective worktrees.

- Each play queues a copy of the clip on its own SDL stream.
  A caller can immediately release the clip. Gain is linear from
  zero through one. The device may still have buffered samples
  when the voice finishes. Starting another play, addressing
  that voice or closing audio frees a finished stream. There is
  no requirement to poll every frame.
- The test routed original samples to the SDL disk playback
  device at 44,100 Hz stereo S16LE. Ten phases covered silence,
  independent gain, overlap, stopping one voice, mute and
  restore, stopping both and closing while active. One changed
  gain left the other voice at full amplitude. After restart a
  22,050 Hz mono source produced 17,640 equal stereo frames at
  630 Hz for 400 ms between silent intervals. All 21 corrupted
  cases failed and all three valid controls passed.
- With another SDL output kept open, closing during playback
  yielded 4,096 silent frames twice. The intervening play reached
  the requested half gain. The final fixture rejects all three
  stale handles while a new voice plays. Resetting the voice
  counter on a disposable copy failed on the first old handle.
- Eight cycles each released a clip with 33 active voices, stopped
  17 and closed with 16 playing. Both Jai and SDL allocation
  counters returned to zero. The counts stayed level through
  192 completions without caller queries. Denied stream and data
  allocations returned zero voices with errors and allowed retry.
- In the example, A and D toggle two copies of a WAV. V switches
  between quarter and eighth gain. A targeted replay confirmed
  the mixed levels and both stop operations. Sixteen replay
  captures and three unmodified views matched all 115,200 pixels
  each, including input with output unavailable.

### Independent review

Both reviewers signed off on
`8a3dac9909df0f0334f2d30a9ff336f86ec2fe99` against
`d8ecd5e`. Commands and proof are in `verification/runs/T-037/`.

- review_play_window, `native/verdict.txt`, PASS.
  The supplied procedure produced full overlap from frame 17,408
  to 60,416 exclusive. The two draws and the Space response fell
  between 25,600 and 52,224. Both Vulkan presents succeeded
  and matched all 96,000 pixels each. The pads responded to
  targeted input with sound, a missing file and missing output.
  The T-036 guide and separate device failure, shared ownership,
  588 clip, WASAPI restart, window, clear, pointer, input, batching
  and camera checks passed. No Vulkan validation warnings.
- review_play_signal, `waveform/verdict.txt`, PASS.
  The independent output included 12,288 silent frames around
  reopen and 6,144 silent frames after a second active close
  before a separate caller supplied an 8,192-frame marker.
  Twelve lengths and source rates from 8,000 to 192,000 Hz
  came within one frame of the expected duration. The cases
  included one-sample tails and 48,001 Hz stereo. Independent
  gain, channel polarity, clipping and silence passed.
- The clean and external builds, missing import, privacy, board,
  documentation links and all 15 workspace tests passed.

Only the synthetic mix was captured through the SDL disk driver.
WASAPI was opened without tones. No system recording or audible
listening test was used. Device absence was simulated and the
input was directed to the test windows. General Jai array growth
has the same allocation limitation as T-036. Each play copies
the samples, so the cost scales with clip length and overlap.
