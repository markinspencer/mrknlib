import argparse
from contextlib import contextmanager
from dataclasses import dataclass
from hashlib import file_digest, sha256
import json
import os
from pathlib import Path
import re
import stat
import subprocess
import sys

sys.path.insert(0, str(Path(__file__).resolve().parents[1] / "verification"))
from github_issues import claim, edit_task, issue_inputs, show_task
from conventions import (
    ISSUE_NUMBER, KINDS, marks_breaking_change, parse_commit, reject_closing_references, valid_worker_branch,
    worker_branch,
)


ROOT = Path.cwd()
ISSUE_NUMBER_MESSAGE = "Use a positive GitHub issue number without a prefix or leading zero"
DISPOSABLE_SCRATCH = "discard-on-retire"


class MergeConflict(ValueError):
    pass


def require(condition, message):
    if not condition:
        raise ValueError(message)


def parse_issue_number(value):
    if not re.fullmatch(ISSUE_NUMBER, value):
        raise argparse.ArgumentTypeError(ISSUE_NUMBER_MESSAGE)
    return value


def valid_assignments(jobs):
    return isinstance(jobs, dict) and all(
        re.fullmatch(ISSUE_NUMBER, issue) and isinstance(job, dict)
        and job.get("task") == issue and type(job.get("issue")) is int and str(job["issue"]) == issue
        and isinstance(job.get("branch"), str) and valid_worker_branch(job["branch"], issue)
        for issue, job in jobs.items()
    )


def git(*args, cwd=ROOT):
    result = subprocess.run(["git", *args], cwd=cwd, capture_output=True,
                            encoding="utf-8", errors="strict")
    if args[0] == "merge-tree" and result.returncode == 1:
        raise MergeConflict(result.stdout.strip())
    if result.returncode:
        raise ValueError((result.stderr or result.stdout).strip() or f"git {args[0]} failed")
    return result.stdout.rstrip("\r\n")


def resolve_commit(ref):
    return git("rev-parse", "--verify", "--end-of-options", f"{ref}^{{commit}}")


def messages(base, head):
    raw = git("log", "--no-merges", "--reverse", "-z", "--format=%H%x00%B", f"{base}..{head}", "--")
    if raw:
        parts = iter(raw.removesuffix("\0").split("\0"))
        yield from zip(parts, parts, strict=True)


def validate_commits(issue, base, head):
    require(base != head and contains(head, base) and not git("rev-list", "--merges", f"{base}..{head}"),
            "Expected linear work based on the assigned commit")
    breaking = []
    for sha, message in messages(base, head):
        try:
            commit = parse_commit(message, issue)
        except ValueError as error:
            raise ValueError(f"{sha[:12]} on #{issue}: {error}") from None
        if commit.breaking:
            breaking.append(sha)
    return breaking


def release_notes(base, head):
    require(contains(head, base), "The notes baseline must be an ancestor of the selected revision")
    categories = {
        "feat": "Features", "fix": "Fixes", "perf": "Performance", "refactor": "Refactoring",
        "test": "Tests", "docs": "Documentation", "build": "Build", "ci": "Continuous integration",
        "chore": "Maintenance", "revert": "Reverts",
    }
    groups = {key: [] for key in ("Breaking changes", *categories.values(), "Other changes")}
    for sha, message in messages(base, head):
        try:
            commit = parse_commit(message)
        except ValueError:
            subject = message.partition("\n")[0].strip() or sha[:12]
            groups["Other changes"].append(subject)
        else:
            group = "Breaking changes" if commit.breaking else categories[commit.kind]
            groups[group].append(f"**{commit.scope}** {commit.description} (#{commit.issue})")
    sections = [f"## {title}\n\n" + "\n".join(f"- {entry}" for entry in entries)
                for title, entries in groups.items() if entries]
    return {"base": base, "head": head, "markdown": "\n\n".join(sections)}


