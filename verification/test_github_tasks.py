from pathlib import Path
import sys
import unittest
from unittest.mock import patch

from check_tasks import github_board

sys.path.insert(0, str(Path(__file__).resolve().parents[1] / "tools"))

from workflow_policy import load_board, ordered_ready
import github_issues


COMPLETE_BODY = (
    "## Acceptance checks\n- [x] Open a clean workspace\n"
    "## Progress and verification\nOpened the expected workspace."
)


def issue(number=54, title="Prepare a workspace", status="ready", priority="normal",
          body="", assignees=(), blockers=(), milestone=None, kind="infrastructure", labels=()):
    def connection(nodes):
        return {"nodes": nodes, "pageInfo": {"hasNextPage": False}}

    complete = status is None
    labels = ["task", f"priority: {priority}", f"type: {kind}", *labels]
    if not complete:
        labels.append(f"status: {status}")
    return {
        "number": number,
        "title": title,
        "body": body,
        "state": "CLOSED" if complete else "OPEN",
        "stateReason": "COMPLETED" if complete else None,
        "labels": connection([{"name": label} for label in labels]),
        "assignees": connection([{"login": login} for login in assignees]),
        "milestone": {"title": milestone} if milestone else None,
        "blockedBy": connection(list(blockers)),
    }


def blocker(number, repo="markinspencer/mrknlib"):
    return {"number": number, "repository": {"nameWithOwner": repo}}


class GitHubPagesTest(unittest.TestCase):
    def page(self, number, after=None, more_blockers=False):
        node = issue(number=number, title="Check a page")
        node["blockedBy"]["pageInfo"]["hasNextPage"] = more_blockers
        return {"data": {"repository": {"issues": {
            "nodes": [node], "pageInfo": {"endCursor": after, "hasNextPage": bool(after)},
        }}}}

    def test_later_page_is_visible_to_selection(self):
        pages = {None: self.page(9, "next"), "next": self.page(21)}

        def read(token, path, payload):
            return pages[payload["variables"]["after"]]

        with patch.object(github_issues, "authentication", return_value=""), \
                patch.object(github_issues, "request", side_effect=read):
            board = load_board(Path.cwd())
        self.assertEqual(ordered_ready(board, ["21", "9"]), ["9", "21"])

    def test_partial_blocker_list_cannot_make_a_task_eligible(self):
        with patch.object(github_issues, "authentication", return_value=""), \
                patch.object(github_issues, "request", return_value=self.page(20, more_blockers=True)):
            with self.assertRaisesRegex(ValueError, "blockedBy"):
                load_board(Path.cwd())


