# Random numbers

These calls need no window.

```jai
#import "Basic";
#import "mrknlib";

main :: () {
    print("You rolled %\n", get_random_value(1, 6));

    order, error := load_random_sequence(5, 1, 5);
    if error { print("%\n", error); return; }
    defer array_free(order);
    print("Visit the rooms in this order: %\n", order);
}
```

| Call | What it does |
| --- | --- |
| `get_random_value(min, max)` | Returns a whole number from `min` to `max`. Both can come. |
| `values, error := load_random_sequence(count, min, max)` | Returns `count` different numbers from `min` to `max` in random order. Free them with `array_free(values)`. |
| `set_random_seed(seed)` | Starts the numbers at a fixed place. |

- Each run gives other numbers. After `set_random_seed(42)` you get the same
  numbers in every run, which helps to repeat a level or a bug.
- You can set the seed before or after `init_window`.
- Every number in the range is equally likely. `min` and `max` can be negative.
  A limit beyond the range of `s32` counts as the nearest `s32`.
- `load_random_sequence` returns an error when the range has fewer than `count`
  numbers or when the memory is not enough. All numbers of a range need 4 bytes each.
  A small part of a very large range needs up to 132 bytes for each number until the
  call returns.
- Do not use these numbers for passwords or keys.
- All threads share the numbers without a lock. Use Jai's `Random` module in other
  threads.

## Differences from raylib

- The same seed gives other numbers than in raylib.
- `InitWindow` replaces the seed in raylib. Here it stays.
- raylib gives wrong numbers when `min` and `max` are more than 2147483647 apart,
  and small numbers come slightly more often.

See the [checks](../../verification/scenarios/random.md) for the expected results.