def current_board():
    from workflow_policy import load_board

    return load_board(ROOT)


def assignment_scope(entry):
    from workflow_policy import normalize_paths

    if isinstance(entry, list):
        return normalize_paths(ROOT, entry), None
    require(isinstance(entry, dict) and set(entry) == {"paths", "type"}
            and isinstance(entry["type"], str) and entry["type"] in KINDS,
            "Use a path list or supply paths and a valid branch type")
    return normalize_paths(ROOT, entry["paths"]), entry["type"]


def tip(branch):
    return git("rev-parse", "--verify", "refs/heads/" + branch)


def contains(head, commit):
    return git("merge-base", head, commit) == commit


def common_dir(path):
    return Path(git("rev-parse", "--path-format=absolute", "--git-common-dir", cwd=path)).resolve()


@contextmanager
def exclusive(directory):
    with (directory / "lock").open("a+b") as lock:
        try:
            if os.name == "nt":
                import msvcrt
                lock.seek(0)
                msvcrt.locking(lock.fileno(), msvcrt.LK_NBLCK, 1)
            else:
                import fcntl
                fcntl.flock(lock, fcntl.LOCK_EX | fcntl.LOCK_NB)
        except OSError as error:
            raise ValueError("Workflow queue busy. Check status and retry.") from error
        yield


@dataclass(frozen=True)
class ScratchFile:
    identity: tuple[int, int, int, int]
    bytes: int
    modified: int
    changed: int
    digest: bytes


@dataclass(frozen=True)
class ScratchPlan:
    root: Path
    checkout: Path
    ancestors: dict[Path, tuple[int, int, int, int]]
    directories: dict[Path, tuple[int, int, int, int]]
    files: dict[Path, ScratchFile]


def scratch_stat(path):
    info = path.lstat()
    attributes = getattr(info, "st_file_attributes", 0)
    require(not stat.S_ISLNK(info.st_mode) and not attributes & stat.FILE_ATTRIBUTE_REPARSE_POINT,
            f"Link or reparse point: {path}")
    require(info.st_ino, f"No filesystem identity: {path}")
    return info, (info.st_dev, info.st_ino, info.st_mode, attributes)


def entry_exists(path):
    try:
        path.lstat()
    except FileNotFoundError:
        return False
    return True


def check_git_metadata(directory):
    require(not entry_exists(directory / ".git"), f"Git worktree: {directory}")
    if entry_exists(directory / "HEAD"):
        require(not any(entry_exists(directory / name) for name in ("objects", "refs", "reftable", "commondir")),
                f"Git metadata: {directory}")


def scratch_directory(path, checkout):
    info, identity = scratch_stat(path)
    require(stat.S_ISDIR(info.st_mode), f"Expected a directory: {path}")
    if path != checkout and path.is_relative_to(checkout):
        check_git_metadata(path)
    return identity


def file_version(info):
    return (info.st_dev, info.st_ino, stat.S_IFMT(info.st_mode), info.st_nlink,
            info.st_size, info.st_mtime_ns, info.st_birthtime_ns if os.name == "nt" else info.st_ctime_ns)


def scratch_file(path, info, identity):
    require(stat.S_ISREG(info.st_mode) and info.st_nlink == 1,
            f"Expected a regular file with one link: {path}")
    version = file_version(info)
    with path.open("rb") as handle:
        require(file_version(os.fstat(handle.fileno())) == version, f"Scratch file changed: {path}")
        digest = file_digest(handle, sha256).digest()
        require(file_version(os.fstat(handle.fileno())) == version, f"Scratch file changed: {path}")
    return ScratchFile(identity, info.st_size, info.st_mtime_ns, info.st_ctime_ns, digest)


def unpinned(directory):
    pin = directory / ".keep"
    require(not entry_exists(pin), f"Pinned by {pin}")