class GitHubTasksTests(unittest.TestCase):
    def test_workflow_uses_issue_dependencies_priorities_and_assignees(self):
        nodes = [
            issue(status=None, body=COMPLETE_BODY),
            issue(10, "Open an example", priority="low"),
            issue(11, "Read the guide", priority="high", blockers=[blocker(54)],
                  milestone="R2 · First Project", kind="documentation",
                  labels=("phase: M10", "backend: vulkan", "area: tooling")),
            issue(12, "Build an example", priority="high", blockers=[blocker(10)]),
            issue(13, "Write a guide", priority="high", assignees=["octocat"]),
            issue(5, "Test the guide", priority="high"),
            issue(1000, "Check an installation", priority="high"),
            issue(14, "Write an example", status="in progress", assignees=["octocat"]),
            issue(15, "Read the workspace"),
            issue(16, "Defer a review", priority="high"),
        ]
        with patch.object(github_issues, "issue_nodes", return_value=nodes):
            board = load_board(Path.cwd())
        self.assertEqual(board["11"].milestone, "R2 · First Project")
        self.assertEqual(board["11"].number, 11)
        self.assertEqual(board["11"].dependencies, ("54",))
        self.assertEqual(board["11"].labels, (
            "area: tooling", "backend: vulkan", "phase: M10", "priority: high", "status: ready",
            "task", "type: documentation",
        ))
        self.assertEqual(board["13"].owner, "octocat")
        self.assertEqual(ordered_ready(board, ["1000", "15", "14", "13", "12", "11", "10", "5", "54", "11"]),
                         ["5", "11", "1000", "15", "10"])
        with self.assertRaisesRegex(ValueError, "Unknown GitHub issue numbers: 999"):
            ordered_ready(board, ["11", "999"])

    def test_invalid_issue_prevents_loading_an_unrelated_ready_issue(self):
        nodes = [issue(), issue(56, "Open a workspace", status=None,
                                body=COMPLETE_BODY.replace("[x]", "[ ]"))]
        with patch.object(github_issues, "issue_nodes", return_value=nodes):
            with self.assertRaisesRegex(ValueError, "#56.*checked acceptance"):
                load_board(Path.cwd())

    def test_recognizes_worker_branch_and_visible_human_fields(self):
        active = issue(status="in progress", body="**Worker branch** `codex/feat/54-prepare-workspace-a1234567`",
                       assignees=["octocat"])
        waiting = issue(12, "Choose a layout", status="needs input", body=(
            "~~~markdown\n~~~ fence info cannot close a fence\n**Question** Which example?\n~~~\n"
            "<!--\n**Reviewer** @template\n-->\n"
            "**Question** Which layout?\n\n**Reviewer** @designer"
        ))
        board = github_board([active, waiting])
        self.assertEqual(board["54"].owner, "codex/feat/54-prepare-workspace-a1234567")
        self.assertEqual(board["12"].question, "Which layout?")
        self.assertEqual(board["12"].reviewer, "@designer")

    def test_body_fingerprint_changes_when_approved_scope_changes(self):
        original = github_board([issue(body="## Scope\nOne example")])["54"].body_hash
        same = github_board([issue(body="## Scope\nOne example")])["54"].body_hash
        edited = github_board([issue(body="## Scope\nTwo examples")])["54"].body_hash
        self.assertTrue(original)
        self.assertEqual(original, same)
        self.assertNotEqual(original, edited)

    def test_rejects_invalid_state_and_ownership(self):
        cases = [
            (issue(status="in progress"), "requires an assignee or worker branch"),
            (issue(status="in progress", body="**Worker branch** `codex/fix/55-wrong-a1234567`"), "Worker branch"),
            (issue(status="in progress", body="**Worker branch** `codex/feat/54-../work-a1234567`"), "Worker branch"),
            (issue(status="in progress", body="**Worker branch** `codex/fix/54-output-short`"), "Worker branch"),
            (issue(status="in progress", body="**Worker branch** `codex/issue-54-a1234567`"),
             "convention for #54"),
            (issue(status="needs input", body="```\n**Question** What?\n**Reviewer** sam\n```"),
             "requires question and reviewer"),
            (issue(body="**Worker branch** codex/t-001-work"), "Worker branch"),
            (issue(body="**Question** Which layout?"), "question and reviewer must be clear"),
            (issue(body="**Reviewer** sam\n**Reviewer** pat"), "duplicate Reviewer"),
            (issue(status="needs input", body="**Question** What should change?"),
             "requires question and reviewer"),
            ({**issue(status=None, body=COMPLETE_BODY), "state": "OPEN"}, "one task status label"),
            ({**issue(status=None, body=COMPLETE_BODY), "stateReason": "NOT_PLANNED"},
             "closed as completed"),
            (issue(status=None, body=COMPLETE_BODY, labels=("status: ready",)), "cannot have a status label"),
            (issue(status=None, body=COMPLETE_BODY, labels=("Complete",)), "cannot have a status label"),
            ({**issue(), "state": "UNKNOWN"}, "invalid issue state"),
            (issue(body="**Worker branch** `codex/work`"), "Clear the worker branch"),
            (issue(status=None, body=COMPLETE_BODY, assignees=["octocat"]), "active owner"),
            (issue(status=None, body=COMPLETE_BODY + "\n**Worker branch** `codex/work`"), "active owner"),
        ]
        for node, error in cases:
            with self.subTest(error=error), self.assertRaisesRegex(ValueError, error):
                github_board([node])

    def test_rejects_invalid_task_identifiers_and_labels(self):
        cases = [
            ([issue(), issue()], "duplicate issue #54"),
            ([issue(number=0)], "positive integer"),
            ([issue(number="54")], "positive integer"),
            ([issue(number=True)], "positive integer"),
            ([issue(title="T-001 Prepare a workspace")], "issue title cannot start with a legacy task ID"),
            ([issue(title=" ")], "issue title must be nonempty"),
            ([issue(labels=("status: in progress",))], "one task status label"),
            ([issue(status="done")], "one task status label"),
            ([issue(labels=("Ready",))], "one task status label"),
            ([issue(labels=("priority: low",))], "one valid priority label"),
            ([issue(priority="Normal")], "one valid priority label"),
            ([issue(kind="question")], "one valid type label"),
            ([issue(labels=("type: feature",))], "one valid type label"),
            ([{**issue(), "milestone": {"title": False}}], "milestone title"),
            ([{**issue(), "body": []}], "Markdown text"),
            ([issue(body="---\nstatus: Ready\n---")], "cannot start with YAML frontmatter"),
        ]
        for nodes, error in cases:
            with self.subTest(error=error), self.assertRaisesRegex(ValueError, error):
                github_board(nodes)

    def test_release_phases_match_the_native_milestone(self):
        for milestone, phase in (("R1 · Windows Foundation", "M1"), ("R1 · Windows Foundation", "M9"),
                                 ("R2 · First Project", "M10"), ("R2 · First Project", "M11"),
                                 ("R2 · First Project", "M13"), ("R3 · Core and Math", "M101")):
            with self.subTest(milestone=milestone, phase=phase):
                board = github_board([issue(milestone=milestone, labels=(f"phase: {phase}",))])
                self.assertEqual(board["54"].milestone, milestone)

        for milestone, phases in (("R1 · Windows Foundation", ("M10",)), ("R2 · First Project", ("M9",)),
                                  ("R2 · First Project", ("M12",)), ("R2 · First Project", ("M14",)),
                                  ("R2 · First Project", ()),
                                  ("R3 · Core and Math", ()), ("R3 · Core and Math", ("M01",)),
                                  ("R1 · Windows Foundation", ("M1", "M2")), ("Project setup", ("M1",)),
                                  ("Conditional frame overlap", ("M9",)), (None, ("M1",))):
            with self.subTest(milestone=milestone, phases=phases), self.assertRaisesRegex(ValueError, "phase"):
                github_board([issue(milestone=milestone, labels=tuple(f"phase: {phase}" for phase in phases))])

    def test_direct3d_release_accepts_only_the_m12_phase(self):
        milestone = "R2b · Direct3D 12 and Performance"
        board = github_board([issue(milestone=milestone, labels=("phase: M12",))])
        self.assertEqual(board["54"].milestone, milestone)
        self.assertIn("phase: M12", board["54"].labels)

    def test_direct3d_release_rejects_wrong_missing_and_extra_phases(self):
        milestone = "R2b · Direct3D 12 and Performance"
        for labels in (("phase: M10",), ("phase: M11",), ("phase: M13",), (),
                       ("phase: M012",), ("phase: M12", "phase: M13")):
            with self.subTest(labels=labels), self.assertRaisesRegex(ValueError, "phase"):
                github_board([issue(milestone=milestone, labels=labels)])

    def test_other_letter_suffixes_do_not_create_release_milestones(self):
        for milestone in ("R2a · First Project", "R2c · Another Release", "R3b · Core and Math"):
            with self.subTest(milestone=milestone), self.assertRaisesRegex(ValueError, "release milestone"):
                github_board([issue(milestone=milestone, labels=("phase: M12",))])

    def test_direct3d_phase_review_shows_reflection_reminder(self):
        node = issue(title="Review Direct3D 12 and performance", kind="review",
                     milestone="R2b · Direct3D 12 and Performance", labels=("phase: M12",))
        with patch.object(github_issues, "issue_nodes", return_value=[node]):
            result = github_issues.show_task(Path.cwd(), "54")
        self.assertIn("## Phase reflection", result["phase_reflection"])

    def test_completion_rejects_copied_prompts_and_requires_named_checks_and_visible_evidence(self):
        template = Path(__file__).with_name("fixtures") / "issue-template.md"
        body = template.read_text(encoding="utf-8").replace("[ ]", "[x]")
        cases = [
            (body, "named, checked acceptance checks"),
            (body, "requires verification evidence"),
            (COMPLETE_BODY.replace("[x]", "[ ]"), "named, checked acceptance checks"),
            (COMPLETE_BODY.replace("Open a clean workspace", ""), "named, checked acceptance checks"),
            (COMPLETE_BODY.replace("## Progress", "- [/] Open a second workspace\n## Progress"),
             "named, checked acceptance checks"),
            (COMPLETE_BODY.split("Opened")[0] + "```\nExample output\n```", "requires verification evidence"),
            (COMPLETE_BODY.split("Opened")[0] + "<!--\nExample output\n-->", "requires verification evidence"),
        ]
        for body, error in cases:
            with self.subTest(error=error), self.assertRaisesRegex(ValueError, error):
                github_board([issue(status=None, body=body)])
        board = github_board([issue(status=None, body=COMPLETE_BODY)])
        self.assertEqual(board["54"].status, "Complete")

    def test_dependency_must_match_a_tracked_issue_number_and_repository(self):
        prerequisite = issue(status=None, body=COMPLETE_BODY)
        cases = [
            (blocker(55), "missing blocker #55"),
            (blocker(54, "other/project"), "cross-repository blocker"),
        ]
        for dependency, error in cases:
            dependent = issue(12, "Choose a layout", blockers=[dependency])
            with self.subTest(dependency=dependency), self.assertRaisesRegex(ValueError, error):
                github_board([prerequisite, dependent])

    def test_dependency_graph_rejects_cycles_and_active_tasks_blocked_by_ready_tasks(self):
        first_title, second_title = "Choose a layout", "Validate the layout"
        first = issue(22, first_title, blockers=[blocker(18)])
        second = issue(18, second_title, blockers=[blocker(22)])
        with self.assertRaisesRegex(ValueError, "dependency cycle"):
            github_board([first, second])
        first = issue(22, first_title, status="in progress", assignees=["octocat"], blockers=[blocker(18)])
        with self.assertRaisesRegex(ValueError, "dependency 18 must be Complete"):
            github_board([first, issue(18, second_title)])

    def test_rejects_repeated_and_self_dependencies(self):
        cases = [
            ([blocker(18), blocker(18)], "repeated dependency 18"),
            ([blocker(54)], "self dependency 54"),
        ]
        for blockers, error in cases:
            with self.subTest(error=error), self.assertRaisesRegex(ValueError, error):
                github_board([issue(blockers=blockers), issue(18, "Validate the layout")])
