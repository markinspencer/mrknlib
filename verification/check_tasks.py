import argparse
from collections import Counter, defaultdict
from dataclasses import dataclass
from graphlib import CycleError, TopologicalSorter
from pathlib import Path
import re
import stat
import sys

try:
    import yaml
except ModuleNotFoundError:
    sys.exit("Install PyYAML in the verification environment. See verification/README.md.")

STATUSES = {"Ready", "In progress", "Needs human input", "Complete"}
ID = re.compile(r"T-[0-9]{3,}(?=$|[ _-])")
BOX = re.compile(r"^\s*[-*+]\s+\[(.)\]\s*(.*)$")


class UniqueLoader(yaml.SafeLoader):
    pass


def unique_mapping(loader, node, deep=False):
    result = {}
    for key_node, value_node in node.value:
        key = loader.construct_object(key_node, deep=deep)
        try:
            if key in result:
                raise yaml.constructor.ConstructorError(None, None, "duplicate YAML key", key_node.start_mark)
            result[key] = loader.construct_object(value_node, deep=deep)
        except TypeError as exc:
            raise yaml.constructor.ConstructorError(None, None, "invalid YAML key", key_node.start_mark) from exc
    return result


UniqueLoader.add_constructor(yaml.resolver.BaseResolver.DEFAULT_MAPPING_TAG, unique_mapping)


@dataclass(frozen=True)
class Task:
    path: Path
    id: str | None
    status: str
    dependencies: tuple[str, ...]
    question: str
    reviewer: str
    checks: tuple[tuple[bool, str], ...]
    evidence: str
    owner: str = ""
    priority: str = "Normal"


@dataclass(frozen=True, order=True)
class Issue:
    path: Path
    message: str


def visible_lines(body):
    fence = None
    for line in body.splitlines():
        match = re.match(r"^\s{0,3}(`{3,}|~{3,})", line)
        if fence:
            if match and match[1][0] == fence[0] and len(match[1]) >= len(fence):
                fence = None
            continue
        if match:
            fence = match[1]
            continue
        yield line


def sections(body):
    result = defaultdict(list)
    current = None
    for line in visible_lines(body):
        heading = re.match(r"^##\s+(.+?)\s*#*\s*$", line)
        if heading:
            current = heading[1]
        elif current:
            result[current].append(line)
    return result


def form_prompts(path):
    if path.is_symlink() or not path.is_file():
        raise OSError("Restore brain/Tasks/Template.md to check for unfilled prompts")
    form = sections(path.read_text(encoding="utf-8-sig"))
    prompts = {line.strip() for line in form["Progress and verification"]}
    prompts.update(box[2].strip() for line in form["Acceptance checks"] if (box := BOX.match(line)))
    return prompts


def parse_task(path, relative):
    raw = path.read_text(encoding="utf-8-sig")
    parts = raw.splitlines()
    if not parts or parts[0].strip() != "---":
        raise ValueError("missing frontmatter")
    end = next((i for i in range(1, len(parts)) if parts[i].strip() == "---"), None)
    if end is None:
        raise ValueError("unclosed frontmatter")
    try:
        meta = yaml.load("\n".join(parts[1:end]), Loader=UniqueLoader)
    except yaml.YAMLError as exc:
        raise ValueError("invalid or duplicate YAML") from exc
    if not isinstance(meta, dict):
        raise ValueError("frontmatter must be a mapping")
    status = meta.get("status")
    if not isinstance(status, str) or status not in STATUSES:
        raise ValueError("invalid status, choose " + ", ".join(sorted(STATUSES)))
    deps = meta.get("depends_on")
    if deps is None:
        deps = []
    if not isinstance(deps, list) or any(not isinstance(d, str) or not ID.fullmatch(d) for d in deps):
        raise ValueError("depends_on must be a list of task IDs")
    fields = []
    for name in ("question", "reviewer", "owner", "priority"):
        value = meta.get(name)
        if value is not None and not isinstance(value, str):
            raise ValueError(f"{name} must be text")
        fields.append((value or "").strip())
    match = ID.match(path.stem)
    sec = sections("\n".join(parts[end + 1:]))
    checks = []
    for line in sec["Acceptance checks"]:
        box = BOX.match(line)
        if box:
            checks.append((box[1].lower() == "x", box[2].strip()))
    question, reviewer, owner, priority = fields
    return Task(relative, match[0] if match else None, status, tuple(deps),
                question, reviewer, tuple(checks), "\n".join(sec["Progress and verification"]).strip(),
                owner, priority or "Normal")


