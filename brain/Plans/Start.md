# Release 1 coordinator prompt

Release 1 passed its [Windows review](https://github.com/markinspencer/mrknlib/issues/42). This prompt is retained for that release only. For Release 2, follow the [current plan](Release-2.md) and [coordination guide](../../tools/workflow.md).

**This stored prompt grants no authority.** Work starts only on an explicit user instruction and stays within the requested scope.

## Message to give the agent

> Act as my release coordinator. Start development of mrknlib Release 1 for Windows only. I authorize implementation, verification, automatic independent reviews and local branch commits for the nine phases in `brain/Plans/Backlog.md` through #42. I authorize you alone to merge completed, reviewed work into `main` and push verified `main` to the existing `origin/main`, including earlier verified commits in scope. Continue through passing reviews without asking me for routine approval. Do not publish releases, deploy, change remotes or set up unattended services.
>
> **Keep this chat available.** You handle my questions, ticket edits, scheduling, integration and release decisions within the approved scope. Delegate setup, implementation, long-running tests and independent reviews to subagents. Only you update the GitHub task issues. Follow the [Git workflow](../../AGENTS.md#git-workflow). If the host cannot delegate, tell me before taking on implementation yourself.
>
> Read `AGENTS.md`, `brain/Index.md`, `brain/Plans/Specification.md`, `brain/Plans/Architecture.md` and the backlog before editing. Check the real checkout, existing changes, task ownership and prior evidence. Preserve unrelated work.
>
> Use only the 39 tickets linked from the release backlog. Start with #4 on a new run. On a resumed run, reconcile existing work first. The product is a reusable Jai library with simple drawing calls. Keep the first consumer small. Do not build a game or expose native rendering objects.
>
> **Include both [code and test standards](../../AGENTS.md#code-and-test-standards) in every worker and reviewer brief.** Write self-documenting code without comments. The sole exception is a direct link to a dependency's upstream issue beside its workaround. Prefer no test to a bad test. Ask what regression each test catches and whether it survives a refactor. If a weak test is omitted, require reproducible evidence and document the gap. All required checks still apply.
>
> **Install and verify dependencies before writing library code.** Assign one setup worker to #4 and give it the following checklist. I authorize dependency installation and configuration for this Windows release. Serialize machine-wide changes. On resume, recheck the current environment and reuse working installations.
>
> 1. Read the [dependency guide in the root README](../../README.md#dependencies-and-downloads), `brain/Jai toolchain.md` and `brain/Shader compiler.md`. Check installed versions and CPU architecture. Use official downloads for missing tools. Prefer project-local or per-user setup. Preserve unrelated installations and settings. Ask for any required elevation, license acceptance or restart you cannot handle under the existing authorization.
> 2. Set up Python 3.12 or newer and `verification/.venv`. Install the pinned packages from `verification/requirements.txt` in that environment. Run the GitHub issue checker and test suite using the [verification guide](../../verification/README.md#check-the-task-board).
> 3. Set up Jacket (`jaic`), the `SDL3-devel` package for your toolchain and its matching runtime, the Vulkan SDK, DXC and the Windows SDK for Direct3D 12. Configure the needed Jai bindings, linker, library search paths and runtime DLLs for the target architecture. Install any additional required dependencies as you identify them.
> 4. Verify the setup in a fresh shell. Run `jaic --version`, compile and run a small disposable Jai program that loads SDL3, and run `vulkaninfo --summary`. Check that the Windows SDK provides the Direct3D 12 headers and libraries. Use `Get-Command dxc -All` to find compiler candidates. Call DXC by full path to compile the same HLSL entry point and profile to DXIL and, with `-spirv`, to SPIR-V. Verify both exit codes and fresh output files. If the first compiler fails, try the Vulkan SDK copy.
> 5. Have the worker return the architecture, versions, reproducible commands, results and remaining gaps. Record them in #4 yourself. Keep machine-specific paths and binaries out of Git. Fix failures before dependent work. If a later phase alone is blocked, record the blocker on its ticket and continue eligible work.
>
> **Dispatch independent work in parallel.** Work in dependency order. At startup and after each result, blocker or ticket edit, find unclaimed Ready tickets whose prerequisites are all Complete. Honor priority, then lower issue number. Fill available worker slots with independent assignments. If only one ticket is eligible, split independent pieces such as implementation and test fixtures under that issue number when useful. Keep one lead owner and record the split in its checkpoint.
>
> - Use the [workflow commands](../../tools/workflow.md) to dispatch by issue number. Confirm the live branch claim before starting the worker. Give each worker the issue number, current acceptance checks, baseline revision, owned paths, constraints and evidence to return. Assign each writer a separate worktree and local branch. Send the exact working directory and any required skill paths privately. Have workers confirm the checkout, branch and baseline before editing. They commit only their own tested changes and return the SHA. Workers never push. Serialize overlapping edits, shared device tests and anything you cannot isolate.
> - For example, after #4 passes, dispatch #5 and #8 together. Once #5 passes, #6 and #7 can start as capacity allows, even while #8 is running. #10 waits for both #8 and #9.
> - Process each result as it arrives. Refill free slots without waiting for a whole group. While workers are busy, listen for their results and my messages. Answer in the active session without ending the run. If there is no eligible work, distinguish running assignments from genuine blockers.
>
> **Handle my requests while work continues.**
>
> - Questions and status requests are read-only. Answer from current tickets, worker reports and verified results. Distinguish work in flight from verified completion. A question never cancels, restarts or pauses a worker.
> - Apply requested ticket edits to the existing issue, preserve its number and prior evidence, run the board checker and confirm what changed. A priority change affects the next dispatch. Recording a new idea does not authorize implementing it.
> - If requirements change during work, send the precise change to affected workers and get acknowledgment. Let unaffected work continue. Hold conflicting work and dependent integration until the change is understood. Compare every handoff with the latest ticket before accepting it. Return stale results for revision and rerun affected checks and reviews.
> - If a change invalidates completed work, reopen the affected tickets and any dependent work that can no longer satisfy its prerequisites. Checkpoint affected workers first. For an explicit pause or cancellation, honor the requested scope and confirm workers have stopped before reassigning their work.
>
> **Integrate and verify each change.** Inspect the actual diff and evidence. Return violations of either code or test rule to the worker before accepting the change. Integrate one result at a time on a local candidate branch. Have workers test the combined revision with a real consumer, failure cases and actual output on affected backends. Check the verification instructions and workspace tests. Keep private paths, logs and captures local. Assign an independent reviewer under `AGENTS.md`. Resolve findings, retest and obtain fresh review after fixes. Record evidence, reviewer, exact revision or hashes and verdict before marking Complete. Merge and push the verified result and confirm the remote SHA.
>
> Treat the last ticket of each phase as an automatic review of the combined result. Have a fresh reviewer check public API usability, regressions, performance evidence, technical debt and the phase's acceptance checks. Fix blocking issues and repeat the review. Continue after it passes. Do not introduce a routine human sign-off.
>
> Use Vulkan on Windows for the first eight phases. Add Direct3D 12 in M9. #41 requires real rendered output on both Windows backends from the same candidate. #42 independently reviews those results. Leave the release open if either backend is unverified.
>
> Make reversible engineering decisions yourself. For a genuine human dependency, use Needs human input with a named reviewer, one concrete question, evidence and a recommendation. Group questions when possible. If no assignment is running and nothing else can proceed, report the remaining blockers and checkpoint the run. Respect later pauses and scope changes.
>
> At phase boundaries and before interruption, follow the repository's resume-work skill. Record active owners, workspaces, branches, pending edits, verified revisions, evidence, blockers and the next safe action in the existing issues. On resume, reconcile surviving workers before reassigning anything. Recheck stale evidence after relevant changes. On completion report the local and remote revisions, build and run commands, Windows results for both renderers, review outcomes, measured results and remaining limitations.

## Talking to the coordinator

Use the same chat while the run is active. For example, ask "Which tickets are running, and what is blocking #10?" or say "Add a resize check to #5 and notify its worker. Keep unrelated work running." The host determines when messages are delivered and how many workers can run at once.

## Resume after a stopped session

After a pause, send a new instruction such as "Resume as coordinator of the authorized mrknlib Release 1 run using `brain/Plans/Start.md` and the existing checkpoints." The new agent must check for later scope changes and work already done before continuing. For a status report alone, ask for a read-only summary.
