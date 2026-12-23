---
name: resume-work
description: Checkpoint or resume a long or interrupted assignment using its existing GitHub issue. Use for handoffs, restart recovery, safe pause, or a read-only progress report.
---

# Recover an assignment

Follow the [project rules](../../../AGENTS.md). A status request is read-only.
The GitHub issue supplies context. Only actual user authorization can start or resume work.

## Leave a checkpoint

At a verified phase or release, before a handoff or on a material change of plan, refresh
the Checkpoint section of the existing [GitHub issue](https://github.com/markinspencer/mrknlib/issues?q=is%3Aissue%20label%3Atask).
Use the [issue commands](../../../tools/workflow.md) and check live ownership first.
Add the section to older issues when needed. Only the coordinator writes it.

- State the authorized outcome and limits, current owner, working copy and affected files.
- Identify the last verified revision or file state, checks, results and evidence location.
- Summarize decisions and reasons, failed approaches and any side effects still in flight.
- List remaining work and the next safe action. Preserve pending decisions under Human input.

Keep one current checkpoint. Link detailed local logs when useful. Avoid transcripts,
secrets and machine-specific paths in the public issue. On an explicit pause, stop new
assignments, account for running workers, preserve partial edits and identify unverified
changes. Release ownership only after the writer has stopped.

## Pick up safely

1. Match the request to one GitHub issue number and its prerequisites. Check for a later user
   direction or pause. If only asked for status, summarize what is verified and stop.
2. Compare the checkpoint with current files, source control state when present,
   active owners and surviving evidence. Reconcile changes without overwriting
   others' work. If the checkpoint is absent, reconstruct from artifacts and report gaps.
3. Confirm the result of any interrupted side effect before retrying. Reuse valid
   outputs. Rerun checks invalidated by changed inputs or missing proof. Do not
   replay a publication or other irreversible action on an uncertain outcome.
4. With authorization, claim the existing task and continue from the first unmet
   check. Preserve unresolved human gates and continue independent work. If an
   approach repeatedly stalls, test a different explanation. At a genuine dead end,
   record the blocker, attempts and a recovery step. Keep unfinished tasks open.
5. [Verify](../verify-project/SKILL.md) the integrated result and follow the normal
   review gate. At a phase boundary, check the [phase reflection](../../../tools/workflow.md#reflect-at-the-end-of-a-phase)
   before closing or advancing. Reuse verified notes and finish any missing steps.
   Replace stale recovery steps with the final verification record.