def read_board(directory: Path) -> tuple[list[Task], list[Issue]]:
    tasks, issues = [], []

    def visit(folder):
        for path in sorted(folder.iterdir()):
            if path.name.startswith("."):
                continue
            info = path.lstat()
            if stat.S_ISLNK(info.st_mode) or path.is_junction():
                continue
            if stat.S_ISDIR(info.st_mode):
                visit(path)
            elif stat.S_ISREG(info.st_mode) and path.suffix.lower() == ".md" and path != directory / "Template.md":
                relative = path.relative_to(directory)
                try:
                    tasks.append(parse_task(path, relative))
                except (ValueError, UnicodeError, OSError) as exc:
                    issues.append(Issue(relative, str(exc)))

    visit(directory)
    return tasks, issues


def check_board(tasks: list[Task], prompts: set[str]) -> list[Issue]:
    issues = []
    counts = Counter(t.id for t in tasks if t.id)
    index = {t.id: t for t in tasks if t.id and counts[t.id] == 1}

    for task in tasks:
        def report(message):
            issues.append(Issue(task.path, message))

        if not task.id and task.status != "Ready":
            report("only Ready drafts may lack a filename ID")
        if task.id and counts[task.id] > 1:
            report(f"duplicate ID {task.id}")
        if task.status == "Needs human input":
            if not task.question or not task.reviewer:
                report("human input requires question and reviewer")
        elif task.question or task.reviewer:
            report("question and reviewer must be clear")
        if task.status == "Complete":
            if not task.checks or any(not checked or not name or name in prompts
                                      for checked, name in task.checks):
                report("complete task requires named, checked acceptance checks")
            lines = (line.strip() for line in task.evidence.splitlines())
            if not any(line and line not in prompts and not line.startswith("#") and not BOX.match(line)
                       for line in lines):
                report("complete task requires verification evidence")
        seen = set()
        for dep in task.dependencies:
            if dep in seen:
                report(f"repeated dependency {dep}")
                continue
            seen.add(dep)
            if dep == task.id:
                report(f"self dependency {dep}")
            elif counts[dep] > 1:
                report(f"ambiguous dependency {dep}")
            elif dep not in index:
                report(f"missing dependency {dep}")
            elif task.status in {"In progress", "Complete"} and index[dep].status != "Complete":
                report(f"dependency {dep} must be Complete")

    graph = {key: [dep for dep in task.dependencies if dep in index and dep != key]
             for key, task in index.items()}
    try:
        TopologicalSorter(graph).prepare()
    except CycleError as exc:
        cycle = exc.args[1]
        issues.append(Issue(index[cycle[0]].path, "dependency cycle: " + " -> ".join(cycle)))
    return issues


def main():
    parser = argparse.ArgumentParser(description="Check the project task board without modifying it.")
    parser.add_argument("project_root", nargs="?", type=Path, default=Path(__file__).resolve().parent.parent)
    args = parser.parse_args()
    directory = args.project_root / "brain" / "Tasks"
    try:
        if any(p.is_symlink() or p.is_junction() for p in (directory.parent, directory)):
            raise OSError("Use a local brain/Tasks folder without links or junctions")
        prompts = form_prompts(directory / "Template.md")
        tasks, issues = read_board(directory)
    except (OSError, UnicodeError) as exc:
        print(f"Cannot read task directory: {exc}", file=sys.stderr)
        return 2
    issues.extend(check_board(tasks, prompts))
    for issue in sorted(issues):
        print(f"{issue.path}: {issue.message}")
    if not issues:
        print(f"Task board valid ({len(tasks)} notes).")
    return int(bool(issues))


if __name__ == "__main__":
    sys.exit(main())
