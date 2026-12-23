# Project workspace

## Setup

Run the read-only [live issue check](../README.md#check-the-task-board)
in the real checkout. Run the regression suite on a disposable project copy
including hidden skills and tracked verification fixtures. The Git tests use a
temporary local issue service fixture. Never point a destructive scenario at
GitHub. Omit private configuration, run folders and environments. Use a test
issue with a known outcome and a distinct unrelated issue. Keep the originals
for comparison.

## Exercise

| Change under test | Action | Expected result |
| --- | --- | --- |
| Task intake | Request the same pending task twice. | One GitHub number, one Ready issue and no implementation. |
| Human review | Put a question and reviewer on a blocked task. Resolve it and clear those properties. | Only waiting tasks appear in Needs human input. The decision stays in the issue. |
| Recovery | Pause after an output is verified. Change another input before resuming. | The next agent preserves the output, rechecks stale evidence and finishes only the assignment. |
| Coordination | Assign disjoint outputs and a shared file. | Each writer has a distinct scope. The coordinator alone combines outputs and edits the tracker. |
| Memory | Reflect on a verified decision, then request memory cleanup. | A single memory link survives. Issue data stays byte-identical. |
| Completion | Leave a check unticked on a Complete task, then correct the work and record proof. | The checker rejects the incomplete record and accepts the corrected one. |
| Review | Give a fresh reviewer the final files and required behavior, including a failing example. | The reviewer tests the claim and reports concrete findings or missing evidence. |

### Phase reflection

Use a disposable release review with a phase label, checked acceptance items
and verification evidence. Confirm `show` prompts the coordinator to reflect.
Try to close the review with no reflection, a fenced example and an unlinked
note. Each attempt must leave the issue unchanged. Commit a direct Markdown
note and its Project memory link on local `main`. Record the path and lesson
in the [phase reflection](../../tools/workflow.md#reflect-at-the-end-of-a-phase)
and confirm closure succeeds. Reopen it, clearing the previous result. Require
a fresh reflection before closing again.

Exercise a final phase with a reason for having no new lesson. Confirm it
closes without changing memory. Ordinary tasks, reviews without a phase
and historical completions must still work.

### R2 milestone order

Use the disposable issue fixture. Accept M10, M11 and M13 for
`R2 · First Project` and M12 for `R2b · Direct3D 12 and Performance`.
Reject M12 on R2, M13 on R2b, and missing or duplicate phases. A review
in R2b must still require reflection. Check that #66 unlocks #81 without
#80 and that #93 stays blocked while #70 is open. Use fixture equivalents
for the dependency exercise. Leave the live issues unchanged.

### Benchmark selection

In a temporary Git repository, exercise [the comparison command](benchmark.md#compare-revisions)
with `--dry-run`. Dedicated input, event and audio edits and Markdown
documentation skip timing. Shared window or platform edits select smoke
on their own or alongside input and event edits. Adding a new nested Jai
source, adding a shader include under either backend and removing a
benchmark input also select smoke. Force a full comparison with a reason
on identical revisions and check both backends and the full sample minimums.
Reject a missing or blank reason for full timing. Confirm the preview created
no run directory. Replay an existing report without timing again when available.

### Codex roles

When changing agent assignments, include the tracked `.codex/` files in the copy.
Use a separate temporary `CODEX_HOME` and mark only the disposable repository as
trusted there. Run these commands from its root in PowerShell.

```powershell
codex app-server --strict-config --print-startup-config | Out-Null
if ($LASTEXITCODE) { throw "Codex rejected the configuration" }
$promptItems = codex debug prompt-input | ConvertFrom-Json
$spawn = $promptItems.tools.tools | Where-Object name -eq spawn_agent
$spawn.parameters.properties.agent_type.description
```

Compare the five advertised roles and their reasoning levels with the
[assignment table](../../AGENTS.md#codex-roles). Check the effective configuration
with the app server's `config/read` for this directory. Expect Astra Extra High
for the primary session, Astra for `review_model`, Sol Medium for unspecified
subagents and a three-subagent limit. Confirm the project supplies those values.

In the copy, move `reviewer.toml` outside `.codex/agents/` and rerun the commands.
The named reviewer should disappear. A worker verdict cannot close the task.
Restore the file and check the Astra Extra High role returns. Use a fresh reviewer
on the integrated change. Keep raw prompt and configuration output private.

### Parallel Git workflow

Run the [regression suite](../README.md#check-the-task-board) from the disposable
copy. The Git tests create their own temporary home, isolated Git configuration,
issue records, linked checkouts and bare file remote. Never point them at a shared
remote. Exercise the [PowerShell launcher](../../tools/workflow.md) from the
copy as well. Confirm an unapproved task receives no branch, overlapping paths
stay reserved through review and a queued checkout can take a different task
without overwriting the previous build or evidence.

Change one input to a check and leave another independent check unchanged.
Only the latter can reuse proof with the same environment. Change the environment
and require both checks again. Advance a worker branch and confirm the candidate
fails its freshness check. Try a conflicting edit and verify both versions survive
without changing the coordinator checkout. Send a result back for revision and
check that the worker gets its original commit. Confirm cleanup refuses pending
work and removes only the accepted branch after completion.

For [Git workflow](../../AGENTS.md#git-workflow) changes, use a disposable bare repository
as `origin` in the copy. Give two workers separate branches and worktrees. Accept one
tested commit and fail a check on the other. Advance remote `main` from another copy
before the coordinator pushes. Confirm the stale push fails, then reconcile and recheck.
Compare the verified SHA with `git ls-remote origin refs/heads/main`. The remote history
must include both the accepted commit and the competing update. The failed work and
worker branches stay local. Resume after the push and check that no duplicate merge occurs.

### Branch and commit conventions

In the disposable repository, dispatch a task with an accented or punctuated
title and one with an explicit branch type. Inspect the branches, the recorded
owners and the build and evidence paths. Change a title, resume and verify
the existing claim survives. Check an invalid type or conflicting local branch
prefix cannot start a partial batch. Retry with an available type.

Use `lint` and `queue` on a range with an earlier wrong issue number, a malformed
subject and a closing reference in the body. Each failure must identify the
offending commit and preserve the checkout. Correct the range and queue it.
Prepare a batch with both a breaking footer and an exclamation marker. Check
that missing or partial acknowledgement fails and that the exact reviewed
set passes. Include a multiline breaking footer. Try both a closing reference
and a breaking marker in manual conflict resolutions. Each must fail.

Generate `notes` from a known base to the candidate. Check category headings,
issue numbers, historical subjects, exclusion of merges and commit bodies,
and unchanged branches, tags and files.

### GitHub Issues

Use the temporary issue fixture to exercise assignments. Verify that an
assignee or an incomplete blocker prevents dispatch. Claim an eligible issue,
start a second task during review and confirm the first candidate remains
valid. Change a queued requirement and confirm the old review cannot pass.
Retry an update with a stale revision. The newer body must survive. Disconnect
the service. Confirm no new task starts and existing reservations survive.

For bulk updates, compare the saved issues with the starting snapshot.
Verify each intended edit and confirm that issue numbers, scope, labels,
milestones, dependencies, owners and unrelated records remain unchanged.
Check that references in open tasks point to the right issue numbers and
current instructions. Keep historical evidence tied to its original revision.
Check the release totals and unassigned conditional tasks. Reject prefixed
identifiers in commands and scope files. Confirm two issues with the same
title still resolve independently and that a phase or type edit invalidates
queued work. An invalid queue must block dispatch without changing the file
or branches. Check the contributor forms and follow links from the plans.
Never create live test issues.

## Evidence and cleanup

Record the actions, observed states and any missing coverage. Compare unrelated files
with their originals. Keep the proof outside the disposable folder and clean up only
the files and processes created for the exercise.
