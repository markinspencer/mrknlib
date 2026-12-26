import ctypes
from contextlib import contextmanager
from dataclasses import dataclass
from hashlib import sha256
from itertools import chain
import json
from pathlib import Path
from statistics import median
from threading import Event, Thread
from time import perf_counter_ns

from .evidence import receipt_times, require


RECEIVED = 1
RATE = ctypes.c_uint
BUSY_KILOBYTES_PER_SECOND = 1_000_000


@contextmanager
def open_counter():
    nvml, device, name = ctypes.WinDLL("nvml.dll"), ctypes.c_void_p(), ctypes.create_string_buffer(96)

    def call(function, *arguments):
        status = getattr(nvml, function)(*arguments)
        require(status == 0, f"{function} returned {status}")

    def received():
        rate = RATE()
        call("nvmlDeviceGetPcieThroughput", device, RECEIVED, ctypes.byref(rate))
        return rate.value

    call("nvmlInit_v2")
    try:
        call("nvmlDeviceGetHandleByIndex_v2", 0, ctypes.byref(device))
        call("nvmlDeviceGetName", device, name, len(name))
        yield name.value.decode(), received
    finally:
        nvml.nvmlShutdown()


def read_counter(record, stop):
    try:
        with open_counter() as (record["gpu"], received):
            while not stop.is_set():
                started = perf_counter_ns()
                rate = received()
                record["samples"].append([started, perf_counter_ns(), rate])
    except (AttributeError, OSError, ValueError) as error:
        record["unavailable"] = str(error)


def bus_log(launch):
    return launch.log.removesuffix(".tsv") + ".bus.json"


@contextmanager
def record_bus(path, receipt):
    record, stop = {"gpu": None, "unavailable": None, "samples": []}, Event()
    sampler = Thread(target=read_counter, args=(record, stop))
    sampler.start()
    try:
        yield
    finally:
        stop.set()
        sampler.join()
        path.write_text(json.dumps(record) + "\n", encoding="utf-8", newline="\n")
        receipt["bus_sha256"] = sha256(path.read_bytes()).hexdigest()


@dataclass(frozen=True)
class Bus:
    level: str | None
    reason: str | None
    samples: int
    measured: int


def bus_level(rates):
    return "high" if median(rates) >= BUSY_KILOBYTES_PER_SECOND else "near idle"


def read_bus(root, launch, receipt, run):
    data = Path(root, bus_log(launch)).read_bytes()
    require(receipt.get("bus_sha256") == sha256(data).hexdigest(), "missing or changed bus samples")
    record = json.loads(data)
    started, finished = receipt_times(receipt)
    require(all(type(value) is int for sample in record["samples"] for value in sample)
            and all(RATE(rate).value == rate for *_, rate in record["samples"]),
            "bus samples are not unsigned counter readings")
    clocks = [started, *chain.from_iterable(sample[:2] for sample in record["samples"]), finished]
    require(clocks == sorted(clocks), "bus samples are out of order or outside the launch")

    frames = run.cases[launch.selection].rows
    first, last = (frames[end][clock] * 1_000_000_000 // run.frequency for end, clock in ((0, "started"), (-1, "finished")))
    rates = [rate for begin, end, rate in record["samples"] if first <= begin and end <= last]
    reason = record["unavailable"]
    if reason is None and record["gpu"] not in run.device[0]:
        reason = f"the counter reads {record['gpu']}, which does not draw the frames"
    if reason is None and not rates:
        reason = "no sample falls inside the measured frames"
    return Bus(None if reason else bus_level(rates), reason, len(record["samples"]), len(rates))
