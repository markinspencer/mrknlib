from hashlib import sha256
from html import unescape
import json
import os
from pathlib import Path
import re
import subprocess
import urllib.error
import urllib.request


REPOSITORY = "markinspencer/mrknlib"
PHASE_REFLECTION = "Phase reflection"
REFLECTION_REMINDER = (
    "After independent phase review and before completion, use .agents/skills/brain-reflect/SKILL.md. "
    "Add a ## Phase reflection section with a '- `brain/Note title.md` - <lesson>' line for each "
    "lesson linked in Project memory on local main, or 'No new lesson - <reason>'. "
    "Write the lesson or reason in plain text."
)
NO_NEW_LESSON = re.compile(r" {0,3}No new lesson +[—-] +(\S.*)")
LESSON = re.compile(r" {0,3}- +`brain/([^./\\`][^/\\`]*\.md)` +[—-] +(\S.*)")
OMITTED_MARKUP = "\x00"
MEMORY_LINK = re.compile(r"(?<!\\)\[\[([^\[\]|\x00]+)(?:\|[^\[\]\x00]+)?\]\]")
INLINE_CODE = re.compile(r"(?<!`)(`+)(?!`).*?(?<!`)\1(?!`)")
SECTION_HEADING = re.compile(r" {0,3}(#{1,2})(?:[ \t]+(.*?))?(?:[ \t]+#*)?[ \t]*")
ORIGINS = {
    f"https://github.com/{REPOSITORY}", f"https://github.com/{REPOSITORY}.git",
    f"git@github.com:{REPOSITORY}.git", f"ssh://git@github.com/{REPOSITORY}.git",
}
QUERY = """
query($after: String) {
  repository(owner: "markinspencer", name: "mrknlib") {
    issues(first: 100, after: $after, labels: ["task"], orderBy: {field: CREATED_AT, direction: ASC}) {
      pageInfo { hasNextPage endCursor }
      nodes {
        number title body state stateReason
        milestone { title }
        labels(first: 100) { nodes { name } pageInfo { hasNextPage } }
        assignees(first: 100) { nodes { login } pageInfo { hasNextPage } }
        blockedBy(first: 100) {
          nodes { number repository { nameWithOwner } }
          pageInfo { hasNextPage }
        }
      }
    }
  }
}
"""


class NoRedirect(urllib.request.HTTPRedirectHandler):
    def redirect_request(self, *args):
        return None


def authentication(root):
    remote = subprocess.run(["git", "remote", "get-url", "origin"], cwd=root,
                            text=True, capture_output=True)
    if remote.returncode or remote.stdout.strip() not in ORIGINS:
        raise ValueError(f"Expected GitHub origin {REPOSITORY}. Check the checkout.")
    token = os.environ.get("GH_TOKEN") or os.environ.get("GITHUB_TOKEN")
    if token:
        return token
    result = subprocess.run(["git", "credential", "fill"], cwd=root, text=True, capture_output=True,
                            env={**os.environ, "GIT_TERMINAL_PROMPT": "0", "GCM_INTERACTIVE": "never"},
                            input=f"url=https://github.com/{REPOSITORY}.git\n\n", timeout=30)
    for line in result.stdout.splitlines():
        if not result.returncode and line.startswith("password=") and line[9:]:
            return line[9:]
    raise ValueError("Sign in to GitHub through Git or supply GH_TOKEN for this repository.")


def request(token, path, payload, method="POST"):
    req = urllib.request.Request("https://api.github.com" + path, method=method,
                                 data=json.dumps(payload).encode(), headers={
        "Authorization": "Bearer " + token, "Accept": "application/vnd.github+json",
        "Content-Type": "application/json", "User-Agent": "mrknlib-workflow",
        "X-GitHub-Api-Version": "2022-11-28",
    })
    try:
        with urllib.request.build_opener(NoRedirect).open(req, timeout=45) as response:
            result = json.load(response)
    except urllib.error.HTTPError as error:
        raise ValueError(f"GitHub returned HTTP {error.code}. Check access and live state before retrying.") from None
    except (OSError, ValueError):
        raise ValueError("No reliable GitHub response. Check the issue before retrying.") from None
    if result.get("errors"):
        raise ValueError("GitHub returned incomplete issue data. Check access and rate limits.")
    return result


