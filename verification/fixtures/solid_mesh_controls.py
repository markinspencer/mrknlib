import argparse
import subprocess
import sys
import tempfile
from itertools import permutations
from pathlib import Path

from solid_mesh import CANCEL, PROBES, read_log

CHECKER = Path(__file__).with_name("solid_mesh.py")
CANCELED = "END cancel"
REFERENCE = "BEGIN explicit reference"
SOLID = "BEGIN solid scene culled false"
CULLED = "BEGIN solid scene culled true"
RESIZED = "BEGIN resized frame 0"
LAST = "BEGIN resized frame 1"
RESTART = "BEGIN restart"
RESTARTED = "BEGIN restarted frame"
FAILURE = "BEGIN failed presentation"
FAILED = "END failed presentation"
RETRY = "BEGIN retry"
UPLOADED = "TRACE upload", "TRACE complete", "TRACE release"
REJECTED = "TRACE signal rejected"
SHUTDOWN = "Direct3D 12 shutdown fence"
DIAGNOSTIC = "Rejected "
NEXT_LINE = ""


def locate(log, path):
    index = -1
    for text in path:
        index = next(i for i in range(index + 1, len(log)) if log[i].startswith(text))
    return index


def drop(*path):
    return lambda log: log.pop(locate(log, path))


def repeat(*path):
    def edit(log):
        index = locate(log, path)
        log.insert(index, log[index])
    return edit


def move_lines(first, last, before):
    def edit(log):
        start, end = locate(log, first), locate(log, last) + 1
        lines = log[start:end]
        del log[start:end]
        index = locate(log, before)
        log[index:index] = lines
    return edit


def move(path, before):
    return move_lines(path, path, before)


def combine(*edits):
    def edit(log):
        for change in edits:
            change(log)
    return edit


def extra_submission(log):
    index = locate(log, (LAST, "TRACE signal", "TRACE complete"))
    fence = int(log[index].split()[-1])
    log[index + 1:index + 1] = [f"TRACE reset {fence}/{fence}", "TRACE execute",
                                f"TRACE signal {fence + 1}", f"TRACE complete {fence + 1}"]
    log[locate(log, (RESTART, SHUTDOWN))] = f"{SHUTDOWN} {fence + 1}/{fence + 1}, device references 0"


def retire_reference(*before):
    submitted = REFERENCE, "TRACE signal"
    return move_lines((*submitted, ("TRACE wait", "TRACE complete")), (*submitted, "TRACE complete", "TRACE release"), before)


def early_upload(*before):
    return combine(retire_reference(CANCEL), move_lines((SOLID, "TRACE create"), (SOLID, *UPLOADED), before))


def late_marker(late_work):
    return combine(late_work, move((FAILED,), (DIAGNOSTIC, DIAGNOSTIC, NEXT_LINE)))


