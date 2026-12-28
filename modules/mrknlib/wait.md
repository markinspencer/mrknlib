# Waiting

`wait_time(seconds)` stops the program for a while. It needs no window.

```jai
wait_time(0.25);
```

It waits at least that long. Windows can make it a little longer. A wait of up to
2 milliseconds keeps one processor core busy, because a sleep could last up to a
millisecond too long. raylib does the same up to about 1 millisecond. Zero, a
negative number and NaN return at once. The longest wait is about 285 years, also
for infinity. raylib leaves NaN and very long waits undefined.

The window does not react during a wait. To keep a steady speed in your game, use
[`set_target_fps`](timing.md).

[Waiting scenario](../../verification/scenarios/wait.md)
