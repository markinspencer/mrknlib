import argparse
from collections import defaultdict
from dataclasses import dataclass
from graphlib import CycleError, TopologicalSorter
from hashlib import sha256
from pathlib import Path
import re
import sys

STATUS_LABELS = {
    "Ready": "status: ready",
    "In progress": "status: in progress",
    "Needs human input": "status: needs input",
}
STATUSES = {*STATUS_LABELS, "Complete"}
PRIORITIES = ("High", "Normal", "Low")
PRIORITY_LABELS = {f"priority: {priority.lower()}": priority for priority in PRIORITIES}
TYPE_LABELS = {"type: feature", "type: bug", "type: review", "type: infrastructure", "type: documentation"}
RELEASE_PHASES = {"R1": range(1, 10), "R2": {10, 11, 13}, "R2b": {12}}
ROOT = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(ROOT / "tools"))
from conventions import valid_worker_branch
import github_issues

ISSUE_TEMPLATE = Path(__file__).with_name("fixtures") / "issue-template.md"
LEGACY_TITLE_ID = re.compile(r"T-[0-9]{3,}\b", re.IGNORECASE)
RELEASE_TITLE = re.compile(r"(R[1-9][0-9]*|R2b) · \S.*")
PHASE_LABEL = re.compile(r"phase: M([1-9][0-9]*)")
ISSUE_FIELD = re.compile(r"^ {0,3}\*\*(Worker branch|Question|Reviewer)\*\*(.*)$")
WORKER_BRANCH = re.compile(r"`(codex/[a-zA-Z0-9._/-]+)`")
FENCE = re.compile(r"^ {0,3}(`{3,}|~{3,})(.*)$")
BOX = re.compile(r"^\s*[-*+]\s+\[(.)\]\s*(.*)$")


@dataclass(frozen=True)
class Task:
    number: int
    status: str
    dependencies: tuple[str, ...]
    question: str
    reviewer: str
    checks: tuple[tuple[bool, str], ...]
    evidence: str
    owner: str
    priority: str
    milestone: str
    body_hash: str
    title: str
    assignees: tuple[str, ...]
    labels: tuple[str, ...]

    @property
    def id(self) -> str:
        return str(self.number)


@dataclass(frozen=True, order=True)
class Issue:
    number: int
    message: str


def visible_lines(body, *, inline_comment_replacement=None):
    strip_inline_comments = inline_comment_replacement is not None
    fence = None
    comment = False
    for index, line in enumerate(body.splitlines()):
        match = FENCE.fullmatch(line)
        if fence:
            if match and match[1].startswith(fence) and not match[2].strip():
                fence = None
            continue
        if not strip_inline_comments and (comment or re.match(r"^ {0,3}<!--", line)):
            comment = "-->" not in line
            continue
        if not comment and match and (match[1][0] == "~" or "`" not in match[2]):
            fence = match[1]
            continue
        if strip_inline_comments:
            if comment:
                _, end, line = line.partition("-->")
                if not end:
                    continue
                comment = False
            line = re.sub(r"<!--.*?-->", inline_comment_replacement, line)
            if "<!--" in line:
                line = line.partition("<!--")[0]
                comment = True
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
    issue = issue_number(node)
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
    if "Worker branch" in fields and not valid_worker_branch(owner, str(issue)):
        raise ValueError(f"Worker branch must match the convention for #{issue}")
    if status == "In progress" and not owner:
        raise ValueError("In progress issue requires an assignee or worker branch")

    dependencies = []
    for blocker in connection_nodes(node, "blockedBy"):
        repository = named_value(blocker.get("repository"), "nameWithOwner", "blocker repository")
        number = issue_number(blocker)
        if repository.casefold() != github_issues.REPOSITORY:
            raise ValueError(f"cross-repository blocker {repository}#{number}")
        if number not in numbers:
            raise ValueError(f"missing blocker #{number}")
        dependencies.append(str(number))

    sec = sections(body)
    return Task(
        number=issue, status=status,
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
    board = {}
    issues = []
    for node in nodes:
        try:
            task = parse_issue_task(node, numbers)
            board[task.id] = task
        except ValueError as exc:
            issues.append(Issue(node["number"], str(exc)))
    issues.extend(check_board(board, form_prompts(ISSUE_TEMPLATE)))
    if issues:
        raise ValueError("\n".join(f"#{issue.number}: {issue.message}" for issue in sorted(issues)))
    return board


def check_board(board: dict[str, Task], prompts: set[str]) -> list[Issue]:
    issues = []
    for task_id, task in board.items():
        def report(message):
            issues.append(Issue(task.number, message))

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
            if dep == task_id:
                report(f"self dependency {dep}")
            elif dep not in board:
                report(f"missing dependency {dep}")
            elif task.status in {"In progress", "Complete"} and board[dep].status != "Complete":
                report(f"dependency {dep} must be Complete")

    graph = {key: [dep for dep in task.dependencies if dep in board and dep != key]
             for key, task in board.items()}
    try:
        TopologicalSorter(graph).prepare()
    except CycleError as exc:
        cycle = exc.args[1]
        issues.append(Issue(board[cycle[0]].number, "dependency cycle: " + " -> ".join(cycle)))
    return issues


def main():
    parser = argparse.ArgumentParser(description="Check the project's GitHub task issues without modifying them.")
    parser.parse_args()
    try:
        nodes = github_issues.issue_nodes(ROOT)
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


if __name__ == "__main__":
    sys.exit(main())
