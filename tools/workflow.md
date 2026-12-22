# Parallel Git work

The coordinator runs [workflow.ps1](workflow.ps1) from the primary checkout using
the [verification environment](../verification/README.md#check-the-task-board).
The launcher calls [workflow.py](workflow.py) with Python 3.12 or later and PyYAML.
Use Git with `merge-tree --write-tree`. Commands print JSON. Stop on a nonzero exit.

The tool manages local branches and assignments. The coordinator still owns
authorization, task notes, agent launches, evidence, review, promotion and any
[separately authorized push](../AGENTS.md#git-workflow).

## Fill available slots

Check `git status --short --branch`, existing claims and `git worktree list`.
Commit the assignment baseline on verified local `main` before dispatch.
List only authorized tasks in a local JSON file under `verification/runs/`.
Use repository-relative files or directory names. For example, two fictional
tasks could use this file.

```json
{
  "T-901": ["examples/gallery.jai"],
  "T-902": ["verification/fixtures/gallery"]
}
```

```powershell
.\tools\workflow.ps1 status
.\tools\workflow.ps1 dispatch verification/runs/scope.json --limit 2
```

`--limit` caps new assignments in this call. Use the number of available agent
slots, counting reviewers and other running agents. Repeat dispatch when a slot
opens or a prerequisite completes. The tool selects unowned Ready notes with
Complete prerequisites by priority, then ID. A queued task still owns its paths.
Directory claims include descendants. Keep shared files with one writer.

For each returned task, record **In progress** and the exact `branch` as `owner`.
Check the board and commit the claims before preparing the next batch.
During an active review, leave new, unrelated claims unstaged on `main` until
the reviewed batch lands. Verify the candidate in an isolated copy in this case.
The final check allows only unstaged edits to other assigned, in-progress notes
that the candidate leaves untouched. Link each new checkout to the chat. Send
the [role brief](../AGENTS.md#codex-roles) with the returned `checkout`, `base`,
`paths`, `build` and `runs`. Use these output directories for that assignment.
Coordinate access to the desktop and GPU separately. Workers must start clean
on the named branch, commit only tested changes and stop writing before handoff.

## Queue a result

Inspect the entire range, receipts and remaining gaps. Leave a failed check with
its worker. For a passing result, use the full tested commit ID and an observation
with a reference to the commands and outputs.

```powershell
.\tools\workflow.ps1 queue T-901 $testedSha --passed $observation --inputs verification/gallery.py --environment $environmentId
```

Queueing checks the claim, clean worker tip and every commit since the assigned
base. It rejects merges and out-of-scope changes, including later reversions.
It saves the receipt before detaching the checkout. Refill the slot immediately
if independent work is available.

Only specify `--inputs` for a focused check with a known complete set of inputs.
Include the test, fixtures and dependencies. Owned paths count automatically.
Use a stable environment identifier covering the toolchain, configuration and
relevant hardware. Without both fields, plan to rerun the check.

## Review and integrate

Start on clean `main`. Select one task or a compatible set. Review
each range and use one combined candidate at a time.

```powershell
.\tools\workflow.ps1 prepare T-901 T-902 --environment $environmentId
```

Preparation fetches `origin/main` and combines its tip, local `main` and the
tested commits in order on a new local branch. If a reviewer requests a correction,
use `rework T-901` to return the queued branch to a worker. Test and queue the
new tip again. Keep worker history linear.

Switch to the returned candidate branch and verify the exact SHA. For each
`confirm unchanged evidence` result, verify that the recorded outputs still
exist and the declared inputs and environment are complete and unchanged.
Rerun affected or uncertain checks and all mandatory combined checks. Obtain a
fresh Astra Extra High review covering every task. Separate milestone and
release gates still apply.

After a pass, switch back to clean `main`. Check the exact reviewed SHA again.

```powershell
.\tools\workflow.ps1 check $reviewedSha
if ($LASTEXITCODE) { throw "Reconcile and review again" }
git merge --ff-only $reviewedSha
```

`check` confirms only that the recorded inputs and branch tips still match.
If anything changed, prepare again and repeat affected checks and review.
After successful integration, record each verdict, complete the notes, run
the task checker and commit the records. Run `retire T-901` for each completed
task from clean `main`. It drops the reservation and removes the merged worker
branch. It also retires the current candidate branch if the tool created it.
Cleanup preserves moved and checked-out branches. Parked checkouts remain available.

## Resolve conflicts

A conflict leaves the checkout untouched. Read `status` for the recorded
`conflict.left` and `conflict.right` commits. The coordinator creates a fresh
local branch at the left commit and merges the right commit into it.

```powershell
git switch -c codex/resolve-batch $left
git merge --no-ff --no-commit $right
```

Resolve the conflicting files, stage only the intended changes, inspect and
test the result, then commit the merge. Return to clean `main` and repeat the
original `prepare` command with `--resolved` and that full merge SHA. The tool
checks both parents and the original tips, then continues with the remaining
commits. Repeat for any subsequent conflict. Inspect the resolution diff,
rerun checks and request fresh independent review before promotion.

## Recover

Start with `status`, the [task checkpoint](../.agents/skills/resume-work/SKILL.md)
and Git history. The local queue lives in the common Git directory under
`mrknlib-workflow/`. A short exclusive lock protects changes across commands.
Run `resume T-901` to finish an interrupted checkout or detachment. Reconcile
the owner with the board before restarting any agent. Preserve dirty, locked
or unexpected checkouts and resolve the discrepancy first. Never reset them to
free capacity. After an interrupted push, compare the remote tip before retrying.
