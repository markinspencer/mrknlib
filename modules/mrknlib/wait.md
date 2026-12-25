# Waiting

`wait_seconds(seconds: float64)` suspends the calling thread. It covers
raylib's `WaitTime` and needs no window.

```jai
wait_seconds(0.25);
```

The wait lasts at least the given time, to the nanosecond. The system can
make it longer. Zero, negative and NaN values return at once. Infinity and
other very long waits last about 285 years. raylib leaves NaN and very
long waits undefined.

The window handles no events during a wait. Use
[`set_target_fps`](timing.md) to pace frames.

[Waiting scenario](../../verification/scenarios/wait.md)
