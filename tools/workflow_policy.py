import ntpath
from pathlib import Path, PureWindowsPath
import re
import stat

from check_tasks import PRIORITIES, Task, github_board
import github_issues


PRIORITY = {priority: order for order, priority in enumerate(PRIORITIES)}
INVALID_PATH_CHARS = re.compile(r'[\x00-\x1f*?\[\]:"<>|]')
is_windows_reserved = getattr(ntpath, "isreserved", lambda part: PureWindowsPath(part).is_reserved())


def load_board(root: Path) -> dict[str, Task]:
    try:
        return github_board(github_issues.issue_nodes(root))
    except OSError as exc:
        raise ValueError(f"Cannot read GitHub task board: {exc}") from exc


def ordered_ready(board: dict[str, Task], ids: list[str]) -> list[str]:
    unknown = sorted(set(ids).difference(board))
    if unknown:
        raise ValueError("Unknown GitHub issue numbers: " + ", ".join(unknown))
    ready = []
    for task_id in dict.fromkeys(ids):
        task = board[task_id]
        if task.status == "Ready" and not task.owner and all(
            board[dep].status == "Complete" for dep in task.dependencies
        ):
            ready.append(task_id)

    def order(task_id):
        task = board[task_id]
        return PRIORITY[task.priority], task.number

    return sorted(ready, key=order)


def _within(path: str, scope: str) -> bool:
    path, scope = path.casefold(), scope.casefold()
    return path == scope or path.startswith(scope + "/")


def _overlap(left: str, right: str) -> bool:
    return _within(left, right) or _within(right, left)


def normalize_paths(root: Path, paths: list[str]) -> list[str]:
    if not isinstance(paths, list) or not paths or any(not isinstance(path, str) for path in paths):
        raise ValueError("Declare repository paths as a nonempty list of strings")
    root = root.resolve(strict=True)
    normalized = []
    for raw in paths:
        path = raw.replace("\\", "/")
        parts = path.split("/")
        if INVALID_PATH_CHARS.search(path) or any(
            not part or part.endswith((".", " ")) or part.casefold() in {".git", "git~1"}
            or is_windows_reserved(part)
            for part in parts
        ):
            raise ValueError(f"Invalid repository path: {raw!r}")
        current = root
        for i, part in enumerate(parts):
            entry = current / part
            try:
                info = entry.lstat()
            except FileNotFoundError:
                break
            except OSError as exc:
                raise ValueError(f"Cannot inspect repository path: {raw!r}") from exc
            if stat.S_ISLNK(info.st_mode) or entry.is_junction():
                raise ValueError(f"Links and junctions cannot be assigned: {raw!r}")
            if i < len(parts) - 1 and not stat.S_ISDIR(info.st_mode):
                raise ValueError(f"Repository path descends from a file: {raw!r}")
            current = entry
        try:
            actual = current.resolve(strict=True).as_posix()
        except (OSError, RuntimeError) as exc:
            raise ValueError(f"Cannot resolve repository path: {raw!r}") from exc
        if actual.casefold() != current.as_posix().casefold():
            raise ValueError(f"Repository path uses an alias: {raw!r}")
        normalized.append(path)
    return normalized


def overlaps(left: list[str], right: list[str]) -> bool:
    return any(_overlap(a, b) for a in left for b in right)


def outside(paths: list[str], changed: list[str]) -> list[str]:
    return [path for path in changed if not any(_within(path, scope) for scope in paths)]