def issue_nodes(root: Path):
    token = authentication(root)
    nodes = []
    cursor = None
    while True:
        page = request(token, "/graphql", {"query": QUERY, "variables": {"after": cursor}})
        try:
            issues = page["data"]["repository"]["issues"]
            for issue in issues["nodes"]:
                for field in ("labels", "assignees", "blockedBy"):
                    if issue[field]["pageInfo"]["hasNextPage"]:
                        raise ValueError(f"Incomplete {field} for issue #{issue['number']}")
                nodes.append(issue)
            if not issues["pageInfo"]["hasNextPage"]:
                break
            after = issues["pageInfo"]["endCursor"]
            if not after or after == cursor:
                raise ValueError("Incomplete GitHub issue page")
            cursor = after
        except (KeyError, TypeError):
            raise ValueError("Incomplete GitHub response. No tasks can be dispatched.") from None
    if not nodes:
        raise ValueError("No GitHub issues labeled task. Check repository access.")
    return nodes


def is_phase_review(task):
    from check_tasks import PHASE_LABEL

    return "type: review" in task.labels and any(PHASE_LABEL.fullmatch(label) for label in task.labels)


def visible_section(body, title, *, obsidian=False):
    from check_tasks import visible_lines

    inside = False
    in_obsidian_comment = False
    replacement = OMITTED_MARKUP if obsidian else ""
    for _, line in visible_lines(body, inline_comment_replacement=replacement):
        if obsidian:
            parts = INLINE_CODE.sub(OMITTED_MARKUP, line).split("%%")
            line = OMITTED_MARKUP.join(parts[int(in_obsidian_comment)::2])
            if len(parts) % 2 == 0:
                in_obsidian_comment = not in_obsidian_comment
        heading = SECTION_HEADING.fullmatch(line.replace(OMITTED_MARKUP, "") if obsidian else line)
        if heading:
            inside = heading.groups() == ("##", title)
        elif inside and re.match(r"^ {0,3}\S", line):
            yield line.rstrip()


def read_memory_blob(root, blob):
    result = subprocess.run(["git", "cat-file", "blob", blob], cwd=root, capture_output=True)
    if not result.returncode:
        try:
            return result.stdout.decode("utf-8-sig")
        except UnicodeError:
            pass
    return ""


def require_committed_lessons(root, names, issue):
    tree = subprocess.run(["git", "ls-tree", "-z", "refs/heads/main:brain"], cwd=root,
                          encoding="utf-8", capture_output=True)
    blobs = {}
    if not tree.returncode:
        for entry in tree.stdout.removesuffix("\0").split("\0"):
            attributes, _, name = entry.partition("\t")
            if attributes.startswith(("100644 blob ", "100755 blob ")):
                blobs[name] = attributes.split()[-1]
    index = read_memory_blob(root, blobs["Index.md"]) if "Index.md" in blobs else ""
    links = {target
             for line in visible_section(index, "Project memory", obsidian=True)
             for target in MEMORY_LINK.findall(line)}
    for name in names:
        if (name.casefold() == "index.md" or name not in blobs
                or (name not in links and name.removesuffix(".md") not in links)
                or not read_memory_blob(root, blobs[name]).strip()):
            raise ValueError(f"#{issue} Phase reflection requires brain/{name} to be a nonempty note "
                             "linked under Project memory in brain/Index.md on local main.")


def has_reflection_text(text):
    text = unescape(text)
    return any(character.isalnum() for character in text) and not any(
        markup in text for markup in ("<", ">", "](", "][")
    )


def require_phase_reflection(root, task, body, closing):
    if not is_phase_review(task) or closing == (task.status == "Complete"):
        return
    lines = list(visible_section(body, PHASE_REFLECTION))
    if not closing:
        if lines:
            raise ValueError(f"#{task.number} Clear the Phase reflection result before reopening.")
        return
    no_lesson = NO_NEW_LESSON.fullmatch(lines[0]) if len(lines) == 1 else None
    if no_lesson and has_reflection_text(no_lesson[1]):
        return
    lessons = [LESSON.fullmatch(line) for line in lines]
    if not lessons or not all(lesson is not None and has_reflection_text(lesson[2]) for lesson in lessons):
        raise ValueError(f"#{task.number} {REFLECTION_REMINDER}")
    require_committed_lessons(root, (lesson[1] for lesson in lessons), task.number)


