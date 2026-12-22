from contextlib import redirect_stderr, redirect_stdout
from io import StringIO
from pathlib import Path
import sys
from types import ModuleType
import unittest
from unittest.mock import patch

from check_tasks import github_board, main

sys.path.insert(0, str(Path(__file__).resolve().parents[1] / "tools"))

from workflow_policy import load_board, ordered_ready
import github_issues


COMPLETE_BODY = (
    "## Acceptance checks\n- [x] Open a clean workspace\n"
    "## Progress and verification\nOpened the expected workspace."
)


def issue(number=54, title="T-001 Prepare a workspace", status="Ready", priority="Normal",
          body="", assignees=(), blockers=(), milestone=None):
    complete = status == "Complete"
    return {
        "number": number,
        "title": title,
        "body": body,
        "state": "CLOSED" if complete else "OPEN",
        "stateReason": "COMPLETED" if complete else None,
        "labels": {"nodes": [{"name": label} for label in ("task", status, f"priority: {priority}")]},
        "assignees": {"nodes": [{"login": login} for login in assignees]},
        "milestone": {"title": milestone} if milestone else None,
        "blockedBy": {"nodes": list(blockers)},
    }


def blocker(number, title, repo="markinspencer/mrknlib"):
    return {"number": number, "title": title, "repository": {"nameWithOwner": repo}}


def github_source(read_issues):
    module = ModuleType("github_issues")
    module.issue_nodes = read_issues
    return patch.dict(sys.modules, {"github_issues": module})


class GitHubPagesTest(unittest.TestCase):
    def page(self, number, after=None, more_blockers=False):
        node = issue(number=number, title=f"T-{number:03} Check a page")
        for field in ("labels", "assignees", "blockedBy"):
            node[field]["pageInfo"] = {"hasNextPage": field == "blockedBy" and more_blockers}
        return {"data": {"repository": {"issues": {
            "nodes": [node], "pageInfo": {"endCursor": after, "hasNextPage": bool(after)},
        }}}}

    def test_later_page_is_visible_to_selection(self):
        pages = {None: self.page(20, "next"), "next": self.page(21)}

        def read(token, path, payload):
            return pages[payload["variables"]["after"]]

        with patch.object(github_issues, "authentication", return_value=""), \
                patch.object(github_issues, "request", side_effect=read):
            board = load_board(Path.cwd())
        self.assertEqual(ordered_ready(board, ["T-021", "T-020"]), ["T-020", "T-021"])

    def test_partial_blocker_list_cannot_make_a_task_eligible(self):
        with patch.object(github_issues, "authentication", return_value=""), \
                patch.object(github_issues, "request", return_value=self.page(20, more_blockers=True)):
            with self.assertRaisesRegex(ValueError, "blockedBy"):
                load_board(Path.cwd())


