import argparse
from collections import Counter, defaultdict
from dataclasses import dataclass
from graphlib import CycleError, TopologicalSorter
from hashlib import sha256
from pathlib import Path
import re
import stat
import sys

try:
    import yaml
except ModuleNotFoundError:
    sys.exit("Install PyYAML in the verification environment. See verification/README.md.")

STATUS_LABELS = {
    "Ready": "status: ready",
    "In progress": "status: in progress",
    "Needs human input": "status: needs input",
}
STATUSES = {*STATUS_LABELS, "Complete"}
PRIORITIES = ("High", "Normal", "Low")
PRIORITY_LABELS = {f"priority: {priority.lower()}": priority for priority in PRIORITIES}
TYPE_LABELS = {"type: feature", "type: bug", "type: review", "type: infrastructure", "type: documentation"}
RELEASE_PHASES = {"R1": range(1, 10), "R2": range(10, 14)}
ROOT = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(ROOT / "tools"))
from conventions import valid_worker_branch

LEGACY_FORM = Path(__file__).with_name("fixtures") / "task-template.md"
REPOSITORY = "markinspencer/mrknlib"
ID = re.compile(r"T-[0-9]{3,}(?=$|[ _-])")
LEGACY_TITLE_ID = re.compile(r"T-[0-9]{3,}\b", re.IGNORECASE)
RELEASE_TITLE = re.compile(r"(R[1-9][0-9]*) · \S.*")
PHASE_LABEL = re.compile(r"phase: M([1-9][0-9]*)")
ISSUE_FIELD = re.compile(r"^ {0,3}\*\*(Worker branch|Question|Reviewer)\*\*(.*)$")
WORKER_BRANCH = re.compile(r"`(codex/[a-zA-Z0-9._/-]+)`")
FENCE = re.compile(r"^ {0,3}(`{3,}|~{3,})(.*)$")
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
    number: int | None = None
    milestone: str = ""
    body_hash: str = ""
    title: str = ""
    assignees: tuple[str, ...] = ()
    labels: tuple[str, ...] = ()


@dataclass(frozen=True, order=True)
class Issue:
    path: Path
    message: str


def visible_lines(body):
    fence = None
    comment = False
    for index, line in enumerate(body.splitlines()):
        match = FENCE.fullmatch(line)
        if fence:
            if match and match[1].startswith(fence) and not match[2].strip():
                fence = None
            continue
        if comment or re.match(r"^ {0,3}<!--", line):
            comment = "-->" not in line
            continue
        if match and (match[1][0] == "~" or "`" not in match[2]):
            fence = match[1]
            continue
        yield index, line


def sections(body):
    result = defaultdict(list)
    current = None
    for _, line in visible_lines(body):
        heading = re.match(r"^##\s+(.+?)\s*#*\s*$", line)
        if heading:
            current = heading[1]
        elif current:
            result[current].append(line)
    return result


def form_prompts(path):
    if path.is_symlink() or not path.is_file():
        raise OSError(f"Restore {path.name} to check for unfilled prompts")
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
    question, reviewer, owner, priority = fields
    return Task(relative, match[0] if match else None, status, tuple(deps),
                question, reviewer, acceptance_checks(sec), "\n".join(sec["Progress and verification"]).strip(),
                owner, priority or "Normal")


def acceptance_checks(sec):
    return tuple((box[1].lower() == "x", box[2].strip())
                 for line in sec["Acceptance checks"] if (box := BOX.match(line)))


def issue_number(node):
    number = node.get("number")
    if type(number) is not int or number < 1:
        raise ValueError("issue number must be a positive integer")
    return number


def connection_nodes(node, name):
    connection = node.get(name)
    nodes = connection.get("nodes") if isinstance(connection, dict) else None
    if not isinstance(nodes, list) or any(not isinstance(entry, dict) for entry in nodes):
        raise ValueError(f"invalid {name} connection")
    return nodes


