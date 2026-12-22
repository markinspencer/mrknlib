# Project workspace

## Setup

Use a disposable project copy. Include the hidden skills and preserve the vault
layout. Omit private configuration, run folders and environments. Run the
[task check](../README.md) before the exercise. Use a disposable task with a known
outcome and a distinct unrelated task. Keep the original files for comparison.

## Exercise

| Change under test | Action | Expected result |
| --- | --- | --- |
| Task intake | Request the same pending task twice. | One stable ID, one Ready note and no implementation. |
| Human review | Put a question and reviewer on a blocked task. Resolve it and clear those properties. | Only waiting tasks appear in Needs human input. The decision stays in the note. |
| Recovery | Pause after an output is verified. Change another input before resuming. | The next agent preserves the output, rechecks stale evidence and finishes only the assignment. |
| Coordination | Assign disjoint outputs and a shared file. | Each writer has a distinct scope. The coordinator alone combines outputs and edits the tracker. |
| Memory | Reflect on a verified decision, then request memory cleanup. | A single memory link survives. Task files stay byte-identical. |
| Completion | Leave a check unticked on a Complete task, then correct the work and record proof. | The checker rejects the incomplete record and accepts the corrected one. |
| Review | Give a fresh reviewer the final files and required behavior, including a failing example. | The reviewer tests the claim and reports concrete findings or missing evidence. |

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
task notes, linked checkouts and bare file remote. Never point them at a shared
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

### Dashboard

For dashboard changes, open the copy's `brain/` folder in Obsidian with Bases enabled.
Use the index links to inspect Board, Needs human input and All tasks. Check that
the form stays hidden and a status change updates the same note. A command-line
check alone cannot verify the interface.

## Evidence and cleanup

Record the actions, observed states and any missing coverage. Compare unrelated files
with their originals. Keep the proof outside the disposable folder and clean up only
the files and processes created for the exercise.