def inspect_scratch(root, checkout, common):
    from workflow_policy import INVALID_PATH_CHARS, is_windows_reserved

    try:
        ancestors = {path: scratch_directory(path, checkout) for path in reversed(root.parents)}
        directories = {root: scratch_directory(root, checkout)}
    except FileNotFoundError:
        return None
    unpinned(root.parent)
    require(common_dir(checkout) == common
            and Path(git("rev-parse", "--show-toplevel", cwd=checkout)).resolve() == checkout,
            f"Scratch checkout changed: {checkout}")
    relative = root.relative_to(checkout).as_posix()
    require(root.resolve(strict=True).relative_to(checkout).as_posix() == relative,
            f"Scratch path uses an alias: {root}")
    pathspec = ":(icase,literal)" if os.name == "nt" else ":(literal)"
    require(not git("ls-files", "--", pathspec + relative, cwd=checkout),
            f"Scratch contains tracked files: {root}")
    files = {}
    pending = [root]
    while pending:
        directory = pending.pop()
        for path in sorted(directory.iterdir()):
            name = path.name
            require(name.casefold() != ".keep", f"Pinned by {path}")
            require(name.casefold() not in {".git", "git~1"}, f"Git metadata: {path}")
            require(os.name != "nt" or (not name.endswith((".", " ")) and not INVALID_PATH_CHARS.search(name)
                                        and not is_windows_reserved(name)),
                    f"Unexpected scratch entry: {path}")
            info, identity = scratch_stat(path)
            if stat.S_ISDIR(info.st_mode):
                check_git_metadata(path)
                directories[path] = identity
                pending.append(path)
            else:
                files[path] = scratch_file(path, info, identity)
    return ScratchPlan(root, checkout, ancestors, directories, files)


def check_scratch_parents(path, plan):
    for parent in reversed(path.parents):
        expected = plan.ancestors.get(parent) or plan.directories[parent]
        require(scratch_directory(parent, plan.checkout) == expected, f"Scratch directory changed: {parent}")
        if parent == plan.root.parent or parent.is_relative_to(plan.root):
            unpinned(parent)


def scratch_report(plans, skipped, common, dry_run):
    report = {"files": 0, "bytes": 0, "roots": [], "skipped": skipped}
    for plan in plans:
        root = plan.root
        report["roots"].append(str(root))
        if dry_run:
            report["files"] += len(plan.files)
            report["bytes"] += sum(file.bytes for file in plan.files.values())
            continue
        try:
            require(inspect_scratch(root, plan.checkout, common) == plan, f"Scratch changed: {root}")
            for path, file in plan.files.items():
                check_scratch_parents(path, plan)
                require(scratch_file(path, *scratch_stat(path)) == file, f"Scratch file changed: {path}")
                path.unlink()
                report["files"] += 1
                report["bytes"] += file.bytes
            for path, identity in reversed(plan.directories.items()):
                check_scratch_parents(path, plan)
                require(scratch_directory(path, plan.checkout) == identity, f"Scratch directory changed: {path}")
                path.rmdir()
        except (ValueError, OSError, RuntimeError) as error:
            skipped.append({"path": str(root), "reason": str(error)})
    return report


