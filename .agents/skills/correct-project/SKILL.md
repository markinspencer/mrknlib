---
name: correct-project
description: Prevent a recurring project mistake with a proven change to design, types, checks or tests. Use on a prevention request or when the same failure recurs in authorized work.
---

# Prevent a repeat

Use the [project rules](../../../AGENTS.md). On an audit or a request for advice,
report the cause, evidence and proposed check without editing. Keep unrelated issues
outside the current assignment.

1. Identify two distinct occurrences of the same cause, or a specific failure the
   user asked to prevent. Use concrete failing inputs, review findings or project
   history. Repeated retries of one attempt count once. Without enough evidence,
   handle the immediate defect and avoid a new general rule.
2. Reproduce the failure in isolation. Preserve a minimal bad input and a nearby
   valid case. Check existing protections before adding another.
3. Prefer one supported path that makes the error impossible. Otherwise enforce
   the invariant with types, validation or lint. Use a regression test for observable
   behavior. Reserve written guidance for decisions that require judgment.
4. Within scope, implement the smallest durable fix. Show that the old behavior
   fails the check or that the new guard rejects the known bad input. Show the
   corrected and valid cases pass. Wire the check into the normal verification path.
5. [Verify the result](../verify-project/SKILL.md) and record the examples, cause,
   enforcement location and rerun command in the existing task. Reuse a passing guard
   on later runs. If prevention needs broader authority, keep the task honest about
   the residual risk and describe the dependency.

[Reflect](../brain-reflect/SKILL.md) can preserve a verified lesson that still changes
future decisions. Keep task history and enforcement details in the project.