def named_value(node, key, field):
    value = node.get(key) if isinstance(node, dict) else None
    if not isinstance(value, str) or not value.strip() or "\n" in value or "\r" in value:
        raise ValueError(f"{field} must be nonempty text on one line")
    return value


def issue_body_fields(body):
    fields = {}
    for _, line in visible_lines(body):
        match = ISSUE_FIELD.fullmatch(line)
        if not match:
            continue
        name, text = match.groups()
        if name in fields:
            raise ValueError(f"duplicate {name} field")
        if not text or not text[0].isspace() or not text.strip():
            raise ValueError(f"{name} requires a value")
        fields[name] = text.strip()
    if "Worker branch" in fields:
        branch = WORKER_BRANCH.fullmatch(fields["Worker branch"])
        if not branch or ".." in branch[1] or branch[1].endswith((".", ".lock")):
            raise ValueError("Worker branch must be a codex/ branch in backticks")
        fields["Worker branch"] = branch[1]
    return fields


def issue_status(node, labels):
    statuses = [label for label in labels if label.casefold().startswith("status:") or label in STATUSES]
    state = node.get("state")
    if state == "CLOSED":
        if node.get("stateReason") != "COMPLETED":
            raise ValueError("task issue must be closed as completed")
        if statuses:
            raise ValueError("Complete issue cannot have a status label")
        return "Complete"
    if state != "OPEN":
        raise ValueError("invalid issue state")
    if len(statuses) == 1:
        for status, label in STATUS_LABELS.items():
            if label == statuses[0]:
                return status
    raise ValueError("expected one task status label")


def issue_milestone(node, labels):
    if "milestone" not in node:
        raise ValueError("missing milestone field")
    value = node["milestone"]
    milestone = named_value(value, "title", "milestone title") if value is not None else ""
    phases = [label for label in labels if label.casefold().startswith("phase:")]
    release = RELEASE_TITLE.fullmatch(milestone)
    if release:
        phase = PHASE_LABEL.fullmatch(phases[0]) if len(phases) == 1 else None
        if not phase:
            raise ValueError("release task requires one valid phase label")
        allowed = RELEASE_PHASES.get(release[1])
        if allowed is not None and int(phase[1]) not in allowed:
            raise ValueError(f"phase label {phases[0]!r} is outside milestone {milestone!r}")
    elif phases:
        raise ValueError("phase labels require a release milestone")
    return milestone


def parse_issue_task(node, numbers):
    title = named_value(node, "title", "issue title")
    if LEGACY_TITLE_ID.match(title.strip()):
        raise ValueError("issue title cannot start with a legacy task ID")
    labels = sorted(named_value(label, "name", "label") for label in connection_nodes(node, "labels"))
    if labels.count("task") != 1:
        raise ValueError("expected one task label")
    status = issue_status(node, labels)
    priorities = [label for label in labels if label.casefold().startswith("priority:")]
    if len(priorities) != 1 or priorities[0] not in PRIORITY_LABELS:
        raise ValueError("expected one valid priority label")
    kinds = [label for label in labels if label.casefold().startswith("type:")]
    if len(kinds) != 1 or kinds[0] not in TYPE_LABELS:
        raise ValueError("expected one valid type label")
    milestone = issue_milestone(node, labels)

    body = node.get("body")
    if not isinstance(body, str):
        raise ValueError("issue body must be Markdown text")
    parts = body.splitlines()
    if parts and parts[0].strip() == "---":
        raise ValueError("issue body cannot start with YAML frontmatter")
    fields = issue_body_fields(body)
    assignees = [named_value(person, "login", "assignee")
                 for person in connection_nodes(node, "assignees")]
    owner = fields.get("Worker branch") or ", ".join(sorted(assignees))
    if status == "Ready" and "Worker branch" in fields:
        raise ValueError("Clear the worker branch before returning to Ready")
    if status == "Complete" and owner:
        raise ValueError("Complete issue cannot have an active owner")
    if "Worker branch" in fields:
        issue = str(issue_number(node))
        if not valid_worker_branch(owner, issue) and not re.fullmatch(rf"codex/issue-{issue}-[0-9a-f]{{8}}", owner):
            raise ValueError(f"Worker branch must match the convention for #{issue}")
    if status == "In progress" and not owner:
        raise ValueError("In progress issue requires an assignee or worker branch")

    dependencies = []
    for blocker in connection_nodes(node, "blockedBy"):
        repository = named_value(blocker.get("repository"), "nameWithOwner", "blocker repository")
        number = issue_number(blocker)
        if repository.casefold() != REPOSITORY:
            raise ValueError(f"cross-repository blocker {repository}#{number}")
        if number not in numbers:
            raise ValueError(f"missing blocker #{number}")
        dependencies.append(str(number))

    number = issue_number(node)
    sec = sections(body)
    return Task(
        path=Path(f"#{number}"), id=str(number), number=number, status=status,
        dependencies=tuple(dependencies), question=fields.get("Question", ""),
        reviewer=fields.get("Reviewer", ""), checks=acceptance_checks(sec),
        evidence="\n".join(sec["Progress and verification"]).strip(), owner=owner,
        priority=PRIORITY_LABELS[priorities[0]], milestone=milestone,
        body_hash=sha256(body.encode("utf-8")).hexdigest(), title=title,
        assignees=tuple(sorted(assignees)), labels=tuple(labels),
    )


