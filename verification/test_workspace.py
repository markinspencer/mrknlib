import re
import unittest
from pathlib import Path
from urllib.parse import unquote, urlsplit

ROOT = Path(__file__).resolve().parents[1]


class WorkspaceLinksTest(unittest.TestCase):
    def test_document_links_resolve_inside_checkout(self):
        for name in ("README.md", "AGENTS.md"):
            document = ROOT / name
            for target in re.findall(r"\[[^\]]*\]\(([^)]+)\)", document.read_text(encoding="utf-8")):
                url = urlsplit(target)
                if url.scheme or url.netloc or not url.path:
                    continue
                with self.subTest(document=name, target=target):
                    path = (document.parent / unquote(url.path)).resolve()
                    self.assertTrue(path.is_relative_to(ROOT), path)
                    self.assertTrue(path.exists(), path)

    def test_installed_skills_have_local_skill_files(self):
        skills = ROOT / ".agents" / "skills"
        self.assertTrue(skills.is_dir())
        for skill in skills.iterdir():
            if not skill.is_dir():
                continue
            with self.subTest(skill=skill.name):
                path = (skill / "SKILL.md").resolve()
                self.assertTrue(path.is_relative_to(ROOT), path)
                self.assertTrue(path.is_file(), path)


if __name__ == "__main__":
    unittest.main()
