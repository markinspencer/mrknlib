import json
import os
import shutil
import subprocess
import sys
import tempfile
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]


class WorkflowTest(unittest.TestCase):
    def setUp(self):
        directory = tempfile.TemporaryDirectory()
        self.addCleanup(directory.cleanup)
        self.home = Path(directory.name).resolve()
        self.repo = self.home / "fixture"
        self.repo.mkdir()
        self.env = {key: value for key, value in os.environ.items() if not key.upper().startswith("GIT_")}
        self.env.update(
            HOME=str(self.home),
            USERPROFILE=str(self.home),
            GIT_CONFIG_GLOBAL=os.devnull,
            GIT_CONFIG_NOSYSTEM="1",
            GIT_ALLOW_PROTOCOL="file",
        )
        self.git("init", "-b", "main")
        self.git("config", "user.name", "Workflow Test")
        self.git("config", "user.email", "workflow@example.invalid")
        for name in (
            ".gitignore", "tools/workflow.py", "tools/workflow_policy.py",
            "tools/github_issues.py", "verification/check_tasks.py", "verification/fixtures/task-template.md",
        ):
            target = self.repo / name
            target.parent.mkdir(parents=True, exist_ok=True)
            shutil.copyfile(ROOT / name, target)
        self.scopes = {
            "T-001": ["a.txt"],
            "T-002": ["b.txt"],
            "T-003": ["c.txt"],
            "T-004": ["a.txt"],
            "T-005": ["d.txt"],
        }
        self.issues = self.home / "issues.json"
        def connection(items):
            return {"nodes": items, "pageInfo": {"hasNextPage": False}}

        nodes = [{
            "number": i, "title": f"{task} Fixture",
            "body": "## Acceptance checks\n\n- [ ] Read back the output.\n\n## Checkpoint\n\n## Progress and verification",
            "labels": connection([{"name": name} for name in ("task", "Ready", "priority: Normal")]),
            "state": "OPEN", "stateReason": None, "milestone": {"title": "Sample"},
            "blockedBy": connection([]), "assignees": connection([]),
        } for i, task in enumerate(self.scopes, 11)]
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
            issue = next(n for n in issues if n["title"].startswith(task))
            self.assertIn("In progress", [label["name"] for label in issue["labels"]["nodes"]])
            self.assertIn(assignment["branch"], issue["body"])
        return assignments

    def commit_output(self, checkout, name="a.txt"):
        (checkout / name).write_text("observed output\n", encoding="utf-8")
        self.git("add", name, checkout=checkout)
        self.git("commit", "-m", "Write output", checkout=checkout)
        return self.git("rev-parse", "HEAD", checkout=checkout)

    def queue(self, sha, succeeds=True):
        return self.workflow("queue", "T-001", sha, "--passed", "Read back the output", succeeds=succeeds)

    def test_dirty_work_is_preserved_and_clean_commit_can_be_queued(self):
        checkout = Path(self.dispatch("T-001")["T-001"]["checkout"])
        sha = self.commit_output(checkout)
        draft = checkout / "draft.txt"
        draft.write_text("work in progress", encoding="utf-8")
        self.queue(sha, succeeds=False)
        self.assertEqual(draft.read_text(encoding="utf-8"), "work in progress")
        self.assertEqual(self.git("rev-parse", "HEAD", checkout=checkout), sha)
        draft.unlink()
        self.queue(sha)

    def test_queue_rejects_unowned_path_even_when_later_commit_reverts_it(self):
        checkout = Path(self.dispatch("T-001")["T-001"]["checkout"])
        scoped = self.commit_output(checkout)
        unowned = self.commit_output(checkout, "other.txt")
        self.git("revert", "--no-edit", unowned, checkout=checkout)
        self.assertEqual(self.git("diff", scoped, "HEAD", checkout=checkout), "")
        reverted = self.git("rev-parse", "HEAD", checkout=checkout)
        error = self.queue(reverted, succeeds=False)
        self.assertIn("Outside assignment", error)
        self.assertEqual(self.git("rev-parse", "HEAD", checkout=checkout), reverted)
        self.assertEqual((checkout / "a.txt").read_text(encoding="utf-8"), "observed output\n")

    def test_queue_releases_a_slot_but_keeps_the_path_reserved(self):
        assignments = self.dispatch(*self.scopes)
        self.assertEqual(set(assignments), {"T-001", "T-002", "T-003"})
        checkout = Path(assignments["T-001"]["checkout"])
        report = Path(assignments["T-001"]["runs"]) / "observation"
        report.write_text("first task", encoding="utf-8")
        self.queue(self.commit_output(checkout))
        next_jobs = self.dispatch("T-004", "T-005")
        self.assertEqual(set(next_jobs), {"T-005"})
        self.assertEqual(next_jobs["T-005"]["checkout"], str(checkout))
        self.assertFalse((Path(next_jobs["T-005"]["runs"]) / "observation").exists())
        self.assertEqual(report.read_text(encoding="utf-8"), "first task")

    def test_check_rejects_candidate_after_coordinator_head_moves(self):
        checkout = Path(self.dispatch("T-001")["T-001"]["checkout"])
        self.queue(self.commit_output(checkout))
        candidate = self.workflow("prepare", "T-001")["sha"]
        self.workflow("check", candidate)
        new_head = self.commit_output(self.repo, "main-update.txt")
        self.workflow("check", candidate, succeeds=False)
        self.assertEqual(self.git("rev-parse", "HEAD"), new_head)

    def test_another_worker_can_start_during_review_without_losing_the_claim(self):
        first = self.dispatch("T-001")["T-001"]
        self.queue(self.commit_output(Path(first["checkout"])))
        candidate = self.workflow("prepare", "T-001")
        self.git("switch", candidate["branch"])
        self.workflow("check", candidate["sha"], succeeds=False)
        self.git("switch", "main")
        scope = self.home / "next.json"
        scope.write_text(json.dumps({"T-002": ["b.txt"]}), encoding="utf-8")
        second = self.workflow("dispatch", scope)["T-002"]
        dirty = self.repo / "draft.txt"
        dirty.write_text("unrelated edit", encoding="utf-8")
        self.git("add", "draft.txt")
        self.workflow("check", candidate["sha"], succeeds=False)
        self.git("restore", "--staged", "draft.txt")
        dirty.unlink()
        self.workflow("check", candidate["sha"])
        self.git("merge", "--ff-only", candidate["sha"])
        self.assertEqual(self.git("rev-parse", "main"), candidate["sha"])
        self.assertEqual(self.workflow("show", "T-002")["owner"], second["branch"])
        self.assertEqual(self.git("branch", "--show-current", checkout=second["checkout"]), second["branch"])

    def test_batch_tracks_shared_inputs_and_rejects_an_advanced_worker(self):
        jobs = self.dispatch("T-001", "T-002")
        a, b = (Path(job["checkout"]) for job in jobs.values())
        first = self.commit_output(a)
        second = self.commit_output(b, "b.txt")
        self.workflow("queue", "T-001", first, "--passed", "Read A using B",
                      "--inputs", "b.txt", "--environment", "windows")
        self.workflow("queue", "T-002", second, "--passed", "Checked B",
                      "--inputs", "b.txt", "--environment", "windows")
        batch = self.workflow("prepare", *jobs, "--environment", "windows")
        self.assertEqual(batch["checks"], {"T-001": "rerun", "T-002": "confirm unchanged evidence"})
        self.assertEqual(self.git("show", batch["sha"] + ":a.txt"), "observed output")
        self.assertEqual(self.git("show", batch["sha"] + ":b.txt"), "observed output")
        self.assertFalse((self.repo / "a.txt").exists())
        other = self.workflow("prepare", *jobs, "--environment", "other")
        self.assertEqual(other["checks"]["T-002"], "rerun")
        self.git("branch", "-f", jobs["T-002"]["branch"], other["sha"])
        self.workflow("check", other["sha"], succeeds=False)
        self.assertEqual(self.git("rev-parse", jobs["T-002"]["branch"]), other["sha"])

    def test_stale_push_reconciles_without_publishing_failed_work_or_replaying_a_merge(self):
        jobs = self.dispatch("T-001", "T-002")
        accepted = self.commit_output(Path(jobs["T-001"]["checkout"]))
        failed = self.commit_output(Path(jobs["T-002"]["checkout"]), "b.txt")
        self.assertNotEqual(self.git("show", failed + ":b.txt"), "required second result")
        self.queue(accepted)
        self.workflow("prepare", "T-001", "T-002", succeeds=False)
        candidate = self.workflow("prepare", "T-001")["sha"]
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

        revised = self.workflow("prepare", "T-001")["sha"]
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
        self.assertEqual(self.workflow("prepare", "T-001")["sha"], revised)
        self.assertEqual(self.git("rev-parse", jobs["T-002"]["branch"]), failed)
        self.workflow("retire", "T-001", succeeds=False)
        self.assertEqual(self.git("rev-parse", jobs["T-001"]["branch"]), accepted)
        self.complete_first_task()
        self.workflow("retire", "T-001")
        self.assertEqual(self.git("branch", "--list", jobs["T-001"]["branch"]), "")
        self.assertEqual(self.git("rev-parse", jobs["T-002"]["branch"]), failed)
        self.assertEqual(self.git("show", "main:a.txt"), "observed output")

    def complete_first_task(self):
        issue = self.workflow("show", "T-001")
        body = self.home / "report.md"
        body.write_text(
            "## Acceptance checks\n- [x] Read back the output.\n"
            "## Progress and verification\nRead the expected output on the combined revision.",
            encoding="utf-8",
        )
        self.workflow("update", "T-001", "--body", body, "--status", "Complete", "--expected", issue["revision"])
        self.assertEqual(self.workflow("show", "T-001")["status"], "Complete")

    def test_claim_preserves_examples_and_uses_the_existing_checkpoint(self):
        nodes = json.loads(self.issues.read_bytes())
        example = "~~~markdown\n## Checkpoint\n**Worker branch** `codex/example`\n~~~"
        nodes[0]["body"] = example + "\n\n" + nodes[0]["body"]
        nodes[1]["body"] = nodes[1]["body"].replace("\n", "\r\n")
        self.issues.write_text(json.dumps(nodes), encoding="utf-8")
        jobs = self.dispatch("T-001", "T-002")
        first = self.workflow("show", "T-001")
        self.assertIn(example, first["body"])
        self.assertEqual(first["owner"], jobs["T-001"]["branch"])
        second = self.workflow("show", "T-002")
        self.assertEqual(second["body"].count("## Checkpoint"), 1)
        self.assertEqual(second["owner"], jobs["T-002"]["branch"])

    def test_example_branch_in_verified_report_is_not_an_active_claim(self):
        task = self.workflow("show", "T-001")
        report = self.home / "report.md"
        report.write_text("## Acceptance checks\n- [x] Show branch usage\n"
                          "## Progress and verification\nVerified the example.\n"
                          "~~~markdown\n**Worker branch** `codex/example`\n~~~", encoding="utf-8")
        self.workflow("update", "T-001", "--expected", task["revision"], "--body", report, "--status", "Complete")
        saved = self.workflow("show", "T-001")
        self.assertEqual(saved["status"], "Complete")
        self.assertFalse(saved["owner"])
        self.assertIn("codex/example", saved["body"])

    def test_completed_human_assignment_releases_the_assignee(self):
        nodes = json.loads(self.issues.read_bytes())
        nodes[0]["labels"]["nodes"][1]["name"] = "In progress"
        nodes[0]["assignees"]["nodes"] = [{"login": "octocat"}]
        self.issues.write_text(json.dumps(nodes), encoding="utf-8")
        self.assertEqual(self.workflow("show", "T-001")["owner"], "octocat")
        self.complete_first_task()
        self.assertFalse(self.workflow("show", "T-001")["owner"])
        self.assertEqual(json.loads(self.issues.read_bytes())[0]["assignees"]["nodes"], [])

    def test_interrupted_rework_requires_current_ownership_before_resuming(self):
        job = self.dispatch("T-001")["T-001"]
        checkout = Path(job["checkout"])
        sha = self.commit_output(checkout)
        self.queue(sha)
        busy = self.home / "busy"
        self.git("worktree", "add", busy, job["branch"])
        self.workflow("rework", "T-001", succeeds=False)
        self.git("worktree", "remove", busy)
        original = self.issues.read_bytes()
        nodes = json.loads(original)
        nodes[0]["assignees"]["nodes"] = [{"login": "octocat"}]
        self.issues.write_text(json.dumps(nodes), encoding="utf-8")
        self.workflow("resume", "T-001", succeeds=False)
        conflict = self.workflow("show", "T-001")
        self.assertEqual(conflict["owner"], job["branch"])
        self.assertEqual(conflict["assignees"], ["octocat"])
        self.assertEqual(self.workflow("status")["jobs"]["T-001"]["sha"], sha)
        self.assertEqual(self.git("branch", "--show-current", checkout=checkout), "")
        self.issues.write_bytes(original)
        resumed = self.workflow("resume", "T-001")
        self.assertEqual(resumed["branch"], job["branch"])
        self.assertEqual(self.git("rev-parse", "HEAD", checkout=checkout), sha)

    def test_resume_cleanup_after_branch_removal_preserves_integrated_work(self):
        job = self.dispatch("T-001")["T-001"]
        self.queue(self.commit_output(Path(job["checkout"])))
        candidate = self.workflow("prepare", "T-001")
        self.git("merge", "--ff-only", candidate["sha"])
        self.complete_first_task()
        self.git("branch", "-d", job["branch"])
        self.workflow("retire", "T-001")
        self.assertEqual(self.git("branch", "--list", candidate["branch"]), "")
        self.assertIn("T-004", self.dispatch("T-004"))
        self.assertEqual(self.git("show", "main:a.txt"), "observed output")

    def test_conflict_does_not_touch_coordinator_files_or_lose_the_worker_commit(self):
        worker = self.dispatch("T-001")["T-001"]
        sha = self.commit_output(Path(worker["checkout"]))
        self.queue(sha)
        destination = self.repo / "a.txt"
        destination.write_text("coordinator change", encoding="utf-8")
        self.git("add", "a.txt")
        self.git("commit", "-m", "Competing edit")
        before = self.git("rev-parse", "HEAD")
        self.workflow("prepare", "T-001", succeeds=False)
        self.assertEqual(self.git("rev-parse", "HEAD"), before)
        self.assertEqual(destination.read_text(encoding="utf-8"), "coordinator change")
        self.assertEqual(self.git("status", "--porcelain"), "")
        resumed = self.workflow("rework", "T-001")
        checkout = Path(resumed["checkout"])
        self.assertEqual(self.git("rev-parse", "HEAD", checkout=checkout), sha)
        self.assertEqual((checkout / "a.txt").read_text(encoding="utf-8"), "observed output\n")
        self.queue(sha)
        self.workflow("prepare", "T-001", succeeds=False)
        self.workflow("prepare", "T-001", "--resolved", before, succeeds=False)
        self.git("switch", "-c", "codex/resolution", before)
        merge = self.run_command(("git", "merge", "--no-ff", "--no-commit", sha))
        self.assertNotEqual(merge.returncode, 0)
        destination.write_text("coordinator change\nobserved output\n", encoding="utf-8")
        self.git("add", "a.txt")
        self.git("commit", "-m", "Retain both contributions")
        resolved = self.git("rev-parse", "HEAD")
        self.git("switch", "main")
        batch = self.workflow("prepare", "T-001", "--resolved", resolved)
        self.workflow("check", batch["sha"])
        self.git("merge", "--ff-only", batch["sha"])
        self.assertEqual(self.git("show", "main:a.txt"), "coordinator change\nobserved output")
        self.assertIn(sha, self.git("rev-list", "main").splitlines())

    def test_issue_edit_invalidates_review_and_stale_update_cannot_overwrite_it(self):
        job = self.dispatch("T-001")["T-001"]
        self.queue(self.commit_output(Path(job["checkout"])))
        candidate = self.workflow("prepare", "T-001")
        task = self.workflow("show", "T-001")
        self.assertEqual(task["number"], 11)
        patch = self.home / "change.md"
        patch.write_text(task["body"] + "\n\nCheck the resized window too.", encoding="utf-8")
        self.workflow("update", "T-001", "--body", patch, "--expected", task["revision"])
        patch.write_text(task["body"], encoding="utf-8")
        self.workflow("update", "T-001", "--body", patch, "--expected", task["revision"], succeeds=False)
        self.assertIn("resized window", self.workflow("show", "T-001")["body"])
        self.workflow("check", candidate["sha"], succeeds=False)
        self.assertFalse((self.repo / "a.txt").exists())

    def test_missing_live_board_never_starts_a_worker_from_local_notes(self):
        tasks = self.repo / "brain/Tasks"
        tasks.mkdir(parents=True)
        (tasks / "Template.md").write_bytes((ROOT / "verification/fixtures/task-template.md").read_bytes())
        (tasks / "T-001 Sample.md").write_text("---\nstatus: Ready\n---\n", encoding="utf-8")
        self.issues.unlink()
        scope = self.home / "scopes.json"
        scope.write_text('{"T-001": ["a.txt"]}', encoding="utf-8")
        self.workflow("dispatch", scope, succeeds=False)
        self.assertEqual(self.workflow("status")["jobs"], {})
        self.assertEqual(self.git("branch", "--format=%(refname:short)"), "main")