def github_board(nodes: list[dict]) -> dict[str, Task]:
    if not isinstance(nodes, list) or any(not isinstance(node, dict) for node in nodes):
        raise ValueError("invalid GitHub task issues")
    numbers = set()
    for node in nodes:
        number = issue_number(node)
        if number in numbers:
            raise ValueError(f"duplicate issue #{number}")
        numbers.add(number)
    tasks = []
    issues = []
    for node in nodes:
        try:
            tasks.append(parse_issue_task(node, numbers))
        except ValueError as exc:
            number = node["number"]
            issues.append(Issue(Path(f"#{number}"), str(exc)))
    issues.extend(check_board(tasks, form_prompts(LEGACY_FORM)))
    if issues:
        raise ValueError("\n".join(f"{issue.path}: {issue.message}" for issue in sorted(issues)))
    return {task.id: task for task in tasks}


def read_github_issues(root: Path) -> list[dict]:
    from github_issues import issue_nodes

    return issue_nodes(root)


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


def read_offline_board(directory: Path) -> tuple[list[Task], list[Issue]]:
    if any(path.is_symlink() or path.is_junction() for path in (directory.parent, directory)):
        raise OSError("Use a local task directory without links or junctions")
    prompts = form_prompts(directory / "Template.md")
    tasks, issues = read_board(directory)
    issues.extend(check_board(tasks, prompts))
    return tasks, issues


def main():
    parser = argparse.ArgumentParser(description="Check the project's GitHub task issues without modifying them.")
    parser.add_argument("--offline", type=Path, metavar="TASK_DIRECTORY",
                        help="validate a legacy directory containing task notes and Template.md")
    args = parser.parse_args()
    if args.offline is None:
        try:
            nodes = read_github_issues(ROOT)
        except (OSError, ValueError) as exc:
            print(f"Cannot read GitHub task issues: {exc}", file=sys.stderr)
            return 2
        try:
            board = github_board(nodes)
        except (OSError, UnicodeError) as exc:
            print(f"Cannot read task validation fixture: {exc}", file=sys.stderr)
            return 2
        except ValueError as exc:
            print(exc)
            return 1
        print(f"Task board valid ({len(board)} issues).")
        return 0

    try:
        tasks, issues = read_offline_board(args.offline)
    except (OSError, UnicodeError) as exc:
        print(f"Cannot read task directory: {exc}", file=sys.stderr)
        return 2
    for issue in sorted(issues):
        print(f"{issue.path}: {issue.message}")
    if not issues:
        print(f"Task board valid ({len(tasks)} notes).")
    return int(bool(issues))


if __name__ == "__main__":
    sys.exit(main())