def change_issue(root, nodes, task, body, status):
    from check_tasks import STATUS_LABELS, github_board

    original = next(node for node in nodes if node["number"] == task.number)
    labels = [label for label in original["labels"]["nodes"] if label["name"] not in STATUS_LABELS.values()]
    closing = status == "Complete"
    require_phase_reflection(root, task, body, closing)
    if not closing:
        labels.append({"name": STATUS_LABELS[status]})
    revised = dict(original, body=body, labels={"nodes": labels},
                   state="CLOSED" if closing else "OPEN", stateReason="COMPLETED" if closing else None)
    payload = {"body": body, "labels": [label["name"] for label in labels]}
    if closing and task.assignees:
        revised["assignees"] = {"nodes": []}
        payload["assignees"] = []
    proposal = [revised if node is original else node for node in nodes]
    expected = github_board(proposal)[task.id]
    if task.status != status and (closing or task.status == "Complete"):
        payload.update(state="closed" if closing else "open", state_reason="completed" if closing else "reopened")
    request(authentication(root), f"/repos/{REPOSITORY}/issues/{task.number}", payload, "PATCH")
    actual = github_board(issue_nodes(root)).get(task.id)
    if actual != expected:
        raise ValueError(f"Check GitHub issue #{task.number}. The saved task differs from the proposal.")
    return actual


def issue_inputs(task):
    return [task.title, task.body_hash, task.milestone, sorted(task.labels),
            sorted(task.dependencies), sorted(task.assignees)]


def claim(root, task_id, job):
    from check_tasks import github_board, visible_lines

    nodes = issue_nodes(root)
    task = github_board(nodes).get(task_id)
    if not task:
        raise ValueError(f"Missing task {task_id}. Check the issue before resuming.")
    if task.number != job["issue"]:
        raise ValueError(f"GitHub issue changed for {task_id}")
    if task.owner == job["branch"] and task.status == "In progress" and not task.assignees:
        return
    if task.owner or task.status != "Ready" or issue_inputs(task) != job["claiming"]:
        raise ValueError(f"Claim changed for {task_id}. Reconcile on GitHub first.")
    body = next(n["body"] for n in nodes if n["number"] == task.number)
    marker = "## Checkpoint"
    line = "**Worker branch** `" + job["branch"] + "`"
    newline = "\r\n" if "\r\n" in body else "\n"
    lines = body.splitlines()
    for index, text in visible_lines(body):
        if re.fullmatch(r" {0,3}##\s+Checkpoint\s*#*\s*", text):
            lines[index + 1:index + 1] = ["", line]
            break
    else:
        lines.extend(["", marker, "", line])
    body = newline.join(lines)
    updated = change_issue(root, nodes, task, body, "In progress")
    if updated.owner != job["branch"]:
        raise ValueError("Confirm the worker branch on GitHub before starting work.")


def find_task(nodes, task_id):
    from check_tasks import github_board

    board = github_board(nodes)
    if task_id not in board:
        raise ValueError(f"No tracked issue for {task_id}")
    task = board[task_id]
    node = next(item for item in nodes if item["number"] == task.number)
    revision = sha256(json.dumps(node, sort_keys=True).encode()).hexdigest()
    return task, node, revision


def show_task(root, task_id):
    task, node, revision = find_task(issue_nodes(root), task_id)
    result = {"number": task.number, "title": node["title"], "body": node["body"], "revision": revision,
              "status": task.status, "owner": task.owner, "assignees": task.assignees,
              "priority": task.priority, "milestone": task.milestone, "labels": task.labels,
              "depends_on": task.dependencies}
    if task.status != "Complete" and is_phase_review(task):
        result["phase_reflection"] = REFLECTION_REMINDER
    return result


def edit_task(root, args):
    nodes = issue_nodes(root)
    task, _, revision = find_task(nodes, args.task)
    if args.expected != revision:
        raise ValueError(f"Stale issue #{task.number}. Read the current issue and reconcile your edits.")
    body = args.body.read_text(encoding="utf-8-sig").strip()
    status = args.status or task.status
    if not body:
        raise ValueError("Supply the full issue body.")
    saved = change_issue(root, nodes, task, body, status)
    return {"number": saved.number, "status": saved.status}
