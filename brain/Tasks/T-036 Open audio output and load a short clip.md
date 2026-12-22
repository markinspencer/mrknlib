---
status: Complete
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

- [x] Open, close and reopen output. Verify a fixture of known frames, channels and sample rate, and reject truncated input cleanly.
- [x] Exercise missing output hardware. Report the audio failure while the drawing example continues to present and accept input.

## Context

[Release backlog](../Plans/Backlog.md) · [Specification](../Plans/Specification.md) · [Architecture](../Plans/Architecture.md)

## Human input

## Checkpoint

Optional output, loading and failure recovery passed on b4e1987. All three worker branches are integrated. The device and desktop are released.

## Progress and verification

### Device and clips

The three local branches contributed the decoder (`97f4ed0`),
device and public calls (`f63b2ac`), and checks (`58bc810`).
See the [public API](../../modules/mrknlib/README.md#optional-audio)
and [Windows audio checks](../../verification/scenarios/audio.md).
Local repro commands and logs are in `verification/runs/T-036/`
under `device/`, `wave/` and `checks/`.

- A session owns one SDL audio reference and one logical playback
  device. Importing the module leaves audio closed. The Windows
  default opened through WASAPI with 48 kHz stereo F32LE and
  480 frames. Both orders of opening and closing video and audio
  worked. Existing external SDL references survived failures and
  normal close. No device or volume settings were changed.
- Loading requires an open session. A `Sound` carries a nonzero
  ID and source frame count, channels and rate. Release invalidates
  all copies. Closing frees the remaining clips. Stale IDs failed
  across reopen. Under the Jai memory debugger, 16 sessions each
  loaded 33 clips and overwrote 32 KiB of scratch memory. Each run
  had 34 live allocations before releasing 17 clips, 17 afterward
  and zero at close. SDL's own allocation count was unavailable.
- Both the default Jacket and SDL readers accepted a WAV one byte short. SDL
  with its strict settings rejected the truncation but still accepted
  a duplicate data chunk and an inconsistent byte rate. The narrow
  reader validates exact RIFF and chunk lengths, padding, complete
  frames and format consistency before converting signed 16-bit
  mono or stereo PCM to interleaved float32 at the source rate.
  The supported range is 8,000 to 192,000 Hz. A valid 64 MiB file
  passed and one two bytes larger failed before a file allocation.
- The generated 8 kHz mono input has four frames. The 44.1 kHz
  stereo input has three. The decoder matched the signed extremes,
  one negative step, zero and different left and right values.
  A controlled channel swap and incorrect normalization each failed.
  The decoder recovered after denied input and sample allocations.
  Two hundred malformed input, retry and release cycles balanced.

### Independent review

Both reviewers passed the combined revision
`b4e1987232b3622b6f6c0948b4fe617e825cc913`
against `b586c1c`. Reproduction commands, exact inputs and logs
are in the two review folders under `verification/runs/T-036/`.

- review_sound_output, `native/verdict.txt`, PASS.
  With an invalid driver and separately with SDL unable to open
  a disk output, the public fixture reported an error and kept
  presenting on Vulkan. Each of the two 400 by 240 captures matched
  all 96,000 pixels. A Space event targeted to the fixture changed
  the rectangle from blue at (100, 120) to orange at (300, 120).
  Validation reported no hazards. Default WASAPI recovered.
  Stress covered 588 clips per run, 12 fresh sessions and three
  alongside existing SDL users. The allocation count fell from
  50 to 34 after partial release and to zero on close. The unchanged
  consumer passed before a separate diagnostic build inspected the
  private samples and device lifetime.
- review_sound_wave, `offline/verdict.txt`, PASS.
  All 65,536 signed 16-bit values matched the expected float32
  bytes on an asymmetric 48,001 Hz stereo input. Five valid inputs
  covered the rate limits, Unicode filenames, odd padding and the
  file size boundary. All 162 negative cases returned empty clips
  without outstanding decoder allocations.
- Clean builds, external consumer, missing module, qualified
  privacy checks, window, input, clear, batching, pointer, Camera3,
  board, links and 15 workspace tests passed.

Unavailable output was forced in the fixture process. No hardware
was disconnected. Input was directed to the test window. The Jai
dynamic clip table shares the library's existing limitation that
general allocation exhaustion during array growth may assert.
This ticket verifies loading and device ownership. Playback and
the captured signal are separate checks in T-037.
