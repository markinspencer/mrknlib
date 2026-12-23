# Retain verification evidence

A new assignment gets a private `runs` directory and a disposable `scratch`
path. Keep everything needed to review, reproduce or explain a result under
`runs`, outside `scratch`. Use the same rule in the coordinator checkout.

| Keep | Discard when the task retires |
| --- | --- |
| Commands, inputs, logs, images, reports, failures, review notes and baseline data | Throwaway working copies, intermediate builds and temporary conversions that can be recreated |
| Entire benchmark directories, including builds, staged sources and raw measurements | Extra copies made while inspecting a result, once the original has been verified |

## Choose a destination

- Workers use the `scratch` path from dispatch. It ends in
  `discard-on-retire` inside this assignment's `runs`. Create it only when needed.
- Coordinators use `verification/runs/issue-901/discard-on-retire` for issue
  #901. Substitute the assigned GitHub number. Keep durable results next to
  this directory.
- For an assignment without a `scratch` field, keep the existing layout. The
  cleaner skips that assignment. It never sweeps old runs by date.
- To keep a whole run, put a file named `.keep` in the run directory before
  handoff. A `.keep` inside the disposable tree also preserves that tree.
  A worker pin and a coordinator pin work independently.

## Preview and retire

Stop writers and check every evidence reference. A reviewer must be able to
follow the references without reading anything in either disposable directory.
For a queued assignment, preview from the primary checkout.

```powershell
.\tools\workflow.ps1 retire 901 --dry-run
```

Check `cleanup.roots`, `files`, `bytes` and `skipped`. The byte count is the
sum of file lengths. Compressed files can occupy less space. Missing
directories contribute nothing. A preview leaves claims, files and refs
unchanged. The normal retirement checks still apply.

After [integration, review and completion](../../tools/workflow.md#review-and-integrate),
the usual `retire 901` command removes eligible scratch files automatically.
It uses the recorded assignment and current files. It leaves other assignments,
older worktree runs, regular evidence and the separate `build` directory alone.
The cleaner skips a tree containing a pin, link, nested Git repository or
tracked file. It rechecks inputs before removal. A changed or locked file
can stop cleanup partway through a tree. In that case the root can appear
in both `roots` and `skipped`. Retirement still succeeds. Inspect the reason
and keep the remaining files in place until their ownership is clear.

## Check on a disposable copy

From the copy's root, use the [workspace setup](workspace.md#setup) and run
`python -B -m unittest discover -s verification -p test_retention.py`.
Use the temporary issue service and local Git remote provided by the tests.
Never practice retirement on a live assignment.

Check that preview preserves the task and files, premature retirement fails,
and successful retirement removes only the designated output. Verify that
pinned, linked and unrelated files survive and an active worker keeps its data.
Confirm that a second retirement cannot affect another assignment.
