---
status: Complete
priority: Normal
milestone:
depends_on: [T-045]
owner:
question:
reviewer:
---

## Outcome

Reclaim local space used by Release 1 builds and retired worktrees.
Keep the verification evidence accessible.

## Scope

Clean the three finished worker checkouts and generated build outputs.
Preserve branch tips, the main checkout, configured tools, local review
records and verification files. Keep machine-specific archives local.

## Acceptance checks

- [x] Confirm all three workers were inactive, clean and merged. List the remaining Git worktrees and check the original branch tips.
- [x] Verify the contents of every worker evidence file against its saved copy and recheck the main evidence against its original hashes.
- [x] Check that temporary builds are gone, measure the change in available space and verify the task board and existing test environment.

## Context

[Windows release audit](T-045%20Review%20the%20Windows%20release.md)

## Human input

The user requested cleanup of temporary builds and worktrees while
keeping the verification evidence.

## Checkpoint

Only the main checkout remains. The worker evidence is in three
verified local archives. The main evidence still uses its original
paths. Free space increased by 6.70 GiB.

## Progress and verification

### Worker archives

The Release 1 audit finished on `0212a50`. All three worktrees were
inactive, clean and merged. The following local ZIP files retain
the original worker-relative paths under `verification/runs/`,
including captures, logs, scripts, fixtures and negative controls.
The archives also include each worker's ignored build and test cache.

| Archive | Preserved local branch | Commit | Files |
| --- | --- | --- | ---: |
| mrkn-r1-a.zip | codex/t042-audio | bdab7bc | 17,556 |
| mrkn-r1-b.zip | codex/t042-guide | cc30907 | 17,817 |
| mrkn-r1-c.zip | codex/t042-clients | b7311ad | 20,184 |

Open `verification/runs/T-053/cleanup/` in the original main checkout.
For worker evidence, open the corresponding archive and follow
the task's path inside it. The archives and their manifests are
local and excluded from Git.

Each archive was checked against the original file list, sizes and
SHA-256 hashes. The coordinator compared the original files again
before removing each worktree. See `archives.csv`, the three JSON
manifests and the per-worker logs. Git reported a permission error
on the second worker's last directory. It had already unregistered
that checkout. The remaining directory was empty and was removed
without recursion. Only the main worktree remains.

### Main checkout

The coordinator removed six generated build files and two Python
cache files. See `main-build.csv`. A fresh standalone build produced
`RGBA 17 83 211 255` with the installed toolchain. Its temporary
outputs were also removed. See `consumer.log`.

The 40 original task folders under `verification/runs/` remain at
their original paths. This includes builds retained as test evidence.
Windows applied NTFS compression to 10,950 files of at least 32 KiB.
The full comparison to `main.json` matched all 92,255 files by path,
size and SHA-256, plus the original 14,283 directories. All 74 saved
review records also matched the release log. See `main-verify.log`,
`reviews.csv` and `compression.txt`.

### Independent review and repeat checks

Independent reviewer check_cleanup verified the ZIPs against their
manifests, including all 55,557 file hashes and 8,807 directories.
The reviewer confirmed the retained branches and main paths, checked
every compressed file's size and attributes and independently hashed
466 files including verdicts, scripts and timing data. The coordinator
ran the full main comparison separately. The review passed. All 15
workspace tests and the task checker passed.

The Windows drive had 1.40 GiB free before cleanup and 8.10 GiB
afterward, a net gain of 6.70 GiB. See `outcome.txt` for byte counts.
The ZIP files occupy 714,892,745 bytes on the same drive.

Run `git worktree list` and `git branch --merged main --list 'codex/t042-*'`
to check the checkout and branches. Use the local `cleanup/README.md`
for the archive checks. The main snapshot compares the original set
of files. New verification runs can change that set.
