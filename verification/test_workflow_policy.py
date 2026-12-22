from pathlib import Path
import sys
import tempfile
import unittest


ROOT = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(ROOT / "tools"))

from workflow_policy import load_offline_board, normalize_paths, ordered_ready, outside, overlaps


class WorkflowPolicyTests(unittest.TestCase):
    def setUp(self):
        temp = tempfile.TemporaryDirectory()
        self.addCleanup(temp.cleanup)
        self.root = Path(temp.name)
        self.tasks = self.root / "brain" / "Tasks"
        self.tasks.mkdir(parents=True)
        (self.tasks / "Template.md").write_bytes((ROOT / "verification/fixtures/task-template.md").read_bytes())

    def note(self, task_id, fields="", status="Ready", body=""):
        (self.tasks / f"{task_id} Fixture.md").write_text(
            f"---\nstatus: {status}\n{fields}---\n{body}", encoding="utf-8"
        )

    def test_select_only_authorized_unowned_ready_tasks_with_complete_prerequisites(self):
        self.note("T-001", status="Complete", body=(
            "## Acceptance checks\n- [x] Open workspace\n"
            "## Progress and verification\nOpened the expected workspace."
        ))
        self.note("T-002", "priority: Low\n")
        self.note("T-003", "priority: High\ndepends_on: [T-002]\n")
        self.note("T-004", "priority: High\ndepends_on: [T-001]\n")
        self.note("T-005", "priority: High\nowner: Another worker\n")
        self.note("T-006", "owner: Another worker\n", status="In progress")
        self.note("T-007", "priority: High\n")
        self.note("T-008")
        self.note("T-099", "priority: High\n")
        self.note("T-1000", "priority: High\n")
        self.note("Draft")

        board = load_offline_board(self.root)
        self.assertEqual(ordered_ready(board, [
            "T-1000", "T-008", "T-099", "T-002", "T-001", "T-003", "T-004", "T-005", "T-006", "T-004",
        ]), ["T-004", "T-099", "T-1000", "T-008", "T-002"])
        with self.assertRaisesRegex(ValueError, "T-999"):
            ordered_ready(board, ["T-004", "T-999"])

    def test_invalid_board_prevents_selection_of_unrelated_ready_note(self):
        self.note("T-001", "priority: High\n")
        self.note("T-002", status="Complete", body="## Acceptance checks\n- [ ] Open workspace")
        with self.assertRaisesRegex(ValueError, "T-002.*checked acceptance"):
            load_offline_board(self.root)

    def test_invalid_assignment_fields_prevent_loading_board(self):
        for key, value in (("priority", "Urgent"), ("owner", "[worker]")):
            with self.subTest(key=key):
                self.note("T-001", f"{key}: {value}\n")
                with self.assertRaisesRegex(ValueError, key):
                    load_offline_board(self.root)

    def test_normalize_new_paths_with_spaces_and_preserve_case(self):
        self.assertEqual(normalize_paths(self.root, [r"Verification\New Files\notes.md", "tools"]),
                         ["Verification/New Files/notes.md", "tools"])

    def test_reject_nonplain_paths_and_reserved_paths(self):
        for path in ("", ".", "tools/../docs", "tools//docs", "tools/./docs", "tools/",
                     "/tools", r"\tools", r"C:\tools", "C:tools", r"\\server\share", "tools/*.py",
                     "tools/[ab].py", "tools/?.py", "tools/aux.txt", "tools/new.txt:data", "tools/docs. ",
                     ".Git/config", "tools/.git", "GIT~1/config", "BRAIN/Tasks", "brain/Tasks/T-001.md", "brain"):
            with self.subTest(path=path), self.assertRaises(ValueError):
                normalize_paths(self.root, [path])
        for paths in ([], "tools", {"tools": True}, ["tools", None]):
            with self.subTest(paths=paths), self.assertRaises(ValueError):
                normalize_paths(self.root, paths)

    def test_reject_paths_descending_from_existing_file(self):
        (self.root / "file.txt").touch()
        self.assertEqual(normalize_paths(self.root, ["file.txt"]), ["file.txt"])
        with self.assertRaises(ValueError):
            normalize_paths(self.root, ["file.txt/new.md"])

    def test_reject_paths_through_directory_link(self):
        temp = tempfile.TemporaryDirectory()
        self.addCleanup(temp.cleanup)
        link = self.root / "linked"
        if sys.platform == "win32":
            from _winapi import CreateJunction

            CreateJunction(temp.name, str(link))
        else:
            link.symlink_to(temp.name, target_is_directory=True)
        with self.assertRaises(ValueError):
            normalize_paths(self.root, ["linked/new.md"])

    def test_overlaps_match_case_insensitive_components_in_both_directions(self):
        subtree = ["tools"]
        child = ["TOOLS/runner.py"]
        self.assertTrue(overlaps(subtree, child))
        self.assertTrue(overlaps(child, subtree))
        self.assertTrue(overlaps(child, ["tools/Runner.py"]))
        self.assertFalse(overlaps(child, ["tools/runner.py.bak"]))
        self.assertFalse(overlaps(subtree, ["tools-extra/runner.py"]))

    def test_outside_returns_undeclared_changes_including_board_and_old_rename_path(self):
        self.assertEqual(outside(["tools", "docs/start.md", "brain"], [
            "Tools/current.py", "docs/START.md", "docs/start.md.bak", "old/current.py",
            "tools-extra/current.py", "brain/Tasks/T-001.md", "brain/Index.md",
        ]), ["docs/start.md.bak", "old/current.py", "tools-extra/current.py", "brain/Tasks/T-001.md"])
