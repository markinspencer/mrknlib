# Contributing

## Issues

Search [open and closed issues](https://github.com/markinspencer/mrknlib/issues?q=is%3Aissue) before opening a report. Add useful reproduction details or context to an existing issue when it covers the same topic. Remove credentials, private paths and other sensitive information from examples and logs.

Use [New issue](https://github.com/markinspencer/mrknlib/issues/new/choose) for a bug report, feature request, or contributor question and design discussion. Keep discussion in the issue and its comments. Describe the problem, relevant context and the behavior you observed or propose.

New issues are proposals or reports awaiting triage. Use a short title describing the problem or outcome. GitHub supplies the number. Refer to it as `#54` in discussions. Maintainers link [accepted work](https://github.com/markinspencer/mrknlib/issues?q=is%3Aissue%20label%3Atask) to its original report and apply the `task` label after triage. Only an explicit start instruction authorizes development.

## Changes

Keep changes focused and describe the observable result and verification in your pull request. Follow [AGENTS.md](AGENTS.md) for project conventions.

### Commits

Use `type(scope): description (#issue)`. For example, `feat(textures): load PNG images (#74)` links the change to its issue. Use a lowercase scope, a short action and the assigned GitHub number. Mention related issues with neutral references. The coordinator closes issues after verification.

Mark breaking changes with `!` before the colon or a `BREAKING CHANGE:` footer. Describe how callers can migrate. See the [commit types and preflight check](tools/workflow.md#worker-commits). The coordinator generates branch names for managed work.

### Code and tests

Use clear names, types and small functions. Write code without comments. The exception is a direct link to a verified issue in a dependency's upstream tracker beside the workaround. Keep design rationale in project notes.

Test observable behavior against expectations derived from the requirement. A useful test catches a regression and survives a behavior-preserving refactor. Avoid tests that repeat implementation details, assert mock setup or private call order, rely on flaky timing, or exist only for coverage. Record gaps and reproducible checks when a useful test is unavailable. Never weaken existing checks or waive required tests.

### Verification

Follow the [verification guide](verification/README.md) for affected features. For graphics changes, inspect rendered output on each affected Windows backend, Vulkan and Direct3D 12. Build success or device initialization alone does not establish that frames render. Release candidates require the [Windows checklist](verification/scenarios/windows.md), including both backends on the same revision. The R3 and R4 candidates follow the [release checks of their plan](brain/Plans/Release-3-4.md#release-checks). New 2D drawing is checked on Vulkan, with a short check of the existing scenes on Direct3D 12. Report commands, observed results and any missing evidence.
