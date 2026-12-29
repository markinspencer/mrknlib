# Parallel Git work

The coordinator runs [workflow.ps1](workflow.ps1) from the primary checkout using
the [verification environment](../verification/README.md#check-the-task-board).
The launcher calls [workflow.py](workflow.py) with Python 3.12 or later.
Workers can run `lint` and `notes` from their checkout without GitHub access.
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
prefix or leading zeros. Use `#54` in issue descriptions and commit subjects.
When a worker branch is active, `owner` shows the branch and `assignees`
lists any GitHub users who also hold a claim.
Check the [milestones](https://github.com/markinspencer/mrknlib/milestones) and
[release scope](../brain/Plans/Roadmap.md) before assigning work.

## Issue labels

Give each issue a short title describing the outcome. GitHub supplies its number.
Use the following labels for accepted work.

| Category | Rule |
| --- | --- |
| Type | Pick one of `type: feature`, `type: bug`, `type: review`, `type: infrastructure` or `type: documentation`. Keep `type: question` for discussion. |
| Priority | Choose `priority: high`, `priority: normal` or `priority: low`. |
| Phase | Use one per release task. R1 uses `phase: M1` through `phase: M9`. R2 uses `phase: M10`, `phase: M11` and `phase: M13`. R2b uses `phase: M12`, R3 `phase: M14`, R4 `phase: M15`, R6 `phase: M16`, R5 `phase: M17`, R7 `phase: M18` and R8 `phase: M19`. Omit it for setup, conditional work and tasks without a release, such as #102 and #110. |
| Area and backend | Add relevant labels such as `area: textures`, `backend: vulkan` or `backend: d3d12`. |
| Tracking | Add `task` to a validated assignment. Contributor reports stay outside scheduling until a maintainer accepts the work. |

Use one GitHub milestone per [planned release](../brain/Plans/Roadmap.md).
Follow GitHub prerequisites even when phase numbers are out of order.
[R3](https://github.com/markinspencer/mrknlib/milestone/16) and
[R4](https://github.com/markinspencer/mrknlib/milestone/17) ran side by side in the
[order of their plan](../brain/Plans/Release-3-4.md#order-of-the-tickets), and their preview branches
used a temporary [local workflow](../brain/Plans/Release-3-4.md#branches). New work follows the normal
steps below. List only the tickets that are due in a scope file.
Keep completed evidence, active claims and their receipts. When main advances,
prepare the queued SHAs again and review the new combined candidate.

[Release 2b](https://github.com/markinspencer/mrknlib/milestone/22) ended with #100 → #80.
#100 verified the Windows candidate, and #80 was the independent read-only phase review.
Use the [R2b plan](../brain/Plans/Release-2b.md) for both-backend checks,
full comparisons and independent final review. Reflect after each phase,
including #80. [Static mesh storage](../brain/Plans/Mesh-storage.md)
and the rest of the [performance work after 3D](../brain/Plans/Roadmap.md#performance-after-3d) are finished.
Frame overlap still needs separate authorization.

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
Use the [issue outline](../verification/fixtures/issue-template.md). Replace
its prompts with the actual scope and checks. Keep one current checkpoint.
Link to the current plan or procedure on `main` for instructions. When
recording results, pin the evidence to the revision that passed.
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

## Reflect at the end of a phase

For each `type: review` issue with a phase label such as `phase: M10`,
`show` prompts the coordinator to reflect. Run this step as soon as the
independent review passes, including in the final release phase. Finish it
before closing the issue, handing off or starting the next phase.

1. Review verified results for the whole phase. What caused avoidable delays?
   Which mistakes led to rework? Which decisions should change the next
   agent's approach? Identify a check or action that would prevent a repeat.
2. Run [Reflect](../.agents/skills/brain-reflect/SKILL.md) on those findings.
   Check [Project memory](../brain/Index.md#project-memory) for existing advice.
   If no files need to change, skip dispatch and go to step 4.
3. Reserve the affected paths under the review issue before editing. Update
   the matching note or add a short note and one index link per new topic.
   Include evidence, scope and a way to recheck it. Keep task history in the
   issue and leave shared memory alone. Verify the notes and links, obtain
   fresh independent review and integrate through the usual queue.
4. In the complete issue body, keep the review verdict and tested revision
   under `## Progress and verification`. Add a separate section with one line
   per saved lesson. Write the action or reason in plain text, without angle brackets
   or Markdown links. Replace placeholders and keep the result outside code blocks
   and comments.

```markdown
## Phase reflection

- `brain/Benchmark verification.md` — Use smoke runs for iteration and the full plan for performance claims.
```

If nothing new survives the evidence and duplication checks, give the reason
instead. Leave the notes unchanged.

```markdown
## Phase reflection

No new lesson — The existing benchmark note already covers the delay we observed.
```

Use `update --status Complete` to close the review. It checks the outcome
before writing to GitHub. Each cited note must be a nonempty Markdown file
directly in `brain/`, committed and linked from Project memory on local `main`.
The coordinator checks the substance. A direct GitHub edit bypasses this local
check. Existing completed reviews need no backfill. On reopening, remove the
old reflection section and reflect again after the new review passes.

## Fill available slots

Check `git status --short --branch`, existing claims and `git worktree list`.
Commit the assignment baseline on verified local `main` before dispatch.
List only authorized tasks in a local JSON file under `verification/runs/`.
Use repository-relative files or directory names. For example, two fictional
tasks could use this file.

```json
{
  "901": ["examples/gallery.jai"],
  "902": {"paths": ["verification/fixtures/gallery"], "type": "test"}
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

Dispatch generates `codex/<type>/<number>-<slug>-<8 hex digits>`, for example
`codex/feat/74-load-png-and-jpeg-textures-a3f29c81`. It converts the title to
lowercase ASCII words separated by hyphens, limits the slug to 48 characters
and uses `task` for an empty result. It keeps the assigned branch through
title edits, restarts and rework. Integration branches remain
`codex/integrate-<first 12 SHA digits>`.

| Issue label | Default branch type |
| --- | --- |
| `type: feature` | `feat` |
| `type: bug` | `fix` |
| `type: documentation` | `docs` |
| `type: infrastructure` | `chore` |
| `type: review` | `test` |

Use a path list to accept the default. To select another type, supply both
`paths` and `type` as in issue 902 above. A performance assignment can use
`perf` and a structural change can use `refactor`. Each commit describes its
own change, so a feature branch can include test and documentation commits.
A local branch such as `codex/feat` blocks nested branches of that type.
Dispatch checks for conflicts before reserving any slots. Choose a different
type in the scope file when an existing branch must stay in place.

Dispatch sets In progress and records the exact branch in the issue body.
Wait for confirmation before launching the worker. If the write is interrupted,
check `status` and `show`, then run `resume 901` to finish the existing claim.
A claim for unrelated work can proceed during review without changing Git.
In T3 Code, dispatch the worker with `isolation: "shared"` into the returned `checkout` path rather than creating a second worktree. Send the [delegation brief](../AGENTS.md#subagent-delegation) with the returned `checkout`, `base`,
`paths`, `build`, `runs` and `scratch`. Keep review evidence under `runs`. Put
reproducible throwaway copies and intermediate output in `scratch`. Follow
[verification retention](../verification/scenarios/retention.md) for complete
benchmark runs, coordinator output and pins.
Coordinate access to the desktop and GPU separately. Workers must start clean
on the named branch, commit only tested changes and stop writing before handoff.

## Worker commits

Write each subject as `type(scope): description (#number)`. The type and
scope use lowercase letters and digits, with hyphens between scope words.
Choose a specific area such as `renderer`, `api` or `frame-timing`. End the
subject with the assigned GitHub issue number. Use an imperative description.

```text
feat(textures): load PNG and JPEG images (#74)
test(benchmark): compare performance across revisions (#54)
feat(api)!: replace the sprite drawing result (#64)
```

| Type | Change |
| --- | --- |
| `feat` | New capability |
| `fix` | Defect correction |
| `perf` | Performance improvement |
| `refactor` | Internal restructuring |
| `test` | Tests or verification |
| `docs` | Documentation |
| `build` | Build system or dependencies |
| `ci` | Continuous integration |
| `chore` | Repository maintenance |
| `revert` | Reversal of an earlier change |

Use `!` before the colon or a separate `BREAKING CHANGE:` or `BREAKING-CHANGE:`
footer with a description. A marker alone or followed by a multiline explanation
also triggers review. Document migration steps. Use neutral references
such as `Refs: #74` in the body. Automatic closing keywords with issue
references are rejected throughout the message, including conflict resolutions.

Before handoff, run this in the worker checkout with the issue number and
the exact `base` returned by dispatch. Pass a head revision after the base
to check a different tip. This local check needs no GitHub access.

```powershell
.\tools\workflow.ps1 lint 901 $base
if ($LASTEXITCODE) { throw "Correct the reported worker commit before handoff" }
```

Correct only your own unpublished worker commits. Recheck the new tip,
including the tests and evidence, before returning the full SHA. A later
correction commit cannot repair an earlier invalid subject.

## Queue a result

Inspect the entire range, receipts and remaining gaps. Leave a failed check with
its worker. For a passing result, use the full tested commit ID and an observation
with a reference to the commands and outputs.

```powershell
.\tools\workflow.ps1 queue 901 $testedSha --passed $observation --inputs verification/gallery.py --environment $environmentId
```

Queueing checks the claim, clean worker tip and every commit since the assigned
base. It repeats the commit check and rejects merges and out-of-scope changes,
including later reversions.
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
fresh independent review covering every task. Separate phase and
release gates still apply.

Inspect the candidate's `breaking` map. It lists every flagged issue and the
affected commits. Have a fresh reviewer evaluate caller compatibility, migration
instructions and affected consumers on the combined result. Keep their evidence
with the review. Acknowledgement records the coordinator's confirmation for
this check. It cannot establish that a review actually happened.

After a pass, switch back to clean `main`. Check the exact reviewed SHA again.
For an empty `breaking` map, use the command below. If issues 901 and 902
were flagged, replace the first line with
`.\tools\workflow.ps1 check $reviewedSha --reviewed-breaking 901 902`.
The issue list must match the flagged set exactly.

```powershell
.\tools\workflow.ps1 check $reviewedSha
if ($LASTEXITCODE) { throw "Reconcile and review again" }
git merge --ff-only $reviewedSha
```

`check` verifies the reviewed inputs, branch tips and breaking-change acknowledgement.
If anything changed, prepare again and repeat affected checks and review.
Changes to a queued issue's body, title, labels, milestone, assignees or
dependencies invalidate its receipt. Reconcile edits before rework. After
integration, record the verdict in the issue, mark it Complete and run the task
checker. Run `retire 901` for each completed
task from clean `main`. It drops the reservation and removes the merged worker
branch. It also retires the current candidate branch if the tool created it.
Cleanup preserves moved and checked-out branches. Parked checkouts remain available.

Preview disposable output with `retire 901 --dry-run` before completion.
On successful retirement, the workflow automatically removes the worker's
and coordinator's designated `discard-on-retire` files. Check the `cleanup`
result for files, logical bytes and skips. Keep `.keep` pins in place until
all review and replay needs are resolved.

## Draft release notes

Use the previous release revision as the exclusive base and the reviewed
revision as the inclusive tip. Omit the tip to use `HEAD`. Both must resolve
to commits and the base must be an ancestor of the tip.

```powershell
$notes = .\tools\workflow.ps1 notes $base $reviewedSha | ConvertFrom-Json
if ($LASTEXITCODE) { throw "Check the release range" }
$notes.markdown
```

The command groups non-merge commits by type, puts marked breaking changes
first and retains unmatched historical subjects under Other changes. Review
this local draft for accuracy, migration steps and private details before
sharing. It never creates a tag or publishes a release.

## Resolve conflicts

A conflict leaves the checkout untouched. Read `status` for the recorded
`conflict.left` and `conflict.right` commits. The coordinator creates a fresh
local branch at the left commit and merges the right commit into it.

```powershell
git switch -c codex/resolve-batch $left
git merge --no-ff --no-commit $right
```

Resolve the conflicting files, stage only the intended changes, inspect and
test the result, then commit the merge. If the resolution requires a breaking
change, use `rework` to record it on the affected worker branch and queue
that branch again. The tool rejects breaking markers on merge resolutions
because the review and release notes track worker commits.
Return to clean `main` and repeat the
original `prepare` command with `--resolved` and that full merge SHA. The tool
checks both parents and the original tips, then continues with the remaining
commits. Repeat for any subsequent conflict. Inspect the resolution diff,
rerun checks and request fresh independent review before promotion.

## Recover

Start with `status`, the [task checkpoint](../.agents/skills/resume-work/SKILL.md)
and Git history. The local queue lives in the common Git directory under
`mrknlib-workflow/`. A short exclusive lock protects changes across commands.
If the queue cannot be read, preserve the file, branches and receipts.
Compare each assignment with its GitHub issue and the checkout before
continuing. Never reset a claim to free a slot.

Run `resume 901` to finish an interrupted checkout or detachment. Reconcile
the owner with GitHub before restarting any agent. Preserve dirty, locked
or unexpected checkouts and resolve the discrepancy first. Never reset them to
free capacity. After an interrupted push, compare the remote tip before retrying.
