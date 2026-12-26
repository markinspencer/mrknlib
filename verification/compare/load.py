import ctypes
from ctypes import wintypes

from .evidence import receipt_times, require


CLOCK_STEP_100NS = 156_250


def processor_times(query, *process):
    times = [wintypes.FILETIME() for _ in range(4 if process else 3)]
    require(getattr(ctypes.WinDLL("kernel32"), query)(*process, *map(ctypes.byref, times)), f"cannot read {query}")
    return [time.dwHighDateTime << 32 | time.dwLowDateTime for time in times]


def busy_time():
    idle, kernel, user = processor_times("GetSystemTimes")
    return kernel + user - idle


def process_time(process):
    *_, kernel, user = processor_times("GetProcessTimes", wintypes.HANDLE(int(process._handle)))
    return kernel + user


def outside_cores(receipt):
    started, finished = receipt_times(receipt)
    times = receipt.get("cpu_100ns")
    require(isinstance(times, dict) and all(type(times.get(name)) is int and times[name] >= 0 for name in ("busy", "own")),
            "missing or invalid processor times")
    outside = times["busy"] - times["own"]
    require(outside >= -CLOCK_STEP_100NS, "the launch used more processor time than the whole system")
    return 100 * max(outside, 0) / (finished - started)