class Workflow:
    def __init__(self, directory):
        self.file = directory / "queue.json"
        self.state = {"jobs": {}, "parked": {}}
        if self.file.exists():
            self.state = json.loads(self.file.read_text(encoding="utf-8"))
            message = ("Invalid workflow queue. Reconcile saved assignments and branch claims "
                       f"in {self.file} before retrying.")
            require(isinstance(self.state, dict) and valid_assignments(self.state.get("jobs"))
                    and isinstance(self.state.get("parked"), dict), message)
            for key in ("candidate", "conflict"):
                if key in self.state:
                    snapshot = self.state[key]
                    require(isinstance(snapshot, dict) and valid_assignments(snapshot.get("queued")), message)
                    if key == "candidate":
                        require(isinstance(snapshot.get("checks"), dict)
                                and snapshot["checks"].keys() == snapshot["queued"].keys(), message)
        self.jobs = self.state["jobs"]
        self.parked = self.state["parked"]
        self.common = directory.parent

    def invalidate(self, task):
        for key in ("candidate", "conflict"):
            if task in self.state.get(key, {}).get("queued", {}):
                del self.state[key]

    def save(self):
        temp = self.file.with_suffix(".tmp")
        temp.write_text(json.dumps(self.state, indent=2), encoding="utf-8")
        temp.replace(self.file)

    def get(self, task):
        require(task in self.jobs, f"No assignment for {task}")
        return self.jobs[task]

    def checkout(self, slot):
        identity = sha256(str(self.common).encode()).hexdigest()[:10]
        return Path.home() / ".codex" / "worktrees" / f"mrkn-{identity}-{slot}" / self.common.parent.name

    def inspect_slot(self, path):
        require(path.is_dir() and not path.is_symlink() and not path.is_junction()
                and common_dir(path) == self.common
                and Path(git("rev-parse", "--show-toplevel", cwd=path)).resolve() == path.resolve(),
                f"Not a pool checkout: {path}")
        require(not git("status", "--porcelain", "--untracked-files=all", cwd=path),
                f"Preserve changes in dirty checkout: {path}")
        metadata = Path(git("rev-parse", "--absolute-git-dir", cwd=path))
        for marker in ("MERGE_HEAD", "CHERRY_PICK_HEAD", "REVERT_HEAD", "rebase-apply", "rebase-merge", "locked"):
            require(not (metadata / marker).exists(),
                    f"Unfinished Git operation in {path}")
        return git("branch", "--show-current", cwd=path), git("rev-parse", "HEAD", cwd=path)

    def free_slots(self):
        busy = {j.get("slot") for j in self.jobs.values()}
        for slot in ("1", "2", "3"):
            if slot in busy:
                continue
            path = self.checkout(slot)
            if slot in self.parked:
                try:
                    state = self.inspect_slot(path)
                except (ValueError, OSError) as error:
                    print(f"Skipping {path}: {error}", file=sys.stderr)
                    continue
                if state == ("", self.parked[slot]):
                    yield slot
            elif not path.exists():
                yield slot

    def start(self, job, slot, revision):
        path = self.checkout(slot)
        run = job["branch"].split("/")[-1]
        runs = path / "verification" / "runs" / run
        job.update(slot=slot, checkout=str(path), starting=revision,
                   build=str(path / "build" / run), runs=str(runs), scratch=str(runs / DISPOSABLE_SCRATCH))
        self.save()
        return self.finish_start(job)

    def finish_start(self, job):
        slot, revision, branch = job["slot"], job["starting"], job["branch"]
        path = self.checkout(slot)
        require(str(path) == job["checkout"], "Pool location changed")
        if not path.exists():
            require(slot not in self.parked, "Missing parked checkout")
            git("worktree", "add", "--detach", str(path), revision)
        current, head = self.inspect_slot(path)
        if not current:
            require(head == self.parked.get(slot, revision), "Unexpected detached commit")
            if "sha" in job:
                require(tip(branch) == revision, "Queued branch changed")
                git("switch", "--no-overwrite-ignore", branch, cwd=path)
            else:
                git("switch", "--no-overwrite-ignore", "-c", branch, revision, cwd=path)
        require(self.inspect_slot(path) == (branch, revision), "Unexpected worker branch or tip")
        for name in ("build", "runs"):
            Path(job[name]).mkdir(parents=True, exist_ok=True)
        self.parked.pop(slot, None)
        for key in ("starting", "sha", "passed", "inputs", "environment", "reviewed_issue", "breaking"):
            job.pop(key, None)
        self.save()
        return self.publish_claim(job)

    def publish_claim(self, job):
        if "claiming" in job:
            claim(ROOT, job["task"], job)
            del job["claiming"]
            self.save()
        return job

    def dispatch(self, args):
        from workflow_policy import ordered_ready, overlaps

        scopes = json.loads(args.scopes.read_text(encoding="utf-8-sig"))
        require(isinstance(scopes, dict) and scopes, "Supply an explicit issue-to-paths object")
        require(all(re.fullmatch(ISSUE_NUMBER, issue) for issue in scopes), ISSUE_NUMBER_MESSAGE)
        board = current_board()
        ready = ordered_ready(board, list(scopes))
        assignments = {t: assignment_scope(entry) for t, entry in scopes.items()}
        slots = self.free_slots()
        branches = git("for-each-ref", "--format=%(refname:strip=2)", "refs/heads").splitlines()
        reserved = [job["paths"] for job in self.jobs.values()]
        planned = {}
        for task in ready:
            paths, kind = assignments[task]
            if task in self.jobs or any(overlaps(paths, taken) for taken in reserved):
                continue
            if len(planned) == args.limit or not (slot := next(slots, None)):
                break
            issue = board[task]
            branch = worker_branch(task, issue.title, issue.labels, kind)
            for existing in branches:
                left, right = existing.casefold() + "/", branch.casefold() + "/"
                require(not (left.startswith(right) or right.startswith(left)),
                        f"Local branch {existing} conflicts with {branch}. Choose another branch type or reconcile the ref.")
            reserved.append(paths)
            planned[task] = (slot, {"base": tip("main"), "branch": branch, "paths": paths,
                                    "task": task, "issue": issue.number, "claiming": issue_inputs(issue)})
        assigned = {}
        for task, (slot, job) in planned.items():
            self.jobs[task] = job
            assigned[task] = self.start(job, slot, job["base"])
        return assigned

    def release(self, job):
        path, slot = Path(job["checkout"]), job["slot"]
        require(path == self.checkout(slot), "Pool location changed")
        current, head = self.inspect_slot(path)
        require(current in ("", job["branch"]) and head == job["sha"], "Worker moved")
        if current:
            git("switch", "--detach", head, cwd=path)
        self.parked[slot] = head
        for key in ("slot", "checkout"):
            del job[key]
        self.save()
        return job

    def queue(self, args):
        from workflow_policy import normalize_paths, outside

        job = self.get(args.task)
        require("slot" in job and "starting" not in job and "sha" not in job, "Not an active assignment")
        task = confirm_owner(current_board(), args.task, job)
        require(args.passed.strip(), "Record the passed checks and observations")
        require(self.inspect_slot(Path(job["checkout"])) == (job["branch"], args.sha)
                and tip(job["branch"]) == args.sha, "Report the exact clean worker HEAD")
        base = job["base"]
        span = f"{base}..{args.sha}"
        breaking = validate_commits(args.task, base, args.sha)
        names = git("log", "--format=", "--name-only", "--no-renames", "-z", span)
        extra = outside(job["paths"], names.split("\0")[:-1])
        require(not extra, f"Outside assignment: {extra}")
        require(git("diff", "--name-only", base, args.sha), "No changes to queue")
        inputs = normalize_paths(ROOT, args.inputs) if args.inputs else []
        job.update(sha=args.sha, passed=args.passed, inputs=inputs, environment=args.environment,
                   reviewed_issue=issue_inputs(task), breaking=breaking)
        self.save()
        return self.release(job)

    def resume(self, args):
        job = self.get(args.task)
        if "starting" in job:
            if "claiming" not in job:
                confirm_owner(current_board(), args.task, job)
            return self.finish_start(job)
        if "claiming" in job:
            return self.publish_claim(job)
        confirm_owner(current_board(), args.task, job)
        if "sha" in job and "slot" in job:
            return self.release(job)
        return job

    def rework(self, args):
        job = self.get(args.task)
        confirm_owner(current_board(), args.task, job)
        require("slot" not in job and tip(job["branch"]) == job["sha"], "Expected unchanged queued branch")
        require(not contains(tip("main"), job["sha"]), "Work already integrated")
        slot = next(self.free_slots(), None)
        require(slot, "No free checkout")
        self.invalidate(args.task)
        return self.start(job, slot, job["sha"])

    def inputs(self, tasks):
        require(len(set(tasks)) == len(tasks), "Duplicate task")
        require(git("branch", "--show-current") == "main", "Return to main before preparing or checking")
        board = current_board()
        require(not git("status", "--porcelain"), "Return to clean main before integration")
        queued = {}
        for task in tasks:
            job = self.get(task)
            current = confirm_owner(board, task, job)
            require("slot" not in job and tip(job["branch"]) == job["sha"],
                    f"{task} is not queued at its tested tip")
            require(job["reviewed_issue"] == issue_inputs(current),
                    f"GitHub issue for {task} changed. Rework and verify it before queueing again.")
            require(validate_commits(task, job["base"], job["sha"]) == job.get("breaking"),
                    f"Commit review changed for #{task}. Rework before integration.")
            queued[task] = job
        git("fetch", "--no-tags", "origin", "refs/heads/main:refs/remotes/origin/main")
        return {"main": tip("main"), "origin": git("rev-parse", "refs/remotes/origin/main"),
                "queued": queued}

    def integrate(self, inputs, resolved):
        head = inputs["main"]
        pending = [inputs["origin"]]
        for task, job in inputs["queued"].items():
            require(contains(head, job["base"]), f"{task} has a stale base")
            pending.append(job["sha"])
        if resolved:
            conflict = self.state.get("conflict")
            require(conflict and all(conflict[k] == v for k, v in inputs.items()),
                    "No matching conflict. Prepare again.")
            require(re.fullmatch("[0-9a-f]{40}|[0-9a-f]{64}", resolved)
                    and git("rev-list", "--parents", "-1", resolved).split() ==
                    [resolved, conflict["left"], conflict["right"]], "Expected the exact two merge parents")
            message = git("show", "-s", "--format=%B", resolved)
            reject_closing_references(message)
            require(not marks_breaking_change(message),
                    "Record breaking changes on the affected worker branch using rework, then prepare again.")
            head, pending = resolved, conflict["remaining"]
        for index, other in enumerate(pending):
            try:
                head = combine(head, other)
            except MergeConflict as error:
                self.state["conflict"] = dict(inputs, left=head, right=other, remaining=pending[index + 1:])
                self.save()
                raise ValueError(f"{error}\nResolve {head} with {other} on a separate branch. See tools/workflow.md.")
        self.state.pop("conflict", None)
        return head

    def prepare(self, args):
        from workflow_policy import overlaps

        inputs = self.inputs(args.tasks)
        prior = self.state.get("candidate")
        if not args.resolved and prior and all(prior[key] == value for key, value in inputs.items()) and (
                prior["environment"] == args.environment and tip(prior["branch"]) == prior["sha"]):
            return prior
        head = self.integrate(inputs, args.resolved)
        branch = f"codex/integrate-{head[:12]}"
        created = not git("branch", "--list", branch)
        if created:
            git("branch", branch, head)
        require(tip(branch) == head, "Candidate branch moved")
        checks = {}
        for task, job in inputs["queued"].items():
            changes = git("diff", "--no-renames", "--name-only", "-z", job["sha"], head).split("\0")[:-1]
            reusable = (not args.resolved and job["inputs"] and args.environment
                        and args.environment == job["environment"]
                        and not overlaps(job["inputs"] + job["paths"], changes))
            checks[task] = "confirm unchanged evidence" if reusable else "rerun"
        managed = created or bool(prior and prior["sha"] == head and prior["managed"])
        breaking = {task: job["breaking"] for task, job in inputs["queued"].items() if job["breaking"]}
        batch = dict(inputs, branch=branch, sha=head, managed=managed, checks=checks,
                     environment=args.environment, breaking=breaking)
        self.state["candidate"] = batch
        self.save()
        return batch

    def check(self, args):
        batch = self.state.get("candidate")
        require(batch and batch["sha"] == args.sha and tip(batch["branch"]) == args.sha,
                "No matching candidate")
        current = self.inputs(list(batch["queued"]))
        require(all(batch[key] == value for key, value in current.items()),
                "Candidate inputs changed. Prepare and review again.")
        required = {task for task, job in current["queued"].items() if job["breaking"]}
        require(set(args.reviewed_breaking) == required,
                "Use --reviewed-breaking for exactly the independently reviewed breaking issues: "
                + " ".join(sorted(required, key=int)))
        return {"unchanged": args.sha}

    def retirement_scratch(self, job):
        leaf = job["branch"].rsplit("/", 1)[-1]
        for slot in ("1", "2", "3"):
            checkout = self.checkout(slot)
            run = checkout / "verification" / "runs" / leaf
            scratch = run / DISPOSABLE_SCRATCH
            if job.get("runs") == str(run) and job.get("scratch") == str(scratch):
                break
        else:
            return [], [{"reason": "Missing or noncanonical worker scratch receipt"}]
        primary = self.common.parent
        primary_scratch = primary / "verification" / "runs" / f"issue-{job['issue']}" / DISPOSABLE_SCRATCH
        plans, skipped = [], []
        for path, repo in ((scratch, checkout), (primary_scratch, primary)):
            try:
                if (plan := inspect_scratch(path, repo, self.common)) is not None:
                    plans.append(plan)
            except (ValueError, OSError, RuntimeError) as error:
                skipped.append({"path": str(path), "reason": str(error)})
        return plans, skipped

    def retire(self, args):
        job = self.get(args.task)
        if args.dry_run:
            plans, skipped = self.retirement_scratch(job)
            return {"dry_run": True, "cleanup": scratch_report(plans, skipped, self.common, True)}
        require(git("branch", "--show-current") == "main", "Return to main before cleanup")
        board = current_board()
        require(args.task in board and board[args.task].number == job["issue"]
                and board[args.task].status == "Complete",
                "Record completion and review first")
        require("slot" not in job and contains(tip("main"), job["sha"]), "Commit has not reached main")
        require(not git("status", "--porcelain"), "Return to clean main before cleanup")
        ref = "refs/heads/" + job["branch"]
        active = git("worktree", "list", "--porcelain", "-z").split("\0")
        require(f"branch {ref}" not in active, "Branch is checked out")
        plans, skipped = self.retirement_scratch(job)
        if ref in git("for-each-ref", "--format=%(refname)", ref).splitlines():
            git("update-ref", "--no-deref", "-d", ref, job["sha"])
        batch = self.state.get("candidate")
        if batch and args.task in batch["queued"] and batch["managed"] and contains(tip("main"), batch["sha"]):
            candidate = "refs/heads/codex/integrate-" + batch["sha"][:12]
            if (f"branch {candidate}" not in active
                    and git("for-each-ref", "--format=%(objectname)", candidate) == batch["sha"]):
                git("update-ref", "--no-deref", "-d", candidate, batch["sha"])
        self.invalidate(args.task)
        del self.jobs[args.task]
        self.save()
        return {"retired": job["branch"], "cleanup": scratch_report(plans, skipped, self.common, False)}


