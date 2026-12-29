import argparse
import re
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
VERTICES = "TRACE vertex_buffers"
INDICES = "TRACE index_buffer"
DRAW = "TRACE indexed"
UPLOAD_BUFFER = CULLED, "TRACE select", "TRACE select", VERTICES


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


def replace(pattern, value, *path):
    def edit(log):
        index = locate(log, path)
        log[index], count = re.subn(rf"({pattern})\S+", rf"\g<1>{value}", log[index], count=1)
        if not count:
            raise SystemExit(f"FAIL {log[index]!r} does not match {pattern!r}")
    return edit


def rewrite_indices(order, *path):
    def edit(log):
        index = locate(log, path)
        log.insert(index + 1, re.sub(r"\[.*\]", order, log[index]))
    return edit


def combine(*edits):
    def edit(log):
        for change in edits:
            change(log)
    return edit


def extra_submission(log):
    index = locate(log, (LAST, "TRACE signal", "TRACE complete"))
    fence = int(log[index].split()[-1])
    log[index + 1:index + 1] = [f"TRACE reset {fence}/{fence}", "TRACE begin extra 0 null", "TRACE close extra 0", "TRACE execute extra",
                                f"TRACE signal {fence + 1}", f"TRACE complete {fence + 1}"]
    log[locate(log, (RESTART, SHUTDOWN))] = f"{SHUTDOWN} {fence + 1}/{fence + 1}, device references 0"


def remove_bindings(log):
    log[:] = [line for line in log if not line.startswith((VERTICES, INDICES))]


def bind_address(call, slot, source):
    def edit(log):
        address = log[locate(log, source)].split()[-1]
        replace(rf"{call} \S+ {slot}", address, RESIZED, call)(log)
    return edit


def bind_more(log):
    index = locate(log, (CULLED, VERTICES))
    vertices, indices = log[index:index + 2]
    *_, commands, _, mesh = vertices.split()
    upload = log[locate(log, UPLOAD_BUFFER)].split()[-1]
    bind = f"{VERTICES} {commands}"
    log[index:index + 2] = [f"{bind} 0 {upload}", indices, vertices, f"{bind} 0 {mesh} {upload}", f"{bind} 7 {upload} 0"]


def rename_command_list(log):
    lines = slice(locate(log, (RESIZED,)), locate(log, (LAST,)))
    commands = log[locate(log, (RESIZED, "TRACE begin"))].split()[2]
    log[lines] = [line.replace(commands, "renamed") for line in log[lines]]


def release_of(log, word, *path):
    return RESTART, f"TRACE release {log[locate(log, path)].split()[word]} "


def release_mesh(log):
    move(release_of(log, 4, "TRACE mesh_copy"), (LAST, "TRACE reset"))(log)


def release_pipeline(log):
    move(release_of(log, 3, LAST, "TRACE select"), (LAST, "TRACE execute"))(log)


def leak_pipeline(log):
    log.pop(locate(log, release_of(log, 3, LAST, "TRACE select")))


