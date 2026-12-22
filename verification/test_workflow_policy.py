from pathlib import Path
import sys
import tempfile
import unittest


ROOT = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(ROOT / "tools"))

from workflow_policy import normalize_paths, outside, overlaps


class WorkflowPolicyTests(unittest.TestCase):
    def setUp(self):
        temp = tempfile.TemporaryDirectory()
        self.addCleanup(temp.cleanup)
        self.root = Path(temp.name)

    def test_normalize_new_paths_with_spaces_and_preserve_case(self):
        self.assertEqual(normalize_paths(self.root, [r"Verification\New Files\notes.md", "tools"]),
                         ["Verification/New Files/notes.md", "tools"])

    def test_reject_nonplain_paths_and_reserved_paths(self):
        for path in ("", ".", "tools/../docs", "tools//docs", "tools/./docs", "tools/",
                     "/tools", r"\tools", r"C:\tools", "C:tools", r"\\server\share", "tools/*.py",
                     "tools/[ab].py", "tools/?.py", "tools/aux.txt", "tools/new.txt:data", "tools/docs. ",
                     ".Git/config", "tools/.git", "GIT~1/config"):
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

    def test_outside_returns_undeclared_changes_including_old_rename_path(self):
        self.assertEqual(outside(["tools", "docs/start.md", "brain"], [
            "Tools/current.py", "docs/START.md", "docs/start.md.bak", "old/current.py",
            "tools-extra/current.py", "brain/Plans/Release-2.md", "brain/Index.md",
        ]), ["docs/start.md.bak", "old/current.py", "tools-extra/current.py"])

    def test_memory_and_plan_paths_can_be_assigned(self):
        paths = ["brain", "brain/Plans", "brain/Plans/Release-2.md"]
        self.assertEqual(normalize_paths(self.root, paths), paths)
