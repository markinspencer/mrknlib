from array import array
from bisect import bisect_left, bisect_right
from contextlib import contextmanager, nullcontext, suppress
from fractions import Fraction
from hashlib import sha256
from itertools import pairwise
import json
from pathlib import Path
from queue import Empty, Queue
import subprocess
import sys
import threading

from .evidence import receipt_times, require


HELPER = Path(__file__).with_name("redraw_window.py")
RECORD, TICKS, ERRORS = "redraw.json", "redraw.ticks", "redraw.log"
ANSWER_SECONDS = 15
NEW_PROCESS_GROUP = 0x200


class Redraw:
    def __init__(self, root, plan):
        self.root = root
        self.record = {"run_id": plan["run_id"], "helper_sha256": sha256(HELPER.read_bytes()).hexdigest(), "python": sys.version,
                       "ready": None, "launches": [], "stopped": None, "error": None}
        self.answers = Queue()
        with (root / ERRORS).open("wb") as errors:
            self.process = subprocess.Popen([sys.executable, "-I", "-B", str(HELPER), str(root / TICKS)], stdin=subprocess.PIPE,
                                            stdout=subprocess.PIPE, stderr=errors, text=True, encoding="utf-8",
                                            creationflags=NEW_PROCESS_GROUP)
        threading.Thread(target=self.listen, daemon=True).start()

    def listen(self):
        for line in self.process.stdout:
            self.answers.put(json.loads(line))
        self.answers.put({"event": "failed", "reason": "the process ended"})

    def tell(self, **command):
        with suppress(OSError):
            self.process.stdin.write(json.dumps(command) + "\n")
            self.process.stdin.flush()

    def fail(self, reason):
        self.record["error"] = self.record["error"] or reason
        raise ValueError(f"redraw helper: {reason}")

    def answer(self, event):
        try:
            answer = self.answers.get(timeout=ANSWER_SECONDS)
        except Empty:
            self.fail(f"no answer within {ANSWER_SECONDS} seconds")
        if answer.pop("event") != event:
            self.fail(answer.get("reason", f"unexpected answer in place of {event}"))
        return answer

    @contextmanager
    def follow(self, launch, process):
        self.tell(command="follow", process=process)
        yield
        self.tell(command="release")
        self.record["launches"].append({"log": launch.log, **self.answer("released")})

    def check(self, launch, receipt, measurement):
        entry = self.record["launches"][-1]
        with (self.root / TICKS).open("rb") as file:
            file.seek(-8 * entry["ticks"], 2)
            ticks = array("q", file.read())
        try:
            check_launch(self.record["ready"], entry, ticks, launch, receipt, measurement)
        except ValueError as error:
            self.record["error"] = str(error)
            raise

    def stop(self):
        self.tell(command="stop")
        self.record["stopped"] = self.answer("stopped")
        self.process.wait(ANSWER_SECONDS)

    def end(self):
        if not self.record["stopped"] and self.process.poll() is None:
            with suppress(ValueError, subprocess.TimeoutExpired):
                self.stop()
        if self.process.poll() is None:
            self.process.kill()
            self.process.wait()
        with suppress(OSError):
            self.process.stdin.close()
        (self.root / RECORD).write_text(json.dumps(self.record, indent=2) + "\n", encoding="utf-8")


@contextmanager
def redrawing(root, plan):
    desktop = Redraw(root, plan)
    try:
        desktop.record["ready"] = desktop.answer("ready")
        yield desktop
        desktop.stop()
    finally:
        desktop.end()


def followed(desktop, launch, process):
    return desktop.follow(launch, process.pid) if desktop and launch.mode == "normal" else nullcontext()


def increasing(ticks):
    return all(earlier < later for earlier, later in pairwise(ticks))


def apart(first, second):
    return first[2] <= second[0] or second[2] <= first[0] or first[3] <= second[1] or second[3] <= first[1]


def check_steps(ticks, first, last, refreshes_per_tick):
    before, after = bisect_right(ticks, first) - 1, bisect_left(ticks, last)
    require(before >= 0 and after < len(ticks), "the desktop was not redrawn from before the first measured frame until after the last one")
    steps = [refreshes_per_tick * (later - earlier) for earlier, later in pairwise(ticks[before:after + 1])]
    require(max(steps) <= Fraction(9, 2), f"the desktop was not redrawn for {float(max(steps)):.1f} refreshes")
    missed = max(sum(round(step) - 1 for step in steps if step > Fraction(3, 2)), round(sum(steps)) - len(steps))
    require(missed <= max(3, len(steps) // 100), f"the desktop missed {missed} redraws beside {len(steps)} made")


def check_launch(ready, entry, ticks, launch, receipt, measurement):
    try:
        require(entry["log"] == launch.log and entry["process"] == receipt["pid"], "the redraw helper followed another launch")
        started, finished = receipt_times(receipt)
        require(len(ticks) == entry["ticks"] and increasing((started, *ticks, finished)),
                "redraws are missing, out of order or outside this launch")
        numerator, denominator = map(int, measurement.device[6].split("/"))
        require(abs(Fraction(numerator, denominator) - ready["display"]["refresh_hz"]) < 1,
                "the redraw helper and the benchmark report different refresh rates")
        rows = [row for case in measurement.cases.values() for row in case.rows]
        check_steps([tick * measurement.frequency // 10**9 for tick in ticks], rows[0]["started"], rows[-1]["finished"],
                    Fraction(numerator, denominator * measurement.frequency))
        require(apart(entry["benchmark_window"], ready["rectangle"]), "the benchmark window covered the redrawn rectangle")
    except ValueError as error:
        raise ValueError(f"{launch.log}: {error}") from error


def read_record(root, plan):
    require((root / RECORD).is_file(), f"missing redraw record {RECORD}. Nothing shows that the desktop was redrawn during the normal launches")
    record = json.loads((root / RECORD).read_text(encoding="utf-8"))
    require(record["run_id"] == plan["run_id"], "the redraw record belongs to another run")
    require(record["error"] is None, f"redraw helper: {record['error']}")
    require(record["ready"] and record["stopped"], "the redraw helper did not start and stop in order")
    return record


def check_record(root, plan, receipts, runs):
    record = read_record(root, plan)
    data = (root / TICKS).read_bytes()
    require(sha256(data).hexdigest() == record["stopped"]["sha256"], "changed or incomplete redraw ticks")
    ticks, entries, position = array("q", data), record["launches"], 0
    normal = [(launch, receipt, runs[launch]) for launch, receipt in zip(runs, receipts, strict=True) if launch.mode == "normal"]
    require(len(entries) == len(normal) and sum(entry["ticks"] for entry in entries) == len(ticks) == record["stopped"]["ticks"],
            "the redraw record does not hold exactly the normal launches")
    for entry, (launch, receipt, measurement) in zip(entries, normal):
        check_launch(record["ready"], entry, ticks[position:position + entry["ticks"]], launch, receipt, measurement)
        position += entry["ticks"]
