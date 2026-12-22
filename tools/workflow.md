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
Check the board and commit the claims. Link each new checkout to the chat. Send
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

Commit pending board edits first. Select one task or a compatible set. Review
each range and use one combined candidate at a time.

```powershell
.\tools\workflow.ps1 prepare T-901 T-902 --environment $environmentId
```

Preparation fetches `origin/main` and combines its tip, local `main` and the
tested commits in order on a new local branch. A conflict leaves the coordinator
checkout untouched. Investigate the reported files. Use `rework T-901` to return
a queued branch for corrections, then test and queue the new tip again.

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
task. It drops the reservation and deletes only the exact, merged, unchecked-out
worker branch. Parked checkouts remain available.

## Recover

Start with `status`, the [task checkpoint](../.agents/skills/resume-work/SKILL.md)
and Git history. The local queue lives in the common Git directory under
`mrknlib-workflow/`. A short exclusive lock protects changes across commands.
Run `resume T-901` to finish an interrupted checkout or detachment. Reconcile
the owner with the board before restarting any agent. Preserve dirty, locked
or unexpected checkouts and resolve the discrepancy first. Never reset them to
free capacity. After an interrupted push, compare the remote tip before retrying.
