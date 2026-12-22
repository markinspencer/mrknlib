import json
import os
from pathlib import Path
import shutil
import subprocess
import sys
import tempfile
import unittest

from test_github_tasks import COMPLETE_BODY, blocker, issue


ROOT = Path(__file__).resolve().parents[1]
TEMPLATE = "verification/fixtures/issue-template.md"
CLI = ROOT / "verification/fixtures/workflow_cli.py"


class CheckTasksCliTest(unittest.TestCase):
    def setUp(self):
        directory = tempfile.TemporaryDirectory()
        self.addCleanup(directory.cleanup)
        self.root = Path(directory.name)
        self.issues = self.root / "issues.json"
        for name in ("verification/check_tasks.py", TEMPLATE, "tools/conventions.py", "tools/github_issues.py"):
            file = self.root / name
            file.parent.mkdir(parents=True, exist_ok=True)
            shutil.copyfile(ROOT / name, file)

    def write_issues(self, *nodes):
        self.issues.write_text(json.dumps(nodes), encoding="utf-8")

    def run_check(self, *args):
        return subprocess.run(
            [sys.executable, "-B", "-S", str(CLI), "check-tasks", *args],
            cwd=self.root, env={**os.environ, "MRKNLIB_TEST_ISSUES": str(self.issues)},
            capture_output=True, text=True, encoding="utf-8", timeout=30,
        )

    def test_valid_tasks_and_human_queue_pass_without_changing_source(self):
        self.write_issues(
            issue(status=None, body=COMPLETE_BODY),
            issue(55, status="in progress", assignees=["octocat"], blockers=[blocker(54)]),
            issue(56, status="needs input", body="**Question** Which scenario?\n**Reviewer** @designer"),
        )
        original = self.issues.read_bytes()
        result = self.run_check()
        self.assertEqual(result.returncode, 0, result.stderr)
        self.assertEqual(result.stdout, "Task board valid (3 issues).\n")
        self.assertEqual(self.issues.read_bytes(), original)

    def test_invalid_issue_reports_number_and_exits_one(self):
        self.write_issues(issue(status=None, body=COMPLETE_BODY.replace("[x]", "[ ]")))
        result = self.run_check()
        self.assertEqual(result.returncode, 1, result.stderr)
        self.assertIn("#54: complete task requires named, checked acceptance checks", result.stdout)

    def test_unavailable_issue_source_exits_two(self):
        result = self.run_check()
        self.assertEqual(result.returncode, 2, result.stderr)
        self.assertIn("Cannot read GitHub task issues:", result.stderr)

    def test_empty_issue_feed_reports_missing_task_access(self):
        self.write_issues()
        result = self.run_check()
        self.assertEqual(result.returncode, 2, result.stderr)
        self.assertIn("Cannot read GitHub task issues: No GitHub issues labeled task", result.stderr)

    def test_incomplete_dependencies_identify_the_issue_and_stop_validation(self):
        task = issue(54)
        task["blockedBy"]["pageInfo"]["hasNextPage"] = True
        self.write_issues(task)
        result = self.run_check()
        self.assertEqual(result.returncode, 2, result.stderr)
        self.assertIn("Incomplete blockedBy for issue #54", result.stderr)
        self.assertEqual(result.stdout, "")

    def test_missing_template_does_not_certify_copied_prompts(self):
        template = self.root / TEMPLATE
        self.write_issues(issue(status=None, body=template.read_text(encoding="utf-8").replace("[ ]", "[x]")))
        template.unlink()
        result = self.run_check()
        self.assertEqual(result.returncode, 2, result.stderr)
        self.assertIn("Restore issue-template.md", result.stderr)

    def test_offline_argument_is_rejected(self):
        result = self.run_check("--offline", "brain/Tasks")
        self.assertEqual(result.returncode, 2, result.stderr)
        self.assertIn("unrecognized arguments: --offline brain/Tasks", result.stderr)
