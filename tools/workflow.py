import argparse
from contextlib import contextmanager
from hashlib import sha256
import json
import os
from pathlib import Path
import re
import subprocess
import sys
from uuid import uuid4

sys.path.insert(0, str(Path(__file__).resolve().parents[1] / "verification"))
from workflow_policy import load_board, normalize_paths, ordered_ready, outside, overlaps
from github_issues import claim, edit_task, issue_inputs, show_task


ROOT = Path.cwd()
ISSUE_NUMBER = re.compile(r"[1-9][0-9]*")
ISSUE_NUMBER_MESSAGE = "Use a positive GitHub issue number without a prefix or leading zero"


class MergeConflict(ValueError):
    pass


def require(condition, message):
    if not condition:
        raise ValueError(message)


def parse_issue_number(value):
    if not ISSUE_NUMBER.fullmatch(value):
        raise argparse.ArgumentTypeError(ISSUE_NUMBER_MESSAGE)
    return value


def valid_assignments(jobs):
    return isinstance(jobs, dict) and all(
        ISSUE_NUMBER.fullmatch(issue) and isinstance(job, dict)
        and job.get("task") == issue and type(job.get("issue")) is int and str(job["issue"]) == issue
        and isinstance(job.get("branch"), str) and re.fullmatch(rf"codex/issue-{issue}-[0-9a-f]{{8}}", job["branch"])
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


class Workflow:
    def __init__(self, directory):
        self.file = directory / "queue.json"
        self.state = {"jobs": {}, "parked": {}}
        if self.file.exists():
            self.state = json.loads(self.file.read_text(encoding="utf-8"))
            message = ("Legacy or invalid workflow queue. Reconcile saved assignments and branch claims "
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
        job.update(slot=slot, checkout=str(path), starting=revision,
                   build=str(path / "build" / run), runs=str(path / "verification/runs" / run))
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
        for key in ("starting", "sha", "passed", "inputs", "environment", "reviewed_issue"):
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
        scopes = json.loads(args.scopes.read_text(encoding="utf-8-sig"))
        require(isinstance(scopes, dict) and scopes, "Supply an explicit issue-to-paths object")
        require(all(ISSUE_NUMBER.fullmatch(issue) for issue in scopes), ISSUE_NUMBER_MESSAGE)
        board = load_board(ROOT)
        ready = ordered_ready(board, list(scopes))
        paths = {t: normalize_paths(ROOT, entries) for t, entries in scopes.items()}
        slots = self.free_slots()
        assigned = {}
        for task in ready:
            if task in self.jobs or any(overlaps(paths[task], j["paths"]) for j in self.jobs.values()):
                continue
            if len(assigned) == args.limit or not (slot := next(slots, None)):
                break
            job = {"base": tip("main"), "branch": f"codex/issue-{task}-{uuid4().hex[:8]}",
                   "paths": paths[task], "task": task, "issue": board[task].number,
                   "claiming": issue_inputs(board[task])}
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
        job = self.get(args.task)
        require("slot" in job and "starting" not in job and "sha" not in job, "Not an active assignment")
        task = confirm_owner(load_board(ROOT), args.task, job)
        require(args.passed.strip(), "Record the passed checks and observations")
        require(self.inspect_slot(Path(job["checkout"])) == (job["branch"], args.sha)
                and tip(job["branch"]) == args.sha, "Report the exact clean worker HEAD")
        base = job["base"]
        span = f"{base}..{args.sha}"
        require(contains(args.sha, base) and not git("rev-list", "--merges", span),
                "Expected linear work based on the assigned commit")
        names = git("log", "--format=", "--name-only", "--no-renames", "-z", span)
        extra = outside(job["paths"], names.split("\0")[:-1])
        require(not extra, f"Outside assignment: {extra}")
        require(git("diff", "--name-only", base, args.sha), "No changes to queue")
        inputs = normalize_paths(ROOT, args.inputs) if args.inputs else []
        job.update(sha=args.sha, passed=args.passed, inputs=inputs, environment=args.environment,
                   reviewed_issue=issue_inputs(task))
        self.save()
        return self.release(job)

    def resume(self, args):
        job = self.get(args.task)
        if "starting" in job:
            if "claiming" not in job:
                confirm_owner(load_board(ROOT), args.task, job)
            return self.finish_start(job)
        if "claiming" in job:
            return self.publish_claim(job)
        confirm_owner(load_board(ROOT), args.task, job)
        if "sha" in job and "slot" in job:
            return self.release(job)
        return job

    def rework(self, args):
        job = self.get(args.task)
        confirm_owner(load_board(ROOT), args.task, job)
        require("slot" not in job and tip(job["branch"]) == job["sha"], "Expected unchanged queued branch")
        require(not contains(tip("main"), job["sha"]), "Work already integrated")
        slot = next(self.free_slots(), None)
        require(slot, "No free checkout")
        self.invalidate(args.task)
        return self.start(job, slot, job["sha"])

    def inputs(self, tasks):
        require(len(set(tasks)) == len(tasks), "Duplicate task")
        require(git("branch", "--show-current") == "main", "Return to main before preparing or checking")
        board = load_board(ROOT)
        require(not git("status", "--porcelain"), "Return to clean main before integration")
        queued = {}
        for task in tasks:
            job = self.get(task)
            current = confirm_owner(board, task, job)
            require("slot" not in job and tip(job["branch"]) == job["sha"],
                    f"{task} is not queued at its tested tip")
            require(job["reviewed_issue"] == issue_inputs(current),
                    f"GitHub issue for {task} changed. Rework and verify it before queueing again.")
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
        batch = dict(inputs, branch=branch, sha=head, managed=managed, checks=checks, environment=args.environment)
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
        return {"unchanged": args.sha}

    def retire(self, args):
        job = self.get(args.task)
        require(git("branch", "--show-current") == "main", "Return to main before cleanup")
        board = load_board(ROOT)
        require(args.task in board and board[args.task].number == job["issue"]
                and board[args.task].status == "Complete",
                "Record completion and review first")
        require("slot" not in job and contains(tip("main"), job["sha"]), "Commit has not reached main")
        require(not git("status", "--porcelain"), "Return to clean main before cleanup")
        ref = "refs/heads/" + job["branch"]
        active = git("worktree", "list", "--porcelain", "-z").split("\0")
        require(f"branch {ref}" not in active, "Branch is checked out")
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
        return {"retired": job["branch"]}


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
    for command in ("resume", "rework", "retire"):
        commands.add_parser(command).add_argument("task", type=parse_issue_number, metavar="ISSUE")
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
    commands.add_parser("check").add_argument("sha")
    return parser.parse_args()


def main():
    args = arguments()
    require(ROOT.resolve() == Path(git("rev-parse", "--show-toplevel")).resolve(),
            "Run at the repository root")
    directory = common_dir(ROOT) / "mrknlib-workflow"
    require(directory.parent.parent == ROOT.resolve() or args.action in ("show", "status"),
            "Run coordinator commands from the primary checkout")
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
