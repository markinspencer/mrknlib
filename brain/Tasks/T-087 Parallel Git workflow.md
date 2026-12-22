---
status: Complete
priority: Normal
milestone: Project setup
depends_on: [T-086]
owner:
question:
reviewer:
---

## Outcome

Let independent workers continue while Astra integrates reviewed commits. Preserve
the work, evidence and approvals needed to recover safely from interruptions.

## Scope

Improve the local Git workflow before Release 2. Automate repeatable coordination
and document the remaining decisions. Leave existing checkouts, library code, the
release backlog and the real remote unchanged.

## Acceptance checks

- [x] Use the board to select authorized, unblocked work by priority. Prevent overlapping assignments, isolate build outputs and reuse up to three clean worker checkouts.
- [x] Queue exact tested commits and release capacity for new work before review ends. Reject unowned changes and detect stale or conflicting inputs without losing work.
- [x] Combine compatible results for a fresh independent review, reuse only valid evidence, and retire only verified merged branches. Preserve coordinator control of main and publishing.
- [x] Exercise recovery and the full workspace scenario against a disposable local remote. Run project checks and record fresh review of the integration.

## Context

[Git workflow](../../AGENTS.md#git-workflow) and [workspace scenario](../../verification/scenarios/workspace.md).

## Human input

## Checkpoint

## Progress and verification

At the baseline, 84 notes validated and all 15 workspace tests passed.

### Implementation and verification

- Added the [parallel workflow](../../tools/workflow.md). A shared local queue
  serializes reservation changes. Git holds the tested commits. The coordinator
  remains responsible for reviews, board edits, promotions and push permission.
- The selection worker supplied `6252469` and the CLI test worker supplied
  `472cbbf` on separate branches and checkouts. Integrated both against `cc6e67f`.
- Ran the [workspace scenario](../../verification/scenarios/workspace.md) on
  an archive of `c2a2aa9`. All 33 tests passed. The checker accepted 85 notes.
  The simulated board and memory exercise preserved unrelated files. Windows
  PowerShell read status and PowerShell 7 dispatched, queued and prepared two
  independent results in a temporary repository. Both outputs matched.
- Real Git fixtures used temporary homes and local bare remotes. After rejecting
  a stale push, the remote retained both accepted changes and excluded the failed
  branch. Repeating preparation kept the same commit. A changed check input or
  environment required a rerun. Unchanged evidence still requires confirmation.
- Forced a checkout interruption and a locked index during handoff. Retrying
  preserved each assignment and tested commit. Simultaneous requests for the
  same file produced one owner. Cleanup preserved checked-out and advanced
  branches. Local logs and reproductions are in `verification/runs/T-087/`.

### Independent review

`parallel_review` requested changes on `bb18a6a`. Reproduced the interrupted
cleanup, repeated merge conflict and wrong-branch promotion check. The fixes in
`c2a2aa9` also let an unrelated worker start during review without invalidating
the candidate. Regression checks now follow the resolution through integration.

Fresh Astra Extra High reviewer `recovery_review` passed tree `003200c0`
(`c2a2aa9` against `cc6e67f`) with no material findings. The reviewer ran
11 focused tests and exercised two successive conflicts against a divergent
local test remote. The tool rejected reversed merge parents, preserved all
four input commits, required fresh checks and detected a subsequent remote
change. No open review findings. The real remote and Release 2 remain untouched.
