import os
import posixpath
import re
import unittest
from collections import Counter
from functools import cache
from pathlib import Path
from urllib.parse import unquote, urlsplit

ROOT = Path(__file__).resolve().parents[1]
FOLDERS_WITHOUT_GUIDES = {".git", ".obsidian", ".trash", ".venv", "__pycache__", "build", "runs"}
FENCED_CODE = re.compile(r"^ *(`{3,}|~{3,}).*?^ *\1", re.MULTILINE | re.DOTALL)
CODE_SPAN = re.compile(r"(?<!`)(`+)(?!`).+?(?<!`)\1(?!`)", re.DOTALL)
TARGET = r"(<[^<>\n]*>|(?:[^()<>\s]|\([^()\s]*\))+)"
TITLE = r"(?:\s+(?:\"[^\"]*\"|'[^']*'|\([^()]*\)))?"
LINK = re.compile(rf"\]\(\s*{TARGET}{TITLE}\s*\)")
LINK_WITH_TEXT = re.compile(rf"\[([^\[\]]*){LINK.pattern}")
LINK_BY_NAME = re.compile(r"\[([^\[\]]+)\]\[([^\[\]]*)\]")
NAMED_TARGET = re.compile(rf"^ {{0,3}}\[([^\[\]]+)\]:\s*{TARGET}", re.MULTILINE)
NOTE_LINK = re.compile(r"\[\[([^\]|#]*)(?:#([^\]|]+))?(?:\|[^\]]*)?\]\]")
HEADING = re.compile(r"^#{1,6} +(.+?) *$", re.MULTILINE)


def project_paths():
    paths = {""}
    for folder, folders, files in os.walk(ROOT):
        folders[:] = [name for name in folders if name not in FOLDERS_WITHOUT_GUIDES]
        paths.update(Path(folder, name).relative_to(ROOT).as_posix() for name in folders + files)
    return paths


@cache
def text_outside_fences(document):
    return FENCED_CODE.sub("", (ROOT / document).read_text(encoding="utf-8"))


@cache
def headings(document):
    return HEADING.findall(text_outside_fences(document))


def without_brackets(code_span):
    return re.sub(r"[\[\]()]", "", code_span[0])


@cache
def text_outside_code(document):
    return CODE_SPAN.sub(without_brackets, text_outside_fences(document))


def label(name):
    return " ".join(name.split()).casefold()


@cache
def named_targets(document):
    return {label(name): target for name, target in reversed(NAMED_TARGET.findall(text_outside_code(document)))}


@cache
def anchors(document):
    def visible_text(link):
        return link[1] if label(link[2] or link[1]) in named_targets(document) else link[0]

    seen = Counter()
    found = set()
    for heading in headings(document):
        text = CODE_SPAN.sub(without_brackets, heading)
        text = LINK_WITH_TEXT.sub(r"\1", text)
        text = LINK_BY_NAME.sub(visible_text, text).lower()
        anchor = re.sub(r"[^\w\- ]", "", text).replace(" ", "-")
        found.add(f"{anchor}-{seen[anchor]}" if seen[anchor] else anchor)
        seen[anchor] += 1
    return found


def broken_links(document, paths):
    text = text_outside_code(document)
    named = named_targets(document)
    for link_text, name in LINK_BY_NAME.findall(text):
        if label(name or link_text) not in named:
            yield f"[{link_text}][{name}]"
    for target in [*LINK.findall(text), *named.values()]:
        url = urlsplit(target.strip("<>"))
        if url.scheme or url.netloc:
            continue
        path = document
        if url.path:
            path = posixpath.normpath(posixpath.join(posixpath.dirname(document), unquote(url.path)))
            path = "" if path == "." else path
        if path not in paths:
            yield target
        elif url.fragment and path.endswith(".md") and unquote(url.fragment) not in anchors(path):
            yield target
    notes = {}
    for path in paths:
        if path.startswith("brain/") and path.endswith(".md"):
            name = path.removeprefix("brain/").removesuffix(".md")
            notes[name] = notes[posixpath.basename(name)] = path
    for name, heading in NOTE_LINK.findall(text):
        note = notes.get(name) if name else document
        if not note or heading and heading not in headings(note):
            yield f"[[{name}#{heading}]]" if heading else f"[[{name}]]"


class WorkspaceLinksTest(unittest.TestCase):
    maxDiff = None

    def test_links_between_guides_lead_to_existing_files_and_headings(self):
        paths = project_paths()
        documents = sorted(path for path in paths if path.endswith(".md"))
        self.assertIn("README.md", documents)
        broken = [f"{document}: {link}" for document in documents for link in broken_links(document, paths)]
        self.assertEqual(broken, [])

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
