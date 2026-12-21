---
status: Complete
priority: Normal
milestone: Project setup
depends_on: [T-002]
question:
reviewer:
---

## Outcome

Use mrknlib as the project name locally and on GitHub.

## Scope

Rename the project directory, reconnect its Obsidian vault and publish the
repository on a public main branch. Keep local configuration and private
history off the remote. Leave graphics work alone.

## Acceptance checks

- [x] Confirm the checkout and project headings use mrknlib.
- [x] Open the task board from the new location and run the workspace checks.
- [x] Confirm GitHub lists mrknlib as public and origin/main matches local main.

## Context

The checkout started with five local commits and no remote.

## Human input

## Progress and verification

The initial task check accepted both completed tasks and all 15 tests passed.

An independent publication reviewer checked revision `46edbb0` against the
five original snapshots. The file trees matched, all public commits used the
GitHub no-reply address and the workspace tools were unchanged. The review found
no exposed local settings or obvious secrets. Pattern checks cannot rule out
every kind of sensitive content.

All 1,123 files matched their pre-move SHA-256 hashes before refreshing the
local Python launchers. The original directory was empty and removed.
Obsidian opened the board from `mrknlib/brain` and displayed all three tasks.
From the new checkout, `git fsck --full`, `python verification/check_tasks.py`
and all 15 tests in `python -m unittest discover -s verification` passed.

GitHub reported a public repository with main as its default branch.
`git ls-remote origin refs/heads/main` matched the local revision `46edbb0`
before this completion record.