def confirm_owner(board, task, job):
    require(task in board and board[task].number == job["issue"]
            and board[task].status == "In progress" and board[task].owner == job["branch"]
            and not board[task].assignees,
            f"Check the claim for {task} against {job['branch']}")
    return board[task]


def combine(left, right):
    if contains(left, right):
        return left
    if contains(right, left):
        return right
    tree = git("merge-tree", "--write-tree", left, right)
    return git("-c", "user.name=Codex", "-c", "user.email=codex@localhost",
               "commit-tree", tree, "-p", left, "-p", right,
               "-m", f"Integrate {right[:12]} for verification")


def arguments():
    parser = argparse.ArgumentParser(description="Manage local mrknlib assignments and review candidates.")
    commands = parser.add_subparsers(dest="action", required=True)
    commands.add_parser("status")
    commands.add_parser("show").add_argument("task", type=parse_issue_number, metavar="ISSUE")
    update = commands.add_parser("update")
    update.add_argument("task", type=parse_issue_number, metavar="ISSUE")
    update.add_argument("--body", required=True, type=Path)
    update.add_argument("--expected", required=True)
    update.add_argument("--status", choices=("Ready", "In progress", "Needs human input", "Complete"))
    dispatch = commands.add_parser("dispatch")
    dispatch.add_argument("scopes", type=Path, help="JSON file mapping GitHub issue numbers to paths")
    dispatch.add_argument("--limit", type=int, choices=(1, 2, 3), default=3)
    for command in ("resume", "rework"):
        commands.add_parser(command).add_argument("task", type=parse_issue_number, metavar="ISSUE")
    retire = commands.add_parser("retire")
    retire.add_argument("task", type=parse_issue_number, metavar="ISSUE")
    retire.add_argument("--dry-run", action="store_true", help="Preview eligible scratch without changing state")
    queue = commands.add_parser("queue")
    queue.add_argument("task", type=parse_issue_number, metavar="ISSUE")
    queue.add_argument("sha")
    queue.add_argument("--passed", required=True)
    queue.add_argument("--inputs", nargs="+")
    queue.add_argument("--environment")
    prepare = commands.add_parser("prepare")
    prepare.add_argument("tasks", nargs="+", type=parse_issue_number, metavar="ISSUE")
    prepare.add_argument("--environment")
    prepare.add_argument("--resolved")
    check = commands.add_parser("check")
    check.add_argument("sha")
    check.add_argument("--reviewed-breaking", nargs="+", type=parse_issue_number, metavar="ISSUE", default=[])
    lint = commands.add_parser("lint", help="Check all commits in a local worker range")
    lint.add_argument("issue", type=parse_issue_number)
    notes = commands.add_parser("notes", help="Draft categorized Markdown from local history")
    for command in (lint, notes):
        command.add_argument("base")
        command.add_argument("head", nargs="?", default="HEAD")
    return parser.parse_args()


