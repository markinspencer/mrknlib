from pathlib import Path
import subprocess
import sys
import tempfile
import unittest

SCRIPT = Path(__file__).with_name("check_tasks.py")
TEMPLATE = SCRIPT.parent / "fixtures/task-template.md"


class BoardTests(unittest.TestCase):
    def setUp(self):
        self.temp = tempfile.TemporaryDirectory()
        self.addCleanup(self.temp.cleanup)
        self.root = Path(self.temp.name)
        self.tasks = self.root / "brain" / "Tasks"
        self.tasks.mkdir(parents=True)
        (self.tasks / "Template.md").write_bytes(TEMPLATE.read_bytes())

    def note(self, name, status="Ready", deps="[]", fields="", body=""):
        (self.tasks / name).write_text(
            f"---\nstatus: {status}\ndepends_on: {deps}\n{fields}---\n{body}", encoding="utf-8"
        )

    def run_check(self):
        return subprocess.run([sys.executable, str(SCRIPT), "--offline", str(self.tasks)],
                              text=True, capture_output=True)

    def test_empty_and_ready_draft(self):
        self.assertEqual(self.run_check().returncode, 0)
        self.note("Draft.md")
        self.note("Template.md", status="invalid")
        self.assertEqual(self.run_check().returncode, 0)

    def test_complete_and_prerequisite(self):
        self.note("T-001 Done.md", "Complete", body=(
            "## Acceptance checks\n- [x] Run check\n"
            "## Progress and verification\nObserved passing output."
        ))
        self.note("T-002 Active.md", "In progress", "[T-001]")
        self.assertEqual(self.run_check().returncode, 0)

    def test_invalid_yaml_and_status(self):
        self.note("T-001 Bad.md", fields="status: Complete\n")
        self.note("T-002 Bad.md", "Unknown")
        result = self.run_check()
        self.assertEqual(result.returncode, 1)
        self.assertIn("T-001", result.stdout)
        self.assertIn("T-002", result.stdout)

    def test_dependencies(self):
        self.note("T-001 A.md", deps="[T-002, T-002, T-999, T-001]")
        self.note("T-002 B.md", deps="[T-001]")
        self.note("T-003 C.md", "In progress", "[T-001]")
        result = self.run_check()
        for word in ("repeated", "missing", "self", "cycle", "must be Complete"):
            self.assertIn(word, result.stdout)
        self.assertEqual(result.returncode, 1)

    def test_duplicate_and_ambiguous(self):
        self.note("T-001 A.md")
        self.note("T-001 B.md")
        self.note("T-002 C.md", deps="[T-001]")
        result = self.run_check()
        self.assertIn("duplicate ID", result.stdout)
        self.assertIn("ambiguous dependency", result.stdout)

    def test_human_and_completion(self):
        self.note("T-001 A.md", "Needs human input", fields="question: Why?\n")
        self.note("T-002 B.md", "Complete", fields="reviewer: Sam\n", body=(
            "## Acceptance checks\n```\n- [x] Example\n```\n- [ ] Real\n"
            "## Progress and verification\n```\nExample output\n```\n"
        ))
        result = self.run_check()
        for word in ("requires question and reviewer", "must be clear", "checked acceptance", "verification evidence"):
            self.assertIn(word, result.stdout)

    def test_nested_template_is_checked(self):
        nested = self.tasks / "nested"
        nested.mkdir()
        (nested / "Template.md").write_text("---\nstatus: Unknown\n---\n", encoding="utf-8")
        result = self.run_check()
        self.assertEqual(result.returncode, 1)
        self.assertIn("Template.md", result.stdout)

    def test_checked_form_is_not_proof(self):
        copy = TEMPLATE.read_text(encoding="utf-8").replace("status: Ready", "status: Complete")
        (self.tasks / "T-001 Copy.md").write_text(copy.replace("[ ]", "[x]"), encoding="utf-8")
        result = self.run_check()
        self.assertEqual(result.returncode, 1)
        self.assertIn("checked acceptance", result.stdout)
        self.assertIn("verification evidence", result.stdout)

    def test_customized_form_is_not_proof(self):
        form = "## Acceptance checks\n- [ ] What should happen?\n## Progress and verification\nAdd output here."
        self.note("Template.md", body=form)
        self.note("T-001 Draft.md", "Complete", body=form.replace("[ ]", "[x]"))
        self.assertEqual(self.run_check().returncode, 1)

    def test_partial_checkbox_is_not_a_pass(self):
        self.note("T-001 Mixed.md", "Complete", body=(
            "## Acceptance checks\n- [x] Build\n- [/] Test\n"
            "## Progress and verification\nBuild exited successfully."
        ))
        self.assertEqual(self.run_check().returncode, 1)

    def test_human_queue_and_local_data_are_preserved(self):
        self.note("T-001 Choice.md", "Needs human input",
                  fields="question: Which scenario?\nreviewer: Designer\n")
        before = {p: p.read_bytes() for p in self.tasks.iterdir()}
        self.assertEqual(self.run_check().returncode, 0)
        self.assertEqual(before, {p: p.read_bytes() for p in self.tasks.iterdir()})

    def test_missing_directory(self):
        (self.tasks / "Template.md").unlink()
        self.tasks.rmdir()
        self.assertEqual(self.run_check().returncode, 2)

    def test_missing_form_cannot_certify_a_copied_prompt(self):
        form = self.tasks / "Template.md"
        copy = form.read_text(encoding="utf-8").replace("status: Ready", "status: Complete")
        (self.tasks / "T-009 Copy.md").write_text(copy.replace("[ ]", "[x]"), encoding="utf-8")
        form.unlink()
        result = self.run_check()
        self.assertEqual(result.returncode, 2)
        self.assertIn("Template.md", result.stderr)


if __name__ == "__main__":
    unittest.main()