EARLY_RETIREMENT = retire_reference(CANCEL, NEXT_LINE)
EARLY_SIGNAL = move((CULLED, "TRACE signal"), (CULLED, "TRACE present"))
VALID = [(probe, "untouched log", combine()) for probe in PROBES] + [
    ("trace", "earlier frame retires during the canceled frame", EARLY_RETIREMENT),
    ("trace", "fence signal precedes its presentation", EARLY_SIGNAL),
    ("trace", "early retirement and early fence signal", combine(EARLY_RETIREMENT, EARLY_SIGNAL)),
    ("deferred", "recovery as soon as the failed call returns",
     move_lines((FAILED, "TRACE signal"), (SHUTDOWN,), (FAILED, NEXT_LINE))),
]
INVALID = [
    ("trace", "frame without its execution", drop(CULLED, "TRACE execute")),
    ("trace", "execution moved to another frame", move((CULLED, "TRACE execute"), (RESIZED, "TRACE execute"))),
    ("trace", "execution after its presentation", move((CULLED, "TRACE present"), (CULLED, "TRACE execute"))),
    ("trace", "execution before its draws", move((CULLED, "TRACE execute"), (CULLED, "TRACE indexed"))),
    ("trace", "execution without work", extra_submission),
    ("trace", "frame without its presentation", drop(CULLED, "TRACE present")),
    ("trace", "presentation moved to another frame", move((CULLED, "TRACE present"), (RESIZED, "TRACE signal"))),
    ("trace", "frame without a fence signal", drop(CULLED, "TRACE signal")),
    ("trace", "frame incomplete at shutdown", drop(LAST, "TRACE signal", "TRACE complete")),
    ("trace", "private copy recorded twice", repeat(SOLID, "TRACE upload")),
    ("trace", "private copy replaces another copy", combine(repeat(SOLID, "TRACE upload"), drop(CULLED, "TRACE upload"))),
    ("trace", "restarted private copy recorded twice", repeat(RESTARTED, "TRACE upload")),
    ("trace", "private upload before the canceled frame", early_upload(CANCEL)),
    ("trace", "private upload at the start of the canceled frame", early_upload(CANCEL, NEXT_LINE)),
    ("trace", "private upload at the end of the canceled frame", early_upload(CANCELED)),
    ("trace", "private upload after the canceled frame", early_upload(CANCELED, NEXT_LINE)),
    ("trace", "fence signal during the canceled frame", move((REFERENCE, "TRACE signal"), (CANCEL, NEXT_LINE))),
    ("trace", "restarted private upload before its frame",
     move_lines((RESTARTED, NEXT_LINE), (RESTARTED, *UPLOADED), (RESTARTED,))),
    ("trace", "private upload without a wait", drop(SOLID, "TRACE wait 2/3")),
    ("trace", "cancellation without a beginning", drop(CANCEL)),
    ("trace", "cancellation without an end", drop(CANCELED)),
    ("trace", "cancellation without markers", combine(drop(CANCEL), drop(CANCELED))),
    ("signal", "missing rejection", drop(REJECTED)),
    ("signal", "extra rejection", repeat(REJECTED)),
    ("signal", "rejection before its submission", move((REJECTED,), (FAILURE, "TRACE execute"))),
    ("signal", "rejection moved to the retry frame", move((REJECTED,), (RETRY, "TRACE signal"))),
    ("signal", "missing retry", drop(FAILURE, "TRACE signal 1")),
    ("signal", "retry after the failed presentation", move((FAILURE, "TRACE signal 1"), (FAILED, NEXT_LINE))),
    ("signal", "recovery after the failed presentation",
     move_lines((REJECTED, NEXT_LINE), (SHUTDOWN,), (FAILED, NEXT_LINE))),
    ("signal", "retirement after the failed presentation",
     move_lines((REJECTED, "TRACE signal", NEXT_LINE), (SHUTDOWN,), (FAILED, NEXT_LINE))),
    ("signal", "late recovery before a late marker",
     late_marker(move_lines((REJECTED, NEXT_LINE), (SHUTDOWN,), (DIAGNOSTIC, NEXT_LINE)))),
    ("deferred", "missing rejection", drop(REJECTED)),
    ("deferred", "extra rejection", repeat(REJECTED)),
    ("deferred", "rejection after the failed presentation", move((REJECTED, REJECTED), (FAILED, NEXT_LINE))),
    ("deferred", "missing retry", drop(FAILED, "TRACE signal 1")),
    ("deferred", "retry during the failed presentation", move((FAILED, "TRACE signal 1"), (FAILED,))),
    ("deferred", "recovery during the failed presentation",
     move_lines((FAILED, "TRACE signal"), (SHUTDOWN,), (FAILED,))),
    ("deferred", "late rejection before a late marker",
     late_marker(move((REJECTED, REJECTED), (DIAGNOSTIC, NEXT_LINE)))),
    ("upload", "failed presentation without markers", combine(drop(FAILURE), drop(FAILED))),
    ("upload", "shutdown after the failed presentation",
     move_lines((FAILURE, *UPLOADED, NEXT_LINE), (SHUTDOWN,), (FAILED, NEXT_LINE))),
    ("upload", "retirement after the failed presentation",
     move_lines((FAILURE, "TRACE signal", NEXT_LINE), (SHUTDOWN,), (FAILED, NEXT_LINE))),
    ("upload", "late retirement before a late marker",
     late_marker(move_lines((FAILURE, "TRACE signal", NEXT_LINE), (SHUTDOWN,), (DIAGNOSTIC, NEXT_LINE)))),
    ("upload", "retry upload before its frame", move_lines((RETRY, NEXT_LINE), (RETRY, *UPLOADED), (RETRY,))),
    ("missing", "failed presentation without markers", combine(drop(FAILURE), drop(FAILED))),
    ("missing", "upload after the failed presentation",
     move_lines((FAILURE, NEXT_LINE), (FAILURE, *UPLOADED), (FAILED, NEXT_LINE))),
]


def main(run):
    logs = {probe: read_log(run / f"{probe}-d3d12/fixture.log").split("\n") for probe in PROBES}
    cases = [(probe, probe, name, edit, True) for probe, name, edit in VALID]
    cases += [(probe, probe, f"{name} ({history})", combine(prepare, edit), False)
              for probe, name, edit in INVALID for owner, history, prepare in VALID if owner == probe]
    cases += [(probe, source, f"{source} log", combine(), False) for probe, source in permutations(PROBES, 2)]
    wrong = 0
    with tempfile.TemporaryDirectory() as folder:
        path = Path(folder) / "fixture.log"
        for probe, source, name, edit, valid in cases:
            log = logs[source].copy()
            edit(log)
            path.write_text("\n".join(log), encoding="utf-8", newline="\n")
            result = subprocess.run([sys.executable, "-B", CHECKER, "check", probe, path], capture_output=True, text=True)
            verdict = (result.stdout + result.stderr).strip().splitlines()[-1]
            correct = verdict.startswith("PASS " if valid else "FAIL ") and (result.returncode == 0) == valid
            wrong += not correct
            print(f"{'ok   ' if correct else 'WRONG'} {probe:8} {name:100} {verdict}")
    if wrong:
        raise SystemExit(f"FAIL the checker misjudged {wrong} of {len(cases)} logs")
    print(f"PASS the checker judged {len(cases)} logs correctly")


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description="Edit real solid mesh traces and verify the checker's verdicts.")
    parser.add_argument("run", type=Path, help="folder with a PROBE-d3d12/fixture.log for each probe")
    main(parser.parse_args().run)