class GitHubTasksTests(unittest.TestCase):
    def test_workflow_uses_issue_dependencies_priorities_and_assignees(self):
        nodes = [
            issue(status="Complete", body=COMPLETE_BODY),
            issue(10, "T-002 Open an example", priority="Low"),
            issue(11, "T-003 Read the guide", priority="High",
                  blockers=[blocker(54, "T-001 Prepare a workspace")], milestone="Release 2"),
            issue(12, "T-004 Build an example", priority="High",
                  blockers=[blocker(10, "T-002 Open an example")]),
            issue(13, "T-005 Write a guide", priority="High", assignees=["octocat"]),
        ]
        with github_source(lambda root: nodes):
            board = load_board(Path.cwd())
        self.assertEqual(board["T-003"].milestone, "Release 2")
        self.assertEqual(board["T-003"].number, 11)
        self.assertEqual(board["T-003"].dependencies, ("T-001",))
        self.assertEqual(board["T-005"].owner, "octocat")
        self.assertEqual(ordered_ready(board, list(board)), ["T-003", "T-002"])

    def test_recognizes_worker_branch_and_visible_human_fields(self):
        active = issue(status="In progress", body="**Worker branch** `codex/t-001-work`",
                       assignees=["octocat"])
        waiting = issue(12, "T-002 Choose a layout", status="Needs human input", body=(
            "~~~markdown\n~~~ fence info cannot close a fence\n**Question** Which example?\n~~~\n"
            "<!--\n**Reviewer** @template\n-->\n"
            "**Question** Which layout?\n\n**Reviewer** @designer"
        ))
        board = github_board([active, waiting])
        self.assertEqual(board["T-001"].owner, "codex/t-001-work")
        self.assertEqual(board["T-002"].question, "Which layout?")
        self.assertEqual(board["T-002"].reviewer, "@designer")

    def test_body_fingerprint_changes_when_approved_scope_changes(self):
        original = github_board([issue(body="## Scope\nOne example")])["T-001"].body_hash
        same = github_board([issue(body="## Scope\nOne example")])["T-001"].body_hash
        edited = github_board([issue(body="## Scope\nTwo examples")])["T-001"].body_hash
        self.assertTrue(original)
        self.assertEqual(original, same)
        self.assertNotEqual(original, edited)

    def test_rejects_invalid_state_and_ownership(self):
        cases = [
            (issue(status="In progress"), "requires an assignee or worker branch"),
            (issue(status="Needs human input", body="```\n**Question** What?\n**Reviewer** sam\n```"),
             "requires question and reviewer"),
            (issue(body="**Worker branch** codex/t-001-work"), "Worker branch"),
            (issue(body="**Question** Which layout?"), "question and reviewer must be clear"),
            (issue(body="**Reviewer** sam\n**Reviewer** pat"), "duplicate Reviewer"),
            ({**issue(status="Complete", body=COMPLETE_BODY), "state": "OPEN"},
             "closed as completed"),
            ({**issue(status="Complete", body=COMPLETE_BODY), "stateReason": "NOT_PLANNED"},
             "closed as completed"),
            ({**issue(), "state": "CLOSED"}, "Ready issue must be open"),
            (issue(body="**Worker branch** `codex/work`"), "Clear the worker branch"),
            (issue(status="Complete", body=COMPLETE_BODY, assignees=["octocat"]), "active owner"),
            (issue(status="Complete", body=COMPLETE_BODY + "\n**Worker branch** `codex/work`"), "active owner"),
        ]
        for node, error in cases:
            with self.subTest(error=error), self.assertRaisesRegex(ValueError, error):
                github_board([node])

    def test_rejects_invalid_task_identifiers_and_labels(self):
        ambiguous_status = issue()
        ambiguous_status["labels"]["nodes"].append({"name": "In progress"})
        duplicate_priority = issue()
        duplicate_priority["labels"]["nodes"].append({"name": "priority: Low"})
        cases = [
            ([issue(), issue(55)], "duplicate ID T-001"),
            ([issue(), issue()], "duplicate issue #54"),
            ([issue(title="T-001")], "title must start with a task ID"),
            ([ambiguous_status], "one task status label"),
            ([duplicate_priority], "one valid priority label"),
            ([issue(priority="Urgent")], "one valid priority label"),
            ([{**issue(), "milestone": {"title": False}}], "milestone title"),
            ([{**issue(), "body": []}], "Markdown text"),
        ]
        for nodes, error in cases:
            with self.subTest(error=error), self.assertRaisesRegex(ValueError, error):
                github_board(nodes)

    def test_completion_rejects_legacy_form_prompts_and_fenced_evidence(self):
        template = Path(__file__).with_name("fixtures") / "task-template.md"
        body = template.read_text(encoding="utf-8").split("---", 2)[2].replace("[ ]", "[x]")
        cases = [
            (body, "named, checked acceptance checks"),
            (body, "requires verification evidence"),
            (COMPLETE_BODY.split("Opened")[0] + "```\nExample output\n```", "requires verification evidence"),
            (COMPLETE_BODY.split("Opened")[0] + "<!--\nExample output\n-->", "requires verification evidence"),
        ]
        for body, error in cases:
            with self.subTest(error=error), self.assertRaisesRegex(ValueError, error):
                github_board([issue(status="Complete", body=body)])

    def test_dependency_must_match_a_tracked_issue_number_and_repository(self):
        prerequisite = issue(status="Complete", body=COMPLETE_BODY)
        cases = [
            (blocker(55, prerequisite["title"]), "missing or mismatched blocker"),
            (blocker(54, "T-007 Other task"), "missing or mismatched blocker"),
            (blocker(54, prerequisite["title"], "other/project"), "cross-repository blocker"),
        ]
        for dependency, error in cases:
            dependent = issue(12, "T-002 Choose a layout", blockers=[dependency])
            with self.subTest(dependency=dependency), self.assertRaisesRegex(ValueError, error):
                github_board([prerequisite, dependent])

    def test_dependency_graph_rejects_cycles_and_active_tasks_blocked_by_ready_tasks(self):
        first_title, second_title = "T-001 Choose a layout", "T-002 Validate the layout"
        first = issue(22, first_title, blockers=[blocker(18, second_title)])
        second = issue(18, second_title, blockers=[blocker(22, first_title)])
        with self.assertRaisesRegex(ValueError, "dependency cycle"):
            github_board([first, second])
        first = issue(22, first_title, status="In progress", assignees=["octocat"],
                      blockers=[blocker(18, second_title)])
        with self.assertRaisesRegex(ValueError, "dependency T-002 must be Complete"):
            github_board([first, issue(18, second_title)])

    def test_cli_reports_issue_count_without_local_task_notes(self):
        output = StringIO()
        with github_source(lambda root: [issue()]), patch.object(sys, "argv", ["check_tasks.py"]):
            with redirect_stdout(output):
                result = main()
        self.assertEqual(result, 0)
        self.assertEqual(output.getvalue(), "Task board valid (1 issues).\n")

    def test_cli_fails_closed_when_issue_source_is_unavailable(self):
        def unavailable(root):
            raise ValueError("authentication required")

        output = StringIO()
        with github_source(unavailable), patch.object(sys, "argv", ["check_tasks.py"]):
            with redirect_stderr(output):
                result = main()
        self.assertEqual(result, 2)
        self.assertIn("authentication required", output.getvalue())