def rewrite(line, *path):
    def edit(log):
        log[locate(log, path)] = line
    return edit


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
    ("trace", "repeated, reordered, joined and ignored bindings", bind_more),
    ("trace", "draw reuses the bindings of the previous draw",
     combine(drop(CULLED, VERTICES, VERTICES), drop(CULLED, INDICES, INDICES))),
    ("trace", "frame recorded on another command list", rename_command_list),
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
NO_LIST = "work was recorded outside an open command list"
NOT_CLOSED = "has no closed recording"
STARTS_LATE = "an indexed draw starts past its first index, vertex or instance"
BROKEN_DRAWS = [
    ("mesh copy on a different list", replace("TRACE mesh_copy ", "other", "TRACE mesh_copy"), "mesh copy on the wrong command list"),
    ("repeated mesh copy", repeat("TRACE mesh_copy"), "repeated mesh copy"),
    ("missing mesh copy", drop("TRACE mesh_copy"), "draw before the staged mesh was copied"),
    ("mesh copy without indices", replace(r"TRACE mesh_copy(?: \S+){5} ", 80, "TRACE mesh_copy"), "incomplete mesh transfer"),
    ("every mesh binding removed", remove_bindings, "a draw has no vertex buffer at slot 0"),
    ("no vertex buffer", drop(RESIZED, VERTICES), "a draw has no vertex buffer at slot 0"),
    ("no index buffer", drop(RESIZED, INDICES), "an indexed draw has no index buffer"),
    ("vertices bound at a slot the pipeline ignores", replace(rf"{VERTICES} \S+ ", 7, RESIZED, VERTICES),
     "a draw has no vertex buffer at slot 0"),
    ("vertices from the upload buffer", bind_address(VERTICES, "0 ", UPLOAD_BUFFER), "but vertices from resource"),
    ("triangles from the mesh", drop(*UPLOAD_BUFFER), "a draw without indices reads the mesh"),
    ("indices from the upload buffer", bind_address(INDICES, "", UPLOAD_BUFFER), "which holds none"),
    ("indices from the vertex data", bind_address(INDICES, "", (RESIZED, VERTICES)), "starts at byte 0, its data at 80"),
    ("mesh released before its draw", release_mesh, "which no live buffer holds"),
    ("pipelines never created", combine(*[drop(REFERENCE, "TRACE pipeline")] * 3), "was used outside its lifetime"),
    ("pipeline destroyed before its submission", release_pipeline, "released PIPELINE before its last use completed"),
    ("pipeline never destroyed", leak_pipeline, "shutdown left ['PIPELINE']"),
    ("draw that skips its first index", replace(rf"{DRAW}(?: \S+){{3}} ", 1, RESIZED, DRAW), STARTS_LATE),
    ("draw that skips its first vertex", replace(rf"{DRAW}(?: \S+){{4}} ", 1, RESIZED, DRAW), STARTS_LATE),
    ("draw that starts at its second copy", replace(rf"{DRAW}(?: \S+){{5}} ", 1, RESIZED, DRAW), STARTS_LATE),
    ("vertices bound on another command list", replace(f"{VERTICES} ", "other", RESIZED, VERTICES), NO_LIST),
    ("indices bound on another command list", replace(f"{INDICES} ", "other", RESIZED, INDICES), NO_LIST),
    ("draw recorded on another command list", replace(f"{DRAW} ", "other", RESIZED, DRAW), NO_LIST),
    ("vertices bound before the command list opens", move((RESIZED, VERTICES), (RESIZED, "TRACE begin")), NO_LIST),
    ("command list closed before its draw", move((RESIZED, "TRACE close"), (RESIZED, DRAW)), NO_LIST),
    ("command list that fails to open", replace(r"TRACE begin \S+ ", -1, RESIZED, "TRACE begin"), "returned -1"),
    ("command list that fails to close", replace(r"TRACE close \S+ ", -1, RESIZED, "TRACE close"), "returned -1"),
    ("command list never closed", drop(RESIZED, "TRACE close"), NOT_CLOSED),
    ("command list opened again before its execution",
     combine(repeat(RESIZED, "TRACE begin"), move((RESIZED, "TRACE begin"), (RESIZED, "TRACE execute"))),
     "commands reset before their execution"),
    ("another command list executed", replace("TRACE execute ", "other", RESIZED, "TRACE execute"), NOT_CLOSED),
    ("execution of no command list", rewrite("TRACE execute", RESIZED, "TRACE execute"), "an execution has no command list"),
    ("index data overwritten with zeros", rewrite_indices("[0, 0, 0, 0, 0, 0]", "TRACE staged"), "without three different vertices"),
    ("index data shorter than the draw", rewrite_indices("[0, 1, 2]", "TRACE staged"), "incomplete mesh transfer"),
    ("index data that is not a number", rewrite_indices("[0, 1, two]", "TRACE staged"), "cannot read 'TRACE staged"),
    ("binding without a slot", rewrite(VERTICES, RESIZED, VERTICES), f"cannot read '{VERTICES}'"),
    ("draw without a count", rewrite(DRAW, RESIZED, DRAW), f"cannot read '{DRAW}'"),
    ("event cut short", rewrite("TRACE", RESIZED, "TRACE select"), "cannot read 'TRACE'"),
    ("event the check does not know", rewrite("TRACE bundle", RESIZED, "TRACE select"), "cannot read 'TRACE bundle'"),
]


def main(run):
    logs = {probe: read_log(run / f"{probe}-d3d12/fixture.log").split("\n") for probe in PROBES}
    broken = [(probe, name, edit, "") for probe, name, edit in INVALID] + [("trace", *case) for case in BROKEN_DRAWS]
    cases = [(probe, probe, name, edit, None) for probe, name, edit in VALID]
    cases += [(probe, probe, f"{name} ({history})", combine(prepare, edit), reason)
              for probe, name, edit, reason in broken for owner, history, prepare in VALID if owner == probe]
    cases += [(probe, source, f"{source} log", combine(), "") for probe, source in permutations(PROBES, 2)]
    wrong = 0
    with tempfile.TemporaryDirectory() as folder:
        path = Path(folder) / "fixture.log"
        for probe, source, name, edit, reason in cases:
            log = logs[source].copy()
            edit(log)
            path.write_text("\n".join(log), encoding="utf-8", newline="\n")
            result = subprocess.run([sys.executable, "-B", CHECKER, "check", probe, path], capture_output=True, text=True)
            verdict = (result.stdout + result.stderr).strip().splitlines()[-1]
            valid = reason is None
            correct = (result.returncode == 0) == valid and verdict.startswith("PASS " if valid else "FAIL ") and (valid or reason in verdict)
            wrong += not correct
            print(f"{'ok   ' if correct else 'WRONG'} {probe:8} {name:100} {verdict}")
    if wrong:
        raise SystemExit(f"FAIL the checker misjudged {wrong} of {len(cases)} logs")
    print(f"PASS the checker judged {len(cases)} logs correctly")


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description="Edit real solid mesh traces and verify the checker's verdicts.")
    parser.add_argument("run", type=Path, help="folder with a PROBE-d3d12/fixture.log for each probe")
    main(parser.parse_args().run)