def main():
    args = arguments()
    require(ROOT.resolve() == Path(git("rev-parse", "--show-toplevel")).resolve(),
            "Run at the repository root")
    if args.action in ("lint", "notes"):
        base, head = resolve_commit(args.base), resolve_commit(args.head)
        if args.action == "lint":
            result = {"issue": args.issue, "base": base, "head": head,
                      "breaking": validate_commits(args.issue, base, head)}
        else:
            result = release_notes(base, head)
        print(json.dumps(result, indent=2))
        return
    directory = common_dir(ROOT) / "mrknlib-workflow"
    require(directory.parent.parent == ROOT.resolve() or args.action in ("show", "status"),
            "Run coordinator commands from the primary checkout")
    if args.action == "retire" and args.dry_run:
        print(json.dumps(Workflow(directory).retire(args), indent=2))
        return
    directory.mkdir(exist_ok=True)
    with exclusive(directory):
        workflow = Workflow(directory)
        if args.action == "show":
            result = show_task(ROOT, args.task)
        elif args.action == "update":
            result = edit_task(ROOT, args)
        elif args.action == "status":
            result = workflow.state
        else:
            result = getattr(workflow, args.action)(args)
        print(json.dumps(result, indent=2))


if __name__ == "__main__":
    try:
        main()
    except (ValueError, OSError) as error:
        sys.exit(str(error))
