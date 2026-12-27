# Random values

These calls share one private stream of random values. They need no window.

| raylib | Jai |
| --- | --- |
| `SetRandomSeed(seed)` | `set_random_seed(seed)` |
| `GetRandomValue(min, max)` | `random_value(low, high)` |
| `LoadRandomSequence(count, min, max)` | `values, error := random_sequence(count, low, high);` |
| `UnloadRandomSequence(sequence)` | `array_free(values);` |

```jai
#import "Basic";
#import "mrknlib";

main :: () {
    set_random_seed(42);
    roll := random_value(1, 6);
    order, error := random_sequence(5, 1, 5);
    if error { print("%\n", error); return; }
    defer array_free(order);
    print("Rolled %, then visited %\n", roll, order);
}
```

`random_value` returns an `s32`. Both ends can occur and every value in
the range is equally likely. The ends can be negative and can come in either
order. The full `s32` range works.

`random_sequence` returns distinct integers from the range in random order.
A count of zero gives an empty result. A negative count, or a count larger
than the range, returns an error and no values. The result belongs to the
caller. Free it with the allocator that was in `context.allocator` during
the call. Memory and time grow with the count, not the range.

## Seeds

The same seed gives the same values in every run. The numbers differ from
raylib's for the same seed. A new release of the Jai `PCG` module could
change them, so save the values themselves if a file format depends on them.

Without a seed, the first draw seeds the stream from the clock. Each run
then differs, as it does after raylib's `InitWindow`. `open_window` leaves
the stream alone, so a seed set before it stays in effect. In raylib,
`InitWindow` replaces an earlier seed.

The stream is separate from the `Random` module. These calls never read
or change `context.random_state`. All threads share the stream without a
lock. Draw from one thread, or use `Random` with your own state elsewhere.
Neither is suitable for passwords, keys or tokens.

## Differences from raylib

raylib 6.2 overflows when the range spans more than half of `s32`. It also
favors low values slightly because it takes a remainder. mrknlib does
neither. raylib returns a null pointer for an impossible count. mrknlib
returns an error string.

[Random value scenario](../../verification/scenarios/random.md)
