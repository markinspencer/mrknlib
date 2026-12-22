# Parallel Git work

The coordinator runs [workflow.ps1](workflow.ps1) from the primary checkout using
the [verification environment](../verification/README.md#check-the-task-board).
The launcher calls [workflow.py](workflow.py) with Python 3.12 or later and PyYAML.
Use Git with `merge-tree --write-tree`. Commands print JSON. Stop on a nonzero exit.

[GitHub Issues](https://github.com/markinspencer/mrknlib/issues?q=is%3Aissue%20label%3Atask) is the source of task status,
ownership, dependencies, review history and milestones. The local queue only
reserves paths and checkouts and pins commits for integration. One coordinator
manages both. Keep shared assignments on one coordinator host. The local lock
does not synchronize two machines. Only the user can authorize work or a
[push](../AGENTS.md#git-workflow).

## Connect and read

Run from the `markinspencer/mrknlib` checkout. Use a GitHub sign-in through Git
Credential Manager or set `GH_TOKEN` or `GITHUB_TOKEN` in your environment.
The checker needs read access to repository issues. The coordinator needs
write access for assignment and updates. Never put credentials in task bodies,
commands or tracked files. GitHub reads are required for scheduling. Stop if
access fails or a page is incomplete.

```powershell
.\tools\workflow.ps1 status
.\tools\workflow.ps1 show 54
```

`status` reports local reservations. `show` reads a live issue. Refer to
[issue #54](https://github.com/markinspencer/mrknlib/issues/54) as `54` on
the command line and `"54"` in a JSON scope. Use decimal digits without a
prefix or leading zeros. Imported issues retain searchable legacy IDs such
as `T-056` in their bodies. Keep these references when editing evidence.
When a worker branch is active, `owner` shows the branch and `assignees`
lists any GitHub users who also hold a claim.
Check the [milestones](https://github.com/markinspencer/mrknlib/milestones) and
[release scope](../brain/Plans/Release-2.md) before assigning work.

## Issue labels

Give each issue a short title describing the outcome. GitHub supplies its number.
Use the following labels for accepted work.

| Category | Rule |
| --- | --- |
| Type | Pick one of `type: feature`, `type: bug`, `type: review`, `type: infrastructure` or `type: documentation`. Keep `type: question` for discussion. |
| Priority | Choose `priority: high`, `priority: normal` or `priority: low`. |
| Phase | Use one per release task. R1 uses `phase: M1` through `phase: M9`. R2 uses `phase: M10` through `phase: M13`. Omit it for setup and conditional work. |
| Area and backend | Add relevant labels such as `area: textures`, `backend: vulkan` or `backend: d3d12`. |
| Tracking | Add `task` to a validated assignment. Contributor reports stay outside scheduling until a maintainer accepts the work. |

Use one GitHub milestone per [planned release](../brain/Plans/Roadmap.md).
Open the [R2 milestone](https://github.com/markinspencer/mrknlib/milestone/12)
for the aggregate count or filter its issues by phase. Keep each phase's
independent review as a prerequisite for the next phase. Conditional frame
overlap needs separate authorization.

| Workflow status | GitHub state | Status label |
| --- | --- | --- |
| Ready | Open | `status: ready` |
| In progress | Open | `status: in progress` |
| Needs human input | Open | `status: needs input` |
| Complete | Closed as completed | None |

## Record a task or decision

Search all issues first. Leave [incoming reports and questions](../CONTRIBUTING.md)
in their original threads. Create a maintainer-owned task on GitHub for accepted
work, linking back to the discussion. Follow the [task rules](../AGENTS.md#track-work-in-github-issues).
Use headings from the [task outline](../verification/fixtures/task-template.md),
without its frontmatter, prompts or examples. Keep one current checkpoint.
Add dependencies with GitHub's **Blocked by** control. Set the labels and
milestone as described above. A native assignee reserves the issue
for that person. If a person is assigned during worker activity, pause the
worker and reconcile ownership before resuming. Do not assign a person on
the user's behalf without permission.

Use GitHub for discussion. Keep acceptance checks, decisions, checkpoints and
review evidence in the issue body. For a coordinator update, first read the
current record. The examples below use fictional issue numbers.

```powershell
$issue = .\tools\workflow.ps1 show 901 | ConvertFrom-Json
if ($LASTEXITCODE) { throw "Read the current issue first" }
$body = "verification/runs/issue-901/updated.md"
```

Prepare the **full** revised Markdown body at `$body` in UTF-8. Keep unrelated
content. To request human input, include separate lines for `**Question**` and
`**Reviewer**` with their values. Remove them and preserve the decision once
resolved. Only the coordinator updates the record.

```powershell
.\tools\workflow.ps1 update 901 --expected $issue.revision --body $body --status "Needs human input"
```

Omit `--status` to leave it unchanged. The tool compares the latest revision,
validates the proposed board and checks the saved record. If interrupted or
stale, inspect the live issue before retrying. Do not edit the same issue in
parallel. Use `--status Complete` only after checks and independent review.
Clear the active worker line and any pending human fields first. Completing
a task removes its GitHub assignees and closes it as completed. Reopening affected work requires reconciling dependents.

## Fill available slots

Check `git status --short --branch`, existing claims and `git worktree list`.
Commit the assignment baseline on verified local `main` before dispatch.
List only authorized tasks in a local JSON file under `verification/runs/`.
Use repository-relative files or directory names. For example, two fictional
tasks could use this file.

```json
{
  "901": ["examples/gallery.jai"],
  "902": ["verification/fixtures/gallery"]
}
```

```powershell
.\tools\workflow.ps1 status
.\tools\workflow.ps1 dispatch verification/runs/scope.json --limit 2
```

`--limit` caps new assignments in this call. Use the number of available agent
slots, counting reviewers and other running agents. Repeat dispatch when a slot
opens or a prerequisite completes. The tool selects unassigned Ready issues with
Complete prerequisites by priority, then issue number. A queued task still owns its paths.
Directory claims include descendants. Keep shared files with one writer.

Dispatch sets In progress and records the exact branch in the issue body.
Wait for confirmation before launching the worker. If the write is interrupted,
check `status` and `show`, then run `resume 901` to finish the existing claim.
A claim for unrelated work can proceed during review without changing Git.
Link each new checkout to the chat. Send the [role brief](../AGENTS.md#codex-roles) with the returned `checkout`, `base`,
`paths`, `build` and `runs`. Use these output directories for that assignment.
Coordinate access to the desktop and GPU separately. Workers must start clean
on the named branch, commit only tested changes and stop writing before handoff.

## Queue a result

Inspect the entire range, receipts and remaining gaps. Leave a failed check with
its worker. For a passing result, use the full tested commit ID and an observation
with a reference to the commands and outputs.

```powershell
.\tools\workflow.ps1 queue 901 $testedSha --passed $observation --inputs verification/gallery.py --environment $environmentId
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
.\tools\workflow.ps1 prepare 901 902 --environment $environmentId
```

Preparation fetches `origin/main` and combines its tip, local `main` and the
tested commits in order on a new local branch. If a reviewer requests a correction,
use `rework 901` to return the queued branch to a worker. Test and queue the
new tip again. Keep worker history linear.

Switch to the returned candidate branch and verify the exact SHA. For each
`confirm unchanged evidence` result, verify that the recorded outputs still
exist and the declared inputs and environment are complete and unchanged.
Rerun affected or uncertain checks and all mandatory combined checks. Obtain a
fresh Astra Extra High review covering every task. Separate phase and
release gates still apply.

After a pass, switch back to clean `main`. Check the exact reviewed SHA again.

```powershell
.\tools\workflow.ps1 check $reviewedSha
if ($LASTEXITCODE) { throw "Reconcile and review again" }
git merge --ff-only $reviewedSha
```

`check` confirms only that the recorded inputs and branch tips still match.
If anything changed, prepare again and repeat affected checks and review.
Changes to a queued issue's body, title, labels, milestone, assignees or
dependencies invalidate its receipt. Reconcile edits before rework. After
integration, record the verdict in the issue, mark it Complete and run the task
checker. Run `retire 901` for each completed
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
If a pre-migration queue contains legacy IDs, preserve its files, branches
and receipts. Reconcile those jobs and their owners using the previous checkout
before using the numeric queue. Never reset a claim to free a slot.
Run `resume 901` to finish an interrupted checkout or detachment. Reconcile
the owner with GitHub before restarting any agent. Preserve dirty, locked
or unexpected checkouts and resolve the discrepancy first. Never reset them to
free capacity. After an interrupted push, compare the remote tip before retrying.
