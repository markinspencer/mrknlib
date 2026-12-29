# Measure the cost of the first mesh draws on Windows

Use this profile to decide whether a change to mesh storage makes startup too slow.
It was made for the [startup costs of the storage plan](../../brain/Plans/Mesh-storage.md#startup-costs).
**The profile is not qualified, and no current task needs that.** Since 2026-12-28, [#57](https://github.com/markinspencer/mrknlib/issues/57)
and [#58](https://github.com/markinspencer/mrknlib/issues/58) use the [shorter checks of the storage plan](../../brain/Plans/Mesh-storage.md#checks) instead.
The [graphics benchmark](benchmark.md) covers all later frames.

Each launch creates one large mesh, one small mesh or a burst of eight small meshes, lit or unlit.
The three lit workloads need the [calls for lit meshes](benchmark.md#compare-with-revisions-that-have-calls-for-lit-meshes)
on both sides. Without them a run has only the other three, and its report names the missing ones.
All meshes are visible from frame 1. Three intervals start at the first creation call. They end when

- the last creation call returns,
- frame 1 is complete,
- frame 16 is complete.

## Prepare the desktop

Follow the [comparison setup](benchmark.md#compare-revisions). The profile has three more conditions.

- One monitor needs a work area that fits a window with 1280 by 720 pixels of content.
- Nothing may cover that window. Turn off overlays and windows that stay on top.
  The launch looks for them at 16 by 9 points and only at three moments.
  It can miss a cover that is small or shows up for a short time.
- Close programs that use the processor. Leave the computer alone until the command finishes.

## Run the comparison

Each mesh size has one limit. Limits that the maintainer approved are fixed in `APPROVED_LIMITS` in
[startup.py](../compare/startup.py). So far that is 1 ms for the burst on both backends. No option changes it.
The maintainer approved 0.5 ms for `small` and 16.7 ms for `large` for the shorter checks. This profile still treats both as proposed.
Propose the limits for `small` and `large` with `--proposed-limit`. A run with a proposed limit never ends as `pass`.

```powershell
$baseline = '<reviewed baseline commit>'
$candidate = (git rev-parse HEAD)
$run = "verification/runs/startup-$(Get-Date -Format yyyyMMdd-HHmmss)"
$limits = '--proposed-limit', 'small=0.5', '--proposed-limit', 'large=16.7'
python -B verification/benchmark.py compare $baseline $candidate $run --profile startup @limits --full-reason "Compare startup with the storage reference" --dry-run
```

Check the limits and revisions in the preview. Then remove `--dry-run`.
Pass the same revision twice to test the method itself. The runner still makes two separate builds.

The run makes 1,464 launches. It first checks both builds without timing.
Then it runs 20 pairs per workload for calibration and 20 for each of the two blocks. Calibration compares
the baseline binary with itself. The order within a pair alternates and flips in the repeat block.

## Understand the start condition

Every launch prepares in the same way on both sides.

1. Draw one frame with a small square, so that shaders, pipelines and the texture are ready.
   The measured meshes stay untouched.
2. Center the window on the first monitor that shows it uncovered.
3. Write and release 256 MB, so that Windows has to prepare fresh memory pages.
4. Wait for the desktop composition once. Then draw the square for 60 refreshes at 60 Hz plus 5 ms.
5. Stop drawing 4 ms before that time is over and wait for the exact moment.

The launch looks for a covering window in step 2, again before the start and after frame 16.
A failed condition ends the run with exit 2 and names the launch.

The warmup setting is 1 for the frame in step 1. The log counts the frames of step 4 separately.
The untimed checks also present without waiting for the display, unlike the checks of the other profiles.
Otherwise the frames of step 4 could pass the start time.

## Know the rule for other processes

**This rule is an addition to the plan.** The plan does not limit the load of other processes.

The runner records the processor time of the whole system and of the launch itself. The difference is the outside load.
If the outside load averages 2.0 cores or more over ten timed launches in a row, the whole run is invalid with exit 2.
The limit is part of `plan.json`.

Windows counts processor time in steps of 15.6 ms. A launch may therefore seem to use more than the whole system.
The runner accepts an excess of up to one step and counts it as no outside load. A larger excess makes the run invalid.
This tolerance is a rule of the runner. It does not prove that every accepted reading is possible.

The runner never drops or repeats single launches.
Keep an invalid run, find the busy program and start again in a new folder.

## Read the result

`report.md` lists the limits with their approval, the outside load, the control and all 36 decisions.
`report.json` keeps each of the 16 frame times per launch.

| Result of one decision | Meaning | Blocks |
| --- | --- | --- |
| `within-budget` | Both blocks pass | No |
| `inconclusive` | One of the two blocks fails | Yes |
| `over-budget` | Both blocks fail | Yes |
| `unresolved` | The control is too noisy for this limit | Yes |
| `within-proposed-limit`, `over-proposed-limit` | The limit has no approval yet | Yes |

A block passes if its median increase and at least 16 of its 20 increases are within the limit.
An increase of exactly the limit passes. The runner compares exact clock ticks and rounds only the reported numbers.
The control resolves a limit if its median difference is at most a quarter of the limit in either direction.
The 16th smallest of its 20 absolute differences must also be below the limit.

| Verdict | Meaning | Exit |
| --- | --- | --- |
| `pass` | Every decision is within an approved limit | 0 |
| `regression` | At least one approved limit is exceeded in both blocks | 1 |
| `invalid` | Evidence is missing, changed or was disturbed | 2 |
| `inconclusive` | An approved limit has an unresolved control or one failed block | 3 |
| `unapproved` | Only decisions with proposed limits are open | 3 |
| `rejected` | Two builds of one revision differ, or their control is unresolved | 3 |

When the maintainer approves a proposed limit, add it to `APPROVED_LIMITS` in one commit. Then make a new run.
A saved run keeps the limits it started with. The calibration records each limit and whether it was approved at that time.
Replay rejects a plan with another approved limit and a plan that differs from the calibration in either of the two.
A run with a proposed limit therefore never becomes a `pass` after the approval.

The report also gives the memory and copies of the measured meshes. It counts native calls from the last
frame with the square through frame 16. The temporary peak is the memory above the final amount.
It does not compute how many draws recover a higher startup cost. The storage comparison has to show that.

Replay a saved run without a GPU. The folder may be moved.

```powershell
python -B verification/benchmark.py compare --replay $run
```

## Confirm one failed block

First find the cause. Then repeat startup once for the affected backend.

```powershell
python -B verification/benchmark.py compare --confirm $run --backend d3d12 --mode startup --full-reason "Confirm the lit burst that exceeded the limit in one block"
```

The confirmation repeats calibration and both blocks for all six workloads in 720 launches.
It follows the [rules of the M12 profile](benchmark.md#confirm-an-inconclusive-result) and never clears the original result.
While a limit is only proposed, it shows `unapproved` at best.
An unresolved control cannot be confirmed. Improve the conditions and make a new run.

## Check that faults are found

Each control builds one known fault into the candidate. It draws only the two bursts.
Run every control on both backends after a change to the startup driver, the native counters or this profile.
`mapped-mesh` exists on Direct3D 12 only.

```powershell
$control = 'missing-mesh'
$run = "verification/runs/startup-$control-$(Get-Date -Format yyyyMMdd-HHmmss)"
python -B verification/benchmark.py compare $baseline $baseline $run --profile startup --smoke --control $control --backend vulkan
```

| Control | Fault in the candidate | Expected result |
| --- | --- | --- |
| `frame-2-delay` | Frame 2 takes 1.5 ms longer | Exit 1, `regression`. Only `frame_16` is `over-budget` |
| `missing-mesh` | Only seven meshes are drawn | Exit 2, `7 native indexed_draws, expected 8` |
| `repeated-mesh` | The first mesh is also drawn in the eighth place | Exit 2, `7 different mesh allocations, expected 8` |
| `late-mesh` | The eighth mesh appears in frame 2 | Exit 2, `frame 1: 7 native indexed_draws, expected 8` |
| `recurring-upload` | One mesh is created again in every later frame | Exit 2, `frame 2: 1 native allocations, expected 0` |
| `late-upload` | Frame 3 uploads a texture | Exit 2, `frame 3: 1 native copies with 0 buffer bytes` |
| `mapped-mesh` | Mesh memory stays mapped, Direct3D 12 only | Exit 2, `8 maps and 0 unmaps` |

The delay needs all timed launches because no single launch shows it. The other faults end the run at the
first untimed check of the candidate. Replay of such a stopped run gives the same reason.

The [startup tests](../test_startup.py) run the first six faults in the real driver with a simulated renderer.
They need `jaic` on `PATH` but no GPU. Only a real launch shows `mapped-mesh` and the effect of the delay on the timing.

Vulkan revisions that keep each mesh mapped stop with `8 maps and 0 unmaps`
even without a fault. Both renderers now map one staging buffer each for
many static meshes. The profile's old allocation and copy counts do not cover it.

`undetected` with exit 3 means that the method missed the fault. A run with a control never gives `pass`.
