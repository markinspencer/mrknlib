import json
import os
import shutil
import subprocess
import sys
import tempfile
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
REVIEW_REPORT = (
    "## Acceptance checks\n- [x] Read back the output.\n"
    "## Progress and verification\nRead the expected output on the combined revision."
)


class WorkflowTest(unittest.TestCase):
    def setUp(self):
        directory = tempfile.TemporaryDirectory()
        self.addCleanup(directory.cleanup)
        self.home = Path(directory.name).resolve()
        self.repo = self.home / "fixture"
        self.issues = self.home / "issues.json"
        self.repo.mkdir()
        self.env = {key: value for key, value in os.environ.items() if not key.upper().startswith("GIT_")}
        self.env.update(
            HOME=str(self.home),
            USERPROFILE=str(self.home),
            GIT_CONFIG_GLOBAL=os.devnull,
            GIT_CONFIG_NOSYSTEM="1",
            GIT_ALLOW_PROTOCOL="file",
            PYTHONIOENCODING="utf-8",
            MRKNLIB_TEST_ISSUES=str(self.issues),
        )
        self.git("init", "-b", "main")
        self.git("config", "user.name", "Workflow Test")
        self.git("config", "user.email", "workflow@example.invalid")
        for name in (
            ".gitignore", "tools/workflow.py", "tools/workflow_policy.py",
            "tools/github_issues.py", "tools/conventions.py", "verification/check_tasks.py",
            "verification/fixtures/issue-template.md",
        ):
            target = self.repo / name
            target.parent.mkdir(parents=True, exist_ok=True)
            shutil.copyfile(ROOT / name, target)
        self.scopes = {
            "11": ["a.txt"],
            "12": ["b.txt"],
            "13": ["c.txt"],
            "14": ["a.txt"],
            "15": ["d.txt"],
        }
        def connection(items):
            return {"nodes": items, "pageInfo": {"hasNextPage": False}}

        nodes = [{
            "number": int(task), "title": "Verify the fixture",
            "body": "## Acceptance checks\n\n- [ ] Read back the output.\n\n## Checkpoint\n\n## Progress and verification",
            "labels": connection([{"name": name} for name in ("task", "status: ready", "priority: normal", "type: feature")]),
            "state": "OPEN", "stateReason": None, "milestone": {"title": "Sample"},
            "blockedBy": connection([]), "assignees": connection([]),
        } for task in self.scopes]
        self.issues.write_text(json.dumps(nodes), encoding="utf-8")
        self.git("add", ".")
        self.git("commit", "-m", "Create fixture")
        origin = self.home / "origin.git"
        self.git("init", "--bare", "-b", "main", origin)
        self.git("remote", "add", "origin", origin)
        self.git("push", "-u", "origin", "main")

    def run_command(self, args, checkout=None):
        return subprocess.run(
            args, cwd=checkout or self.repo, env=self.env,
            capture_output=True, text=True, encoding="utf-8", timeout=30,
        )

    def git(self, *args, checkout=None):
        result = self.run_command(("git", *args), checkout)
        self.assertEqual(result.returncode, 0, result.stderr)
        return result.stdout.strip()

    def workflow(self, *args, succeeds=True):
        result = self.run_command((sys.executable, "-B", ROOT / "verification/fixtures/workflow_cli.py", *args))
        if succeeds:
            self.assertEqual(result.returncode, 0, result.stderr)
            return json.loads(result.stdout)
        self.assertNotEqual(result.returncode, 0, result.stdout)
        return result.stderr

    def dispatch(self, *tasks):
        path = self.home / "scopes.json"
        path.write_text(json.dumps({task: self.scopes[task] for task in tasks}), encoding="utf-8")
        assignments = self.workflow("dispatch", path)
        for task, assignment in assignments.items():
            checkout = Path(assignment["checkout"])
            self.assertTrue(checkout.resolve().is_relative_to(self.home))
            issues = json.loads(self.issues.read_text(encoding="utf-8"))
            issue = next(n for n in issues if n["number"] == int(task))
            self.assertRegex(assignment["branch"], rf"^codex/feat/{task}-verify-the-fixture-[0-9a-f]{{8}}$")
            self.assertIn("status: in progress", [label["name"] for label in issue["labels"]["nodes"]])
            self.assertIn(assignment["branch"], issue["body"])
        return assignments

    def commit_output(self, checkout, name="a.txt", issue="11", message=None):
        (checkout / name).write_text("observed output\n", encoding="utf-8")
        self.git("add", name, checkout=checkout)
        subject = message or f"test(fixture): write {name} (#{issue})"
        self.git("commit", "-m", subject, checkout=checkout)
        return self.git("rev-parse", "HEAD", checkout=checkout)

    def queue(self, sha, succeeds=True):
        return self.workflow("queue", "11", sha, "--passed", "Read back the output", succeeds=succeeds)

    def test_branch_type_override_and_title_edits_preserve_the_claim(self):
        scope = self.home / "scopes.json"
        scope.write_text('{"11":{"paths":["a.txt"],"type":"perf"}}', encoding="utf-8")
        job = self.workflow("dispatch", scope)["11"]
        self.assertRegex(job["branch"], r"^codex/perf/11-verify-the-fixture-[0-9a-f]{8}$")
        self.assertEqual(self.workflow("show", "11")["owner"], job["branch"])
        issues = json.loads(self.issues.read_bytes())
        issues[0]["title"] = "Revised outcome"
        self.issues.write_text(json.dumps(issues), encoding="utf-8")
        self.assertEqual(self.workflow("resume", "11")["branch"], job["branch"])
        self.assertEqual(self.git("branch", "--show-current", checkout=job["checkout"]), job["branch"])

    def test_conflicting_branch_prefix_does_not_reserve_a_checkout(self):
        self.git("branch", "codex/feat")
        original = self.issues.read_bytes()
        scope = self.home / "scopes.json"
        scope.write_text('{"11":{"paths":["a.txt"],"type":"perf"},"12":["b.txt"]}', encoding="utf-8")
        error = self.workflow("dispatch", scope, succeeds=False)
        self.assertIn("codex/feat", error)
        self.assertEqual(self.workflow("status")["jobs"], {})
        self.assertEqual(self.issues.read_bytes(), original)
        self.assertEqual(self.git("branch", "--list", "codex/*").strip(), "codex/feat")
        scope.write_text('{"12":{"paths":["b.txt"],"type":"perf"}}', encoding="utf-8")
        job = self.workflow("dispatch", scope)["12"]
        self.assertTrue(job["branch"].startswith("codex/perf/12-"))

    def test_bad_branch_type_cannot_partially_dispatch(self):
        scope = self.home / "scopes.json"
        scope.write_text('{"11":["a.txt"],"12":{"type":"../../bad","paths":["b.txt"]}}', encoding="utf-8")
        original = self.issues.read_bytes()
        self.workflow("dispatch", scope, succeeds=False)
        self.assertEqual(self.issues.read_bytes(), original)
        self.assertEqual(self.workflow("status")["jobs"], {})
        self.assertEqual(self.git("branch", "--list", "codex/*"), "")

    def test_lint_and_notes_work_in_a_worker_without_installed_packages(self):
        job = self.dispatch("11")["11"]
        path = Path(job["checkout"])
        head = self.commit_output(path)
        command = (sys.executable, "-B", "-S", "tools/workflow.py")
        lint = self.run_command((*command, "lint", "11", job["base"]), checkout=path)
        self.assertEqual(lint.returncode, 0, lint.stderr)
        self.assertEqual(json.loads(lint.stdout)["head"], head)
        notes = self.run_command((*command, "notes", job["base"]), checkout=path)
        self.assertEqual(notes.returncode, 0, notes.stderr)
        self.assertIn("write a.txt (#11)", json.loads(notes.stdout)["markdown"])

    def test_queue_rejects_an_earlier_wrong_issue_and_preserves_the_checkout(self):
        job = self.dispatch("11")["11"]
        path = Path(job["checkout"])
        wrong = self.commit_output(path, issue="12")
        (path / "a.txt").write_text("second version\n", encoding="utf-8")
        self.git("commit", "-am", "fix(fixture): correct output (#11)", checkout=path)
        head = self.git("rev-parse", "HEAD", checkout=path)
        error = self.queue(head, succeeds=False)
        self.assertIn(wrong[:12], error)
        self.assertEqual(self.git("rev-parse", "HEAD", checkout=path), head)
        self.assertEqual(self.workflow("resume", "11")["checkout"], str(path))

    def test_queue_rejects_unscoped_messages_and_body_closers_before_handoff(self):
        job = self.dispatch("11")["11"]
        path = Path(job["checkout"])
        bad = self.commit_output(path, message="Write output (#11)")
        self.assertIn(bad[:12], self.queue(bad, succeeds=False))
        self.git("commit", "--amend", "-m", "fix(core): change output (#11)", "-m", "Closes #11", checkout=path)
        closing = self.git("rev-parse", "HEAD", checkout=path)
        self.assertIn(closing[:12], self.queue(closing, succeeds=False))
        self.assertEqual(self.git("branch", "--show-current", checkout=path), job["branch"])
        self.git("commit", "--amend", "-m", "fix(core): change output (#11)", checkout=path)
        self.queue(self.git("rev-parse", "HEAD", checkout=path))

    def test_breaking_changes_require_acknowledgement_for_each_affected_issue(self):
        jobs = self.dispatch("11", "12")
        a = self.commit_output(Path(jobs["11"]["checkout"]), message="feat(api)!: replace output (#11)")
        b = self.commit_output(Path(jobs["12"]["checkout"]), "b.txt", message=(
            "refactor(core): change layout (#12)\n\nBREAKING CHANGE:\n  Migrate the consumer."
        ))
        self.queue(a)
        self.workflow("queue", "12", b, "--passed", "Checked B")
        candidate = self.workflow("prepare", "11", "12")
        self.assertEqual(candidate["breaking"], {"11": [a], "12": [b]})
        self.workflow("check", candidate["sha"], succeeds=False)
        self.workflow("check", candidate["sha"], "--reviewed-breaking", "11", succeeds=False)
        self.workflow("check", candidate["sha"], "--reviewed-breaking", "11", "12")
        self.assertFalse((self.repo / "a.txt").exists())
        self.assertEqual(self.workflow("status")["jobs"]["11"]["sha"], a)

    def test_notes_cover_only_the_requested_range_and_exclude_integration_merges(self):
        base = self.git("rev-parse", "HEAD")
        jobs = self.dispatch("11", "12")
        a = self.commit_output(Path(jobs["11"]["checkout"]), message="feat(api)!: replace output (#11)")
        b = self.commit_output(Path(jobs["12"]["checkout"]), "b.txt", message="fix(core): retain input (#12)")
        self.queue(a)
        self.workflow("queue", "12", b, "--passed", "Checked B")
        head = self.workflow("prepare", "11", "12")["sha"]
        notes = self.workflow("notes", base, head)["markdown"]
        self.assertIn("## Breaking changes", notes)
        self.assertIn("## Fixes", notes)
        self.assertEqual(notes.count("replace output (#11)"), 1)
        self.assertEqual(notes.count("retain input (#12)"), 1)
        self.assertNotIn("Integrate", notes)
        self.assertNotIn("Create fixture", notes)
        self.workflow("notes", head, base, succeeds=False)
        self.assertEqual(self.git("rev-parse", "HEAD"), base)
        self.assertEqual(self.git("tag", "--list"), "")

    def test_local_lint_works_without_a_board_and_leaves_history_intact(self):
        self.issues.unlink()
        base = self.git("rev-parse", "HEAD")
        head = self.commit_output(self.repo, message="feat(api)!: replace the entry point (#11)")
        self.assertEqual(self.workflow("lint", "11", base)["breaking"], [head])
        self.assertIn(head[:12], self.workflow("lint", "12", base, head, succeeds=False))
        self.workflow("lint", "11", base, base, succeeds=False)
        self.assertEqual(self.git("rev-parse", "HEAD"), head)
        self.assertEqual(self.git("status", "--porcelain"), "")

    def test_release_notes_keep_historical_subjects_and_hide_commit_bodies(self):
        base = self.git("rev-parse", "HEAD")
        self.commit_output(self.repo, message="Original subject\n\nInternal discussion")
        self.issues.unlink()
        result = self.workflow("notes", base)
        self.assertIn("## Other changes", result["markdown"])
        self.assertIn("Original subject", result["markdown"])
        self.assertNotIn("Internal discussion", result["markdown"])

    def test_only_canonical_issue_numbers_select_work(self):
        original = self.issues.read_bytes()
        scope = self.home / "scopes.json"
        for value in ("#11", "011", "T-001", "0", "-11", "１１"):
            with self.subTest(value=value):
                self.assertIn("positive GitHub issue number", self.workflow("show", value, succeeds=False))
                scope.write_text(json.dumps({"11": ["a.txt"], value: ["b.txt"]}), encoding="utf-8")
                self.assertIn("positive GitHub issue number", self.workflow("dispatch", scope, succeeds=False))
        self.assertEqual(self.issues.read_bytes(), original)
        self.assertEqual(self.git("branch", "--format=%(refname:short)"), "main")
        self.assertEqual(set(self.dispatch("11")), {"11"})

    def test_dispatch_uses_numeric_order_and_skips_native_claims_and_blockers(self):
        nodes = json.loads(self.issues.read_bytes())
        nodes[0]["assignees"]["nodes"] = [{"login": "octocat"}]
        nodes[1]["blockedBy"]["nodes"] = [{
            "number": 11, "title": nodes[0]["title"], "repository": {"nameWithOwner": "markinspencer/mrknlib"},
        }]
        nodes[4]["number"] = 2
        self.scopes["2"] = self.scopes.pop("15")
        self.issues.write_text(json.dumps(nodes), encoding="utf-8")
        path = self.home / "scopes.json"
        path.write_text(json.dumps(self.scopes), encoding="utf-8")
        self.assertEqual(list(self.workflow("dispatch", path, "--limit", "1")), ["2"])
        self.assertEqual(list(self.dispatch("11", "12", "13")), ["13"])
        self.assertEqual(self.workflow("show", "11")["assignees"], ["octocat"])
        self.assertEqual(self.workflow("show", "12")["depends_on"], ["11"])

    def test_legacy_queue_blocks_dispatch_and_preserves_ref_and_state(self):
        job = self.dispatch("11")["11"]
        checkout = Path(job["checkout"])
        sha = self.commit_output(checkout)
        legacy_branch = "codex/t-001-1234abcd"
        self.git("branch", "-m", legacy_branch, checkout=checkout)
        stored = self.workflow("status")
        stored["jobs"]["T-001"] = stored["jobs"].pop("11") | {"task": "T-001", "branch": legacy_branch}
        queue = self.repo / ".git/mrknlib-workflow/queue.json"
        original = json.dumps(stored).encode()
        queue.write_bytes(original)
        original_issues = self.issues.read_bytes()
        scope = self.home / "scopes.json"
        scope.write_text(json.dumps({"12": ["b.txt"]}), encoding="utf-8")
        for command in (("status",), ("dispatch", scope), ("resume", "11")):
            self.assertIn("Invalid workflow queue", self.workflow(*command, succeeds=False))
        self.assertEqual(queue.read_bytes(), original)
        self.assertEqual(self.issues.read_bytes(), original_issues)
        self.assertEqual(self.git("branch", "--show-current", checkout=checkout), legacy_branch)
        self.assertEqual(self.git("rev-parse", legacy_branch), sha)
        self.assertEqual(self.git("branch", "--list", "codex/*/12-*"), "")

    def test_dirty_work_is_preserved_and_clean_commit_can_be_queued(self):
        checkout = Path(self.dispatch("11")["11"]["checkout"])
        sha = self.commit_output(checkout)
        draft = checkout / "draft.txt"
        draft.write_text("work in progress", encoding="utf-8")
        self.queue(sha, succeeds=False)
        self.assertEqual(draft.read_text(encoding="utf-8"), "work in progress")
        self.assertEqual(self.git("rev-parse", "HEAD", checkout=checkout), sha)
        draft.unlink()
        self.queue(sha)

    def test_queue_rejects_unowned_path_even_when_later_commit_reverts_it(self):
        checkout = Path(self.dispatch("11")["11"]["checkout"])
        scoped = self.commit_output(checkout)
        unowned = self.commit_output(checkout, "other.txt")
        self.git("revert", "--no-commit", unowned, checkout=checkout)
        self.git("commit", "-m", "revert(fixture): undo unowned edit (#11)", checkout=checkout)
        self.assertEqual(self.git("diff", scoped, "HEAD", checkout=checkout), "")
        reverted = self.git("rev-parse", "HEAD", checkout=checkout)
        error = self.queue(reverted, succeeds=False)
        self.assertIn("Outside assignment", error)
        self.assertEqual(self.git("rev-parse", "HEAD", checkout=checkout), reverted)
        self.assertEqual((checkout / "a.txt").read_text(encoding="utf-8"), "observed output\n")

    def test_queue_releases_a_slot_but_keeps_the_path_reserved(self):
        assignments = self.dispatch(*self.scopes)
        self.assertEqual(set(assignments), {"11", "12", "13"})
        checkout = Path(assignments["11"]["checkout"])
        report = Path(assignments["11"]["runs"]) / "observation"
        report.write_text("first task", encoding="utf-8")
        self.queue(self.commit_output(checkout))
        next_jobs = self.dispatch("14", "15")
        self.assertEqual(set(next_jobs), {"15"})
        self.assertEqual(next_jobs["15"]["checkout"], str(checkout))
        self.assertFalse((Path(next_jobs["15"]["runs"]) / "observation").exists())
        self.assertEqual(report.read_text(encoding="utf-8"), "first task")

    def test_check_rejects_candidate_after_coordinator_head_moves(self):
        checkout = Path(self.dispatch("11")["11"]["checkout"])
        self.queue(self.commit_output(checkout))
        candidate = self.workflow("prepare", "11")["sha"]
        self.workflow("check", candidate)
        new_head = self.commit_output(self.repo, "main-update.txt")
        self.workflow("check", candidate, succeeds=False)
        self.assertEqual(self.git("rev-parse", "HEAD"), new_head)

    def test_another_worker_can_start_during_review_without_losing_the_claim(self):
        first = self.dispatch("11")["11"]
        self.queue(self.commit_output(Path(first["checkout"])))
        candidate = self.workflow("prepare", "11")
        self.git("switch", candidate["branch"])
        self.workflow("check", candidate["sha"], succeeds=False)
        self.git("switch", "main")
        scope = self.home / "next.json"
        scope.write_text(json.dumps({"12": ["b.txt"]}), encoding="utf-8")
        second = self.workflow("dispatch", scope)["12"]
        dirty = self.repo / "draft.txt"
        dirty.write_text("unrelated edit", encoding="utf-8")
        self.git("add", "draft.txt")
        self.workflow("check", candidate["sha"], succeeds=False)
        self.git("restore", "--staged", "draft.txt")
        dirty.unlink()
        self.workflow("check", candidate["sha"])
        self.git("merge", "--ff-only", candidate["sha"])
        self.assertEqual(self.git("rev-parse", "main"), candidate["sha"])
        self.assertEqual(self.workflow("show", "12")["owner"], second["branch"])
        self.assertEqual(self.git("branch", "--show-current", checkout=second["checkout"]), second["branch"])

    def test_batch_tracks_shared_inputs_and_rejects_an_advanced_worker(self):
        jobs = self.dispatch("11", "12")
        a, b = (Path(job["checkout"]) for job in jobs.values())
        first = self.commit_output(a)
        second = self.commit_output(b, "b.txt", "12")
        self.workflow("queue", "11", first, "--passed", "Read A using B",
                      "--inputs", "b.txt", "--environment", "windows")
        self.workflow("queue", "12", second, "--passed", "Checked B",
                      "--inputs", "b.txt", "--environment", "windows")
        batch = self.workflow("prepare", *jobs, "--environment", "windows")
        self.assertEqual(batch["checks"], {"11": "rerun", "12": "confirm unchanged evidence"})
        self.assertEqual(self.git("show", batch["sha"] + ":a.txt"), "observed output")
        self.assertEqual(self.git("show", batch["sha"] + ":b.txt"), "observed output")
        self.assertFalse((self.repo / "a.txt").exists())
        other = self.workflow("prepare", *jobs, "--environment", "other")
        self.assertEqual(other["checks"]["12"], "rerun")
        self.git("branch", "-f", jobs["12"]["branch"], other["sha"])
        self.workflow("check", other["sha"], succeeds=False)
        self.assertEqual(self.git("rev-parse", jobs["12"]["branch"]), other["sha"])

    def test_stale_push_reconciles_without_publishing_failed_work_or_replaying_a_merge(self):
        jobs = self.dispatch("11", "12")
        accepted = self.commit_output(Path(jobs["11"]["checkout"]))
        failed = self.commit_output(Path(jobs["12"]["checkout"]), "b.txt", "12")
        self.assertNotEqual(self.git("show", failed + ":b.txt"), "required second result")
        self.queue(accepted)
        self.workflow("prepare", "11", "12", succeeds=False)
        candidate = self.workflow("prepare", "11")["sha"]
        self.assertEqual(self.git("show", candidate + ":a.txt"), "observed output")
        self.workflow("check", candidate)
        self.git("merge", "--ff-only", candidate)

        other = self.home / "competing update"
        self.git("clone", self.home / "origin.git", other)
        self.git("config", "user.name", "Other", checkout=other)
        self.git("config", "user.email", "other@example.invalid", checkout=other)
        competing = self.commit_output(other, "other.txt")
        self.git("push", "origin", "main", checkout=other)
        stale = self.run_command(("git", "push", "origin", "main"))
        self.assertNotEqual(stale.returncode, 0)
        self.assertEqual(self.git("ls-remote", "origin", "refs/heads/main").split()[0], competing)

        revised = self.workflow("prepare", "11")["sha"]
        self.assertEqual(self.git("show", revised + ":a.txt"), "observed output")
        self.assertEqual(self.git("show", revised + ":other.txt"), "observed output")
        self.assertNotIn("b.txt", self.git("ls-tree", "--name-only", revised).splitlines())
        self.workflow("check", revised)
        self.git("merge", "--ff-only", revised)
        self.git("push", "origin", "main")
        self.assertEqual(self.git("ls-remote", "--heads", "origin").split(), [revised, "refs/heads/main"])
        history = self.git("rev-list", revised).splitlines()
        self.assertIn(accepted, history)
        self.assertIn(competing, history)
        self.assertNotIn(failed, history)
        self.assertEqual(self.workflow("prepare", "11")["sha"], revised)
        self.assertEqual(self.git("rev-parse", jobs["12"]["branch"]), failed)
        self.workflow("retire", "11", succeeds=False)
        self.assertEqual(self.git("rev-parse", jobs["11"]["branch"]), accepted)
        self.complete_first_task()
        self.workflow("retire", "11")
        self.assertEqual(self.git("branch", "--list", jobs["11"]["branch"]), "")
        self.assertEqual(self.git("rev-parse", jobs["12"]["branch"]), failed)
        self.assertEqual(self.git("show", "main:a.txt"), "observed output")

    def complete_first_task(self):
        issue = self.workflow("show", "11")
        body = self.home / "report.md"
        body.write_text(
            REVIEW_REPORT,
            encoding="utf-8",
        )
        self.workflow("update", "11", "--body", body, "--status", "Complete", "--expected", issue["revision"])
        self.assertEqual(self.workflow("show", "11")["status"], "Complete")
        saved = json.loads(self.issues.read_bytes())[0]
        self.assertEqual((saved["state"], saved["stateReason"]), ("CLOSED", "COMPLETED"))
        self.assertEqual({label["name"] for label in saved["labels"]["nodes"]},
                         {"task", "priority: normal", "type: feature"})

    def set_issue_scope(self, kind, phase=None):
        nodes = json.loads(self.issues.read_bytes())
        issue = nodes[0]
        labels = issue["labels"]["nodes"]
        next(label for label in labels if label["name"] == "type: feature")["name"] = f"type: {kind}"
        if phase:
            labels.append({"name": f"phase: {phase}"})
            issue["milestone"] = {"title": "R3 · Future release"}
        self.issues.write_text(json.dumps(nodes), encoding="utf-8")

    def update_first_task(self, body, status, succeeds=True):
        issue = self.workflow("show", "11")
        report = self.home / "report.md"
        report.write_text(body, encoding="utf-8")
        return self.workflow("update", "11", "--body", report, "--status", status,
                             "--expected", issue["revision"], succeeds=succeeds)

    def test_phase_review_requires_visible_reflection_before_close(self):
        self.set_issue_scope("review", "M14")
        original = self.issues.read_bytes()
        reason = "No new lesson — <!-- why -->The review confirmed the recorded recovery procedure.<!-- end -->"
        for reflection in (
            "",
            "\n```md\n## Phase reflection\n" + reason + "\n```",
            "\n<!--\n## Phase reflection\n" + reason + "\n-->",
            "\n## Phase reflection\nNo new lesson — <!-- omitted reason -->",
            "\n## Phase reflection\nNo new lesson —",
            "\n## Phase reflection\nNo new lesson - <reason>",
            "\n## Phase reflection\nNo new lesson - <span></span>",
            "\n## Phase reflection\nNo new lesson - [ ](https://example.invalid)",
        ):
            with self.subTest(reflection=reflection):
                error = self.update_first_task(REVIEW_REPORT + reflection, "Complete", succeeds=False)
                self.assertIn("Phase reflection", error)
                self.assertEqual(self.issues.read_bytes(), original)
        reminder = self.workflow("show", "11")["phase_reflection"]
        self.assertIn("brain-reflect", reminder)
        self.assertIn("before", reminder)
        report = REVIEW_REPORT + "\n## Phase reflection\n" + reason
        self.assertEqual(self.update_first_task(report, "Complete")["status"], "Complete")
        saved = self.workflow("show", "11")
        self.assertEqual(saved["body"], report)
        self.assertNotIn("phase_reflection", saved)

    def test_phase_review_ignores_reflection_in_consecutive_html_comments(self):
        self.set_issue_scope("review", "M14")
        original = self.issues.read_bytes()
        report = (
            REVIEW_REPORT + "\n<!-- first --> <!--\n## Phase reflection\n"
            "No new lesson - Hidden in the second comment.\n## Other\n-->"
        )
        error = self.update_first_task(report, "Complete", succeeds=False)
        self.assertIn("Phase reflection", error)
        self.assertEqual(self.issues.read_bytes(), original)
        report += "\n\n## Phase reflection\nNo new lesson - The review confirmed the recorded procedure."
        self.assertEqual(self.update_first_task(report, "Complete")["status"], "Complete")
        self.assertEqual(self.workflow("show", "11")["body"], report)

    def test_phase_review_checks_notes_and_links_committed_on_main(self):
        self.set_issue_scope("review", "M14")
        original = self.issues.read_bytes()
        memory = self.repo / "brain"
        memory.mkdir()
        index = memory / "Index.md"
        note = memory / "Output recovery.md"
        note.write_text("# Output recovery\nRead the output again after restarting.\n", encoding="utf-8")
        index.write_text(
            "## Project memory\n\n```md\n- [[Output recovery|Read the output again after restarting]]\n```\n"
            "- `[[Output recovery]]`\n\n- <!-- [[Output recovery]] -->\n"
            "## Tasks\n\n- [[Output recovery|Read the output again after restarting]]\n", encoding="utf-8")
        self.git("add", "brain")
        self.git("commit", "-m", "Record an unlinked fixture lesson")
        index.write_text("## Project memory\n\n- [[Output recovery|Read the output again after restarting]]\n",
                         encoding="utf-8")
        body = (REVIEW_REPORT + "\n## Phase reflection\n"
                "- `brain/Output recovery.md` — Read the output again after restarting.")
        error = self.update_first_task(body, "Complete", succeeds=False)
        self.assertIn("brain/Output recovery.md", error)
        self.assertEqual(self.issues.read_bytes(), original)
        note.write_text(" \n", encoding="utf-8")
        self.git("add", "brain")
        self.git("commit", "-m", "Link an empty fixture lesson")
        error = self.update_first_task(body, "Complete", succeeds=False)
        self.assertIn("brain/Output recovery.md", error)
        self.assertEqual(self.issues.read_bytes(), original)
        note.write_text("# Output recovery\nRead the output again after restarting.\n", encoding="utf-8")
        self.git("add", "brain")
        self.git("commit", "-m", "Record the linked fixture lesson")
        second_lesson = "\n- `brain/Second lesson.md` — Save the test input before restarting."
        report = body + second_lesson
        self.git("switch", "-c", "fixture-lessons")
        with index.open("a", encoding="utf-8") as stream:
            stream.write("- [[Second lesson]]\n")
        (memory / "Second lesson.md").write_text("Save the test input before restarting.\n", encoding="utf-8")
        self.git("add", "brain")
        self.git("commit", "-m", "Record the second fixture lesson")
        error = self.update_first_task(report, "Complete", succeeds=False)
        self.assertIn("brain/Second lesson.md", error)
        self.assertEqual(self.issues.read_bytes(), original)
        self.git("switch", "main")
        self.git("merge", "--ff-only", "fixture-lessons")
        for placeholder in ("<lesson>", "<span></span>"):
            with self.subTest(placeholder=placeholder):
                incomplete = body + "\n- `brain/Second lesson.md` - " + placeholder
                error = self.update_first_task(incomplete, "Complete", succeeds=False)
                self.assertIn("Phase reflection", error)
                self.assertEqual(self.issues.read_bytes(), original)
        self.assertEqual(self.update_first_task(report, "Complete")["status"], "Complete")
        self.assertEqual(self.workflow("show", "11")["body"], report)

    def test_phase_review_requires_a_visible_unbroken_index_link(self):
        self.set_issue_scope("review", "M14")
        original = self.issues.read_bytes()
        memory = self.repo / "brain"
        memory.mkdir()
        (memory / "Note.md").write_text("Repeat the check with the recorded input.\n", encoding="utf-8")
        index = memory / "Index.md"
        report = REVIEW_REPORT + "\n## Phase reflection\n- `brain/Note.md` - Repeat the check."
        for link in ("%%\n- [[Note]]\n%%", "- [[No`code`te]]", "- [[No%% hidden %%te]]",
                     "- [[No<!-- hidden -->te]]"):
            with self.subTest(link=link):
                index.write_text("## Project memory\n\n" + link + "\n", encoding="utf-8")
                self.git("add", "brain")
                self.git("commit", "-m", "Record an example inside the memory index")
                error = self.update_first_task(report, "Complete", succeeds=False)
                self.assertIn("brain/Note.md", error)
                self.assertEqual(self.issues.read_bytes(), original)
        index.write_text("## Project memory <!-- about the notes -->\n\n%%\n## Hidden heading\n%%\n\n"
                         "- <!-- visible link follows -->[[Note]] %% maintainer reminder %%\n", encoding="utf-8")
        self.git("add", "brain/Index.md")
        self.git("commit", "-m", "Link the fixture note")
        self.assertEqual(self.update_first_task(report, "Complete")["status"], "Complete")
        self.assertEqual(self.workflow("show", "11")["body"], report)

    def test_phase_review_rejects_hidden_nested_index_and_symlink_paths(self):
        self.set_issue_scope("review", "M14")
        original = self.issues.read_bytes()
        memory = self.repo / "brain"
        (memory / "Nested").mkdir(parents=True)
        (memory / "Index.md").write_text(
            "## Project memory\n- [[Index]]\n- [[.Hidden]]\n- [[Nested/Lesson]]\n- [[Shortcut]]\n",
            encoding="utf-8",
        )
        for name in (".Hidden.md", "Nested/Lesson.md", "Lesson.md"):
            (memory / name).write_text("Repeat the check with the recorded input.\n", encoding="utf-8")
        destination = self.git("hash-object", "-w", "brain/Lesson.md")
        self.git("add", "brain")
        self.git("update-index", "--add", "--cacheinfo", f"120000,{destination},brain/Shortcut.md")
        self.git("commit", "-m", "Record excluded fixture paths")
        for name in ("Index.md", ".Hidden.md", "Nested/Lesson.md", "Shortcut.md"):
            with self.subTest(name=name):
                body = REVIEW_REPORT + f"\n## Phase reflection\n- `brain/{name}` — Repeat the check."
                error = self.update_first_task(body, "Complete", succeeds=False)
                self.assertIn("Phase reflection", error)
                self.assertEqual(self.issues.read_bytes(), original)

    def test_reopened_phase_review_requires_a_new_reflection(self):
        self.set_issue_scope("review", "M14")
        report = REVIEW_REPORT + "\n## Phase reflection\nNo new lesson - No procedure changed in this review."
        self.assertEqual(self.update_first_task(report, "Complete")["status"], "Complete")
        original = self.issues.read_bytes()
        self.assertIn("Phase reflection", self.update_first_task(report, "Ready", succeeds=False))
        self.assertEqual(self.issues.read_bytes(), original)
        self.assertEqual(self.update_first_task(REVIEW_REPORT, "Ready")["status"], "Ready")
        self.assertIn("Phase reflection", self.update_first_task(REVIEW_REPORT, "Complete", succeeds=False))
        self.assertEqual(self.workflow("show", "11")["status"], "Ready")

    def test_completion_without_reflection_for_non_phase_reviews_and_phase_features(self):
        for kind, phase in (("review", None), ("feature", "M14")):
            with self.subTest(kind=kind, phase=phase):
                original = self.issues.read_bytes()
                self.set_issue_scope(kind, phase)
                self.assertNotIn("phase_reflection", self.workflow("show", "11"))
                self.assertEqual(self.update_first_task(REVIEW_REPORT, "Complete")["status"], "Complete")
                self.issues.write_bytes(original)

    def test_historical_closed_phase_review_can_still_be_read_and_edited(self):
        self.set_issue_scope("review", "M14")
        nodes = json.loads(self.issues.read_bytes())
        issue = nodes[0]
        issue.update(body=REVIEW_REPORT, state="CLOSED", stateReason="COMPLETED")
        issue["labels"]["nodes"] = [label for label in issue["labels"]["nodes"]
                                    if label["name"] != "status: ready"]
        self.issues.write_text(json.dumps(nodes), encoding="utf-8")
        self.assertNotIn("phase_reflection", self.workflow("show", "11"))
        report = REVIEW_REPORT + "\nCorrected the date in the evidence."
        self.assertEqual(self.update_first_task(report, "Complete")["status"], "Complete")
        self.assertEqual(self.workflow("show", "11")["body"], report)

    def test_claim_preserves_examples_and_uses_the_existing_checkpoint(self):
        nodes = json.loads(self.issues.read_bytes())
        example = "~~~markdown\n## Checkpoint\n**Worker branch** `codex/example`\n~~~"
        nodes[0]["body"] = example + "\n\n" + nodes[0]["body"]
        nodes[1]["body"] = nodes[1]["body"].replace("\n", "\r\n")
        self.issues.write_text(json.dumps(nodes), encoding="utf-8")
        jobs = self.dispatch("11", "12")
        first = self.workflow("show", "11")
        self.assertIn(example, first["body"])
        self.assertEqual(first["owner"], jobs["11"]["branch"])
        second = self.workflow("show", "12")
        self.assertEqual(second["body"].count("## Checkpoint"), 1)
        self.assertEqual(second["owner"], jobs["12"]["branch"])

    def test_example_branch_in_verified_report_is_not_an_active_claim(self):
        task = self.workflow("show", "11")
        report = self.home / "report.md"
        report.write_text("## Acceptance checks\n- [x] Show branch usage\n"
                          "## Progress and verification\nVerified the example.\n"
                          "~~~markdown\n**Worker branch** `codex/example`\n~~~", encoding="utf-8")
        self.workflow("update", "11", "--expected", task["revision"], "--body", report, "--status", "Complete")
        saved = self.workflow("show", "11")
        self.assertEqual(saved["status"], "Complete")
        self.assertFalse(saved["owner"])
        self.assertIn("codex/example", saved["body"])

    def test_completed_human_assignment_releases_the_assignee(self):
        nodes = json.loads(self.issues.read_bytes())
        nodes[0]["labels"]["nodes"][1]["name"] = "status: in progress"
        nodes[0]["assignees"]["nodes"] = [{"login": "octocat"}]
        self.issues.write_text(json.dumps(nodes), encoding="utf-8")
        self.assertEqual(self.workflow("show", "11")["owner"], "octocat")
        self.complete_first_task()
        self.assertFalse(self.workflow("show", "11")["owner"])
        self.assertEqual(json.loads(self.issues.read_bytes())[0]["assignees"]["nodes"], [])

    def test_interrupted_rework_requires_current_ownership_before_resuming(self):
        job = self.dispatch("11")["11"]
        checkout = Path(job["checkout"])
        sha = self.commit_output(checkout)
        self.queue(sha)
        busy = self.home / "busy"
        self.git("worktree", "add", busy, job["branch"])
        self.workflow("rework", "11", succeeds=False)
        self.git("worktree", "remove", busy)
        original = self.issues.read_bytes()
        nodes = json.loads(original)
        nodes[0]["assignees"]["nodes"] = [{"login": "octocat"}]
        self.issues.write_text(json.dumps(nodes), encoding="utf-8")
        self.workflow("resume", "11", succeeds=False)
        conflict = self.workflow("show", "11")
        self.assertEqual(conflict["owner"], job["branch"])
        self.assertEqual(conflict["assignees"], ["octocat"])
        self.assertEqual(self.workflow("status")["jobs"]["11"]["sha"], sha)
        self.assertEqual(self.git("branch", "--show-current", checkout=checkout), "")
        self.issues.write_bytes(original)
        resumed = self.workflow("resume", "11")
        self.assertEqual(resumed["branch"], job["branch"])
        self.assertEqual(self.git("rev-parse", "HEAD", checkout=checkout), sha)

    def test_resume_cleanup_after_branch_removal_preserves_integrated_work(self):
        job = self.dispatch("11")["11"]
        self.queue(self.commit_output(Path(job["checkout"])))
        candidate = self.workflow("prepare", "11")
        self.git("merge", "--ff-only", candidate["sha"])
        self.complete_first_task()
        self.git("branch", "-d", job["branch"])
        self.workflow("retire", "11")
        self.assertEqual(self.git("branch", "--list", candidate["branch"]), "")
        self.assertIn("14", self.dispatch("14"))
        self.assertEqual(self.git("show", "main:a.txt"), "observed output")

    def test_cleanup_preserves_a_managed_branch_that_moved_after_integration(self):
        job = self.dispatch("11")["11"]
        sha = self.commit_output(Path(job["checkout"]))
        self.queue(sha)
        candidate = self.workflow("prepare", "11")
        self.git("merge", "--ff-only", candidate["sha"])
        self.complete_first_task()
        advanced = self.commit_output(self.repo, "main-update.txt")
        self.git("branch", "-f", job["branch"], advanced)
        self.workflow("retire", "11", succeeds=False)
        self.assertEqual(self.git("rev-parse", job["branch"]), advanced)
        self.assertEqual(self.workflow("status")["jobs"]["11"]["sha"], sha)

    def test_conflict_does_not_touch_coordinator_files_or_lose_the_worker_commit(self):
        worker = self.dispatch("11")["11"]
        sha = self.commit_output(Path(worker["checkout"]))
        self.queue(sha)
        destination = self.repo / "a.txt"
        destination.write_text("coordinator change", encoding="utf-8")
        self.git("add", "a.txt")
        self.git("commit", "-m", "Competing edit")
        before = self.git("rev-parse", "HEAD")
        self.workflow("prepare", "11", succeeds=False)
        self.assertEqual(self.git("rev-parse", "HEAD"), before)
        self.assertEqual(destination.read_text(encoding="utf-8"), "coordinator change")
        self.assertEqual(self.git("status", "--porcelain"), "")
        resumed = self.workflow("rework", "11")
        checkout = Path(resumed["checkout"])
        self.assertEqual(self.git("rev-parse", "HEAD", checkout=checkout), sha)
        self.assertEqual((checkout / "a.txt").read_text(encoding="utf-8"), "observed output\n")
        self.queue(sha)
        self.workflow("prepare", "11", succeeds=False)
        self.workflow("prepare", "11", "--resolved", before, succeeds=False)
        self.git("switch", "-c", "codex/resolution", before)
        merge = self.run_command(("git", "merge", "--no-ff", "--no-commit", sha))
        self.assertNotEqual(merge.returncode, 0)
        destination.write_text("coordinator change\nobserved output\n", encoding="utf-8")
        self.git("add", "a.txt")
        self.git("commit", "-m", "Retain both contributions", "-m", "Resolves #11")
        unsafe = self.git("rev-parse", "HEAD")
        self.git("commit", "--amend", "-m", "feat(api)!: replace the old format (#11)")
        marked = self.git("rev-parse", "HEAD")
        self.git("commit", "--amend", "-m", "Retain both contributions", "-m", "BREAKING CHANGE: replace format")
        footer = self.git("rev-parse", "HEAD")
        self.git("commit", "--amend", "-m", "chore(workflow): retain both contributions (#11)")
        resolved = self.git("rev-parse", "HEAD")
        self.git("switch", "main")
        self.assertIn("closing", self.workflow("prepare", "11", "--resolved", unsafe, succeeds=False).lower())
        for revision in (marked, footer):
            error = self.workflow("prepare", "11", "--resolved", revision, succeeds=False)
            self.assertIn("breaking", error.lower())
        batch = self.workflow("prepare", "11", "--resolved", resolved)
        self.workflow("check", batch["sha"])
        self.git("merge", "--ff-only", batch["sha"])
        self.assertEqual(self.git("show", "main:a.txt"), "coordinator change\nobserved output")
        self.assertIn(sha, self.git("rev-list", "main").splitlines())

    def test_issue_edit_invalidates_review_and_stale_update_cannot_overwrite_it(self):
        job = self.dispatch("11")["11"]
        self.queue(self.commit_output(Path(job["checkout"])))
        candidate = self.workflow("prepare", "11")
        task = self.workflow("show", "11")
        self.assertEqual(task["number"], 11)
        patch = self.home / "change.md"
        patch.write_text(task["body"] + "\n\nCheck the resized window too.", encoding="utf-8")
        self.workflow("update", "11", "--body", patch, "--expected", task["revision"])
        patch.write_text(task["body"], encoding="utf-8")
        self.workflow("update", "11", "--body", patch, "--expected", task["revision"], succeeds=False)
        self.assertIn("resized window", self.workflow("show", "11")["body"])
        self.workflow("check", candidate["sha"], succeeds=False)
        self.assertFalse((self.repo / "a.txt").exists())

    def test_changing_an_issue_type_invalidates_review_without_a_body_edit(self):
        job = self.dispatch("11")["11"]
        sha = self.commit_output(Path(job["checkout"]))
        self.queue(sha)
        candidate = self.workflow("prepare", "11")
        self.workflow("check", candidate["sha"])
        nodes = json.loads(self.issues.read_bytes())
        labels = nodes[0]["labels"]["nodes"]
        next(label for label in labels if label["name"] == "type: feature")["name"] = "type: bug"
        self.issues.write_text(json.dumps(nodes), encoding="utf-8")
        self.assertIn("type: bug", self.workflow("show", "11")["labels"])
        error = self.workflow("check", candidate["sha"], succeeds=False)
        self.assertIn("GitHub issue for 11 changed", error)
        self.assertEqual(self.git("rev-parse", job["branch"]), sha)

    def test_missing_github_issues_prevents_dispatch_even_with_local_notes(self):
        tasks = self.repo / "brain/Tasks"
        tasks.mkdir(parents=True)
        (tasks / "Template.md").write_text("## Acceptance checks\n- [ ] Read back the output.\n",
                                           encoding="utf-8")
        (tasks / "T-001 Sample.md").write_text("---\nstatus: Ready\n---\n", encoding="utf-8")
        self.issues.unlink()
        scope = self.home / "scopes.json"
        scope.write_text('{"11": ["a.txt"]}', encoding="utf-8")
        error = self.workflow("dispatch", scope, succeeds=False)
        self.assertIn("Cannot read GitHub task board:", error)
        self.assertEqual(self.workflow("status")["jobs"], {})
        self.assertEqual(self.git("branch", "--format=%(refname:short)"), "main")
