---
status: Complete
priority: Normal
milestone: M8 Audio
depends_on: [T-037]
owner:
question:
reviewer:
---

## Outcome

A reviewer can verify actual sound and drawing in the same run.

## Scope

Use a known fixture and inspect playback evidence. Do not count device initialization as sound output.

## Acceptance checks

- [x] Verify audible output or captured device output for play, volume and stop. Compare the expected waveform envelope and silence after shutdown.
- [x] Exercise device failure while a window remains responsive. Verify silent operation, cleanup and a successful later restart.
- [x] Record the independent reviewer, exact revision, evidence and verdict. Resolve findings and recheck affected work before closing this review.

## Context

[Release backlog](../Plans/Backlog.md) · [Specification](../Plans/Specification.md) · [Architecture](../Plans/Architecture.md)

## Human input

## Checkpoint

M8 passed on abf907d with no blocking findings or active workers. The device, desktop and proof folders are released. T-039 is the next authorized ticket after this review.

## Progress and verification

### Combined M8 decision

PASS for `abf907d0a0736fc2e2544fd29128045be4ac372d` against
M7 approval `61d2aedf0fdf24b11a69fae650ac8c984b174b20`.
Three fresh reviewers used separate exports. The commands, hashes,
captured signals and rendered examples are in
`verification/runs/T-038/`. See the [audio](../../verification/scenarios/audio.md)
and [playback](../../verification/scenarios/playback.md) checks.

**m8_scene, PASS** in `native/verdict.txt`. Windows x64 build
26200, Jacket 0.47.0, SDL 3.4.22 and Vulkan on the GeForce RTX
2060. Both 400 by 240 frames matched every pixel. The input
and drawing interval from frame 25,600 to 60,416 was inside
the full-volume overlap from 17,408 to 68,608 exclusive.

The additional `native/scene.log` follows one window through
ten successful presentations. It responded to Space with the
driver missing, with an unavailable output path, during playback,
after an active close and after restart. All 960,000 pixels matched.
A retained output measured the two channels at (8192, -8192),
then (2048, -2048), then zero for 16,384 frames while input
and drawing continued. Restart gave (6144, -6144). Stopping gave
17,408 silent frames. No validation warnings or errors.
The example, window, input, pointer, clears, batching, 3D camera,
default WASAPI reopen and cleanup checks passed.

**m8_mixer, PASS** in `output/verdict.txt`. Both the normal and
optimized builds passed 21 rate and length cases. Unity gain
preserved all 65,536 signed PCM16 values and a one-step tail
after 4,095 silent frames. The ten signal phases, independent
gains, stop, mute, clipping and channel order matched.
The 630 Hz mono tone converted to 17,640 identical stereo frames
between 8,192 and 8,984 silent frames. The checker caught 13
damaged signals or markers. Three active closes isolated this
session from another SDL caller, including continued playback
by that caller alone. Peer samples and images agreed.

**m8_design, PASS** in `design/verdict.txt`. Clean plain, spaced
and separate consumers, missing import, private names, public
API compatibility, invalid handles, decoder tests, scratch resets,
shutdown, repeated loads, board, links and all 15 tests passed.
Audio remains optional. The library installs no callback for
asset decoding, drawing or control calls on the mixer thread.

### Measured cost and limits

Additional live SDL bytes above one loaded 44.1 kHz stereo clip
on the synthetic output, reproduced in three trials per length.

| Source length | One voice | Four voices | Sixteen voices |
| --- | ---: | ---: | ---: |
| 1 second | 361,760 | 1,422,248 | 5,664,200 |
| 2 seconds | 714,560 | 2,833,448 | 11,309,000 |
| 4 seconds | 1,420,160 | 5,655,848 | 22,598,600 |

Releasing the original clip freed 352,800 Jai sample bytes per
second while the copies kept playing. Closing returned both
tracked counts to zero. Lookups and cleanup scan the relevant
tables. Checking a finished voice, starting another play or
closing audio reclaims its stream.

The instrumented SDL disk run showed requests outside the caller
thread during transitions. Across nine runs, the first voice
accounted for two requests totalling 8,368 bytes per run.
Changing the gain on eight voices and stopping eight accounted
for seven requests totalling 57,848 bytes. There were no further
requests outside the caller thread in 45 unchanged intervals
of at least 4,096 frames, including idle. These disk driver results
do not establish physical device latency or memory use.
Keep this approach for short effects. Each play copies the
decoded samples. Streaming, spatial audio and long tracks are
outside this release. General Jai array growth can still assert
on heap exhaustion.

Only synthetic samples went to a process-local SDL disk output.
Default WASAPI opened without tones. The unavailable devices
were simulated and input was directed to the fixture windows.
There was no physical listening or disconnect test.
