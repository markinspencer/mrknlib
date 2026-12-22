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
            "verification/check_tasks.py", "brain/Tasks/Template.md",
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
        for task in self.scopes:
            self.write_task(task, "Ready")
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
        result = self.run_command((sys.executable, "-B", "tools/workflow.py", *args))
        if succeeds:
            self.assertEqual(result.returncode, 0, result.stderr)
            return json.loads(result.stdout)
        self.assertNotEqual(result.returncode, 0, result.stdout)
        return result.stderr

    def write_task(self, task, status, owner=""):
        path = self.repo / "brain" / "Tasks" / f"{task} Fixture.md"
        path.write_text(
            f"---\nstatus: {status}\npriority: Normal\nowner: {owner}\n---\n"
            "\n## Acceptance checks\n\n- [ ] Read back the output.\n",
            encoding="utf-8",
        )

    def dispatch(self, *tasks):
        path = self.home / "scopes.json"
        path.write_text(json.dumps({task: self.scopes[task] for task in tasks}), encoding="utf-8")
        assignments = self.workflow("dispatch", path)
        for task, assignment in assignments.items():
            checkout = Path(assignment["checkout"])
            self.assertTrue(checkout.resolve().is_relative_to(self.home))
            self.write_task(task, "In progress", assignment["branch"])
        if assignments:
            self.git("add", "brain/Tasks")
            self.git("commit", "-m", "Claim work")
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
        self.queue(self.commit_output(checkout))
        self.assertEqual(set(self.dispatch("T-004", "T-005")), {"T-005"})

    def test_check_rejects_candidate_after_coordinator_head_moves(self):
        checkout = Path(self.dispatch("T-001")["T-001"]["checkout"])
        self.queue(self.commit_output(checkout))
        candidate = self.workflow("prepare", "T-001")["sha"]
        self.workflow("check", candidate)
        new_head = self.commit_output(self.repo, "main-update.txt")
        self.workflow("check", candidate, succeeds=False)
        self.assertEqual(self.git("rev-parse", "HEAD"), new_head)
