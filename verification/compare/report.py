from collections import defaultdict
from math import ceil
from statistics import median

from .evidence import (BLOCKS, DISTINCT_DIRECTIONS, DISTINCT_HANDLES, DISTINCT_INTERVALS, LIVE_MESHES,
                       REUSED_SLOT, distribution, require, summarize)


def required_metrics(launch, name, stats, measured):
    which = {"normal": "frame", "serialized": "completed_frame"}.get(launch.mode)
    intervals = ("cpu", *DISTINCT_INTERVALS) if launch.selection == "distinct" else ("cpu",)
    for interval in (*intervals, which) if which else intervals:
        for stat in ("median", "p95", "p99"):
            yield f"{interval}.{stat}", stats[interval][stat]
    if launch.mode == "throughput":
        yield "completed_ms_per_frame", stats["completed_ms_per_frame"]
    if name == "upload" and launch.mode == "normal":
        yield "upload_ms", measured.setup[3] * 1000 / measured.frequency


def measurements_by_metric(measurements):
    groups = defaultdict(dict)
    records = []
    for launch, measured in measurements.items():
        if launch.mode == "check":
            continue
        for name, case in measured.cases.items():
            stats = summarize(measured, launch.mode, case)
            records.append({
                "backend": launch.backend, "mode": launch.mode, "case": name,
                "block": launch.block, "pair": launch.pair, "side": launch.side,
                "log": launch.log, "milliseconds": stats, "frequency": measured.frequency,
                "setup_ticks": measured.setup,
                "working_set_bytes": measured.memory,
                "foreground": sum(frame["foreground"] for frame in case.rows),
            })
            for metric, value in required_metrics(launch, name, stats, measured):
                key = launch.backend, launch.mode, name, metric
                groups[key][launch.block, launch.pair, launch.side] = value

    return groups, records


def calibrate(measurements):
    groups, _ = measurements_by_metric({launch: measurement for launch, measurement in measurements.items()
                                       if launch.block == "calibration"})
    limits = {}
    for key, values in groups.items():
        pair_ids = sorted(pair for _, pair, side in values if side == "baseline")
        controls = [values["calibration", pair, "baseline"] for pair in pair_ids]
        deviations = sorted(abs(values["calibration", pair, "calibration"] - baseline)
                            for pair, baseline in zip(pair_ids, controls))
        noise = deviations[ceil(len(deviations) * 0.80) - 1]
        central = median(controls)
        floor = max(0.05, central * 0.05)
        limits["/".join(key)] = {
            "noise_ms": noise, "max_control_deviation_ms": deviations[-1],
            "floor_ms": floor, "limit_ms": max(noise, floor),
            "calibration_unstable": noise > max(0.25, 0.20 * central),
        }
    require(limits, "missing calibration evidence")
    return limits


def grade(measurements, limits, allow_gain, same_revision=False):
    groups, records = measurements_by_metric(measurements)
    decisions = []
    for (backend, mode, name, metric), values in groups.items():
        pair_ids = sorted({pair for _, pair, _ in values})
        deltas = {
            block: [values[block, pair, side] - values[block, pair, "baseline"] for pair in pair_ids]
            for block, side in zip(BLOCKS, ("calibration", "candidate", "candidate"))
        }
        band = limits["/".join((backend, mode, name, metric))]
        limit = band["limit_ms"]
        checks = [deltas[block] for block in BLOCKS[1:]]
        beyond = [median(block) > limit and sum(delta > limit for delta in block) * 5 >= 4 * len(block)
                  for block in checks]
        quicker = [median(block) < -limit and sum(delta < -limit for delta in block) * 5 >= 4 * len(block)
                   for block in checks]
        consistent = [max(block) <= 0 and max(block) - min(block) <= max(4 * limit, abs(median(block)))
                      for block in checks]
        if all(beyond):
            result = "inconclusive" if same_revision else "regression"
        elif band["calibration_unstable"] or any(beyond) or any(median(block) > limit for block in checks):
            result = "inconclusive"
        elif all(quicker) and not all(consistent):
            result = "inconclusive"
        elif all(quicker) and allow_gain:
            result = "improvement"
        else:
            result = "within-band"
        summaries = {
            f"{block}/{side}": distribution([value for (phase, _, lane), value in values.items()
                                             if (phase, lane) == (block, side)])
            for block, side in dict.fromkeys((block, side) for block, _, side in values)
        }
        decisions.append({
            "backend": backend, "mode": mode, "case": name, "metric": metric, "result": result,
            **band,
            "paired_deltas_ms": deltas, "launch_statistic_distributions_ms": summaries,
        })

    require(decisions, "no comparison metrics")
    statuses = {row["result"] for row in decisions}
    verdict = next((status for status in ("regression", "inconclusive") if status in statuses), "pass")
    if verdict != "pass":
        for row in decisions:
            if row["result"] == "improvement":
                row["result"] = "faster-in-both-blocks"
    additional = defaultdict(list)
    for row in records:
        for name, interval in row["milliseconds"].items():
            if isinstance(interval, dict):
                for stat in ("median", "p95", "p99"):
                    key = "/".join(str(row[field]) for field in ("backend", "mode", "case", "block", "side"))
                    additional[f"{key}/{name}.{stat}"].append(interval[stat])
    return {"verdict": verdict, "decisions": decisions, "launch_statistics": records,
            "interval_distributions_ms": {key: distribution(samples) for key, samples in additional.items()},
            "missing_intervals": {"d3d12.acquire": "DXGI has no separate acquire call",
                                  "all.gpu_duration": "GPU timestamps are unavailable",
                                  "normal.drain": "normal presentation has no explicit per-frame drain",
                                  "throughput.drain": "see final_drain_ticks for the only timed explicit drain"}}


def contrast_samples(measurements):
    groups = defaultdict(dict)
    for launch, measured in measurements.items():
        if launch.selection != "distinct" or launch.mode == "check":
            continue
        stats = {name: summarize(measured, launch.mode, case) for name, case in measured.cases.items()}
        for direction in DISTINCT_DIRECTIONS:
            reused = stats[f"distinct-1-{direction}"]
            for count in DISTINCT_HANDLES[1:]:
                spread = stats[f"distinct-{count}-{direction}"]
                for interval in ("cpu", *DISTINCT_INTERVALS):
                    for stat in ("median", "p95", "p99"):
                        key = (launch.backend, launch.mode, direction, str(count), f"{interval}.{stat}")
                        groups[key][launch.block, launch.pair, launch.side] = spread[interval][stat] - reused[interval][stat]
    return groups


def contrast_limits(measurements):
    groups = contrast_samples({launch: run for launch, run in measurements.items() if launch.block == "calibration"})
    limits = {}
    for key, values in groups.items():
        differences = sorted(abs(values["calibration", pair, "calibration"] - baseline)
                             for (_, pair, side), baseline in values.items() if side == "baseline")
        limits["/".join(key)] = {"p80_ms": differences[ceil(len(differences) * 0.80) - 1],
                                 "max_ms": differences[-1]}
    return limits


def distinct_report(measurements, noise):
    contrasts = []
    for key, values in contrast_samples(measurements).items():
        backend, mode, direction, count, metric = key
        band = noise["/".join(key)]
        lanes = {}
        for block, side in dict.fromkeys((block, side) for block, _, side in values):
            paired = {str(pair): value for (phase, pair, lane), value in values.items()
                      if (phase, lane) == (block, side)}
            lanes[f"{block}/{side}"] = {"deltas_by_pair_ms": paired, **distribution(paired.values())}
        contrasts.append({"backend": backend, "mode": mode, "direction": direction, "handles": int(count),
                          "metric": metric, "noise": band, "deltas_ms": lanes})
    require(contrasts, "missing distinct handle comparisons")
    return {"live_allocations": LIVE_MESHES, "reused_allocation_position": REUSED_SLOT, "contrasts": contrasts}


def verify_matches(measurements):
    inputs, devices = {}, {}
    for launch, measured in measurements.items():
        key = launch.backend, "paced" if launch.mode in ("check", "normal") else "unpaced", launch.selection
        require(devices.setdefault(key, measured.device) == measured.device,
                f"{launch.log}: device, display or presentation settings changed")
        for name, case in measured.cases.items():
            require(inputs.setdefault(name, case.fingerprint) == case.fingerprint,
                    f"{launch.log}: {name} changed workload input or camera fingerprint")
    return inputs


def readable_report(report):
    lines = [f"# Comparison {report['verdict']}", ""]
    if "reason" in report:
        return "\n".join([*lines, report["reason"], ""])
    plan = report["plan"]
    lines.extend([
        f"Baseline commit `{plan['baseline']}`.",
        f"Candidate commit `{plan['candidate']}`.",
        *([f"Reason for full comparison: {plan['full_reason']}"] if "full_reason" in plan else []),
        *[f"{side.capitalize()} reviewed adapter `{adapter}`."
          for side, adapter in plan.get("driver_adapters", {}).items()],
        f"{plan['warmup']} warmups and {plan['samples']} measured frames per workload. "
        f"{plan['pairs']} pairs per block across calibration, comparison and repeat.",
        "Smoke run. Release evidence requires the full sample plan." if plan["smoke"] else "",
        "",
        "All values are milliseconds. Each cell gives the median of the launch statistic "
        "and its minimum and maximum across launches. Outliers remain in the raw logs.",
        "",
        "| Backend | Mode | Workload | Metric | Comparison baseline | Comparison candidate | Repeat baseline | Repeat candidate | Limit | Result |",
        "| --- | --- | --- | --- | ---: | ---: | ---: | ---: | ---: | --- |",
    ])
    for row in report["decisions"]:
        stats = row["launch_statistic_distributions_ms"]
        cells = []
        for block in ("comparison", "repeat"):
            for side in ("baseline", "candidate"):
                values = stats[f"{block}/{side}"]
                cells.append(f"{values['median']:.4f} [{values['min']:.4f}, {values['max']:.4f}]")
        fields = [row["backend"], row["mode"], row["case"], row["metric"], *cells,
                  f"{row['limit_ms']:.4f}", row["result"]]
        lines.append("| " + " | ".join(fields) + " |")
    lines.extend(["", "## Additional CPU intervals", "",
                  "Per-launch median, p95, p99, spread and raw sample counts are in report.json.", "",
                  *[f"- {name}. {reason}." for name, reason in report["missing_intervals"].items()], ""])
    if "distinct_meshes" in report:
        distinct = report["distinct_meshes"]
        lines.extend([
            "## Distinct mesh handles", "",
            f"Each case uses {distinct['live_allocations']} live meshes. The reused handle is at "
            f"one-based allocation position {distinct['reused_allocation_position']}.",
            "Each delta subtracts the statistic for the reused case from the distinct case within one launch.",
            "Noise is the nearest-rank p80 of the absolute change in that delta across the same-revision calibration pairs.",
            "The JSON report gives all paired deltas and ranges by interval, traversal, block and side.",
            "The intervals include renderer and driver work. Interpret the results as costs for these scenes on this host.",
            "",
            "| Backend | Mode | Direction | Handles | Metric | Comparison candidate | Repeat candidate | Noise p80 |",
            "| --- | --- | --- | ---: | --- | ---: | ---: | ---: |",
        ])
        for row in distinct["contrasts"]:
            if not row["metric"].endswith(".median"):
                continue
            cells = []
            for block in ("comparison", "repeat"):
                stats = row["deltas_ms"][f"{block}/candidate"]
                cells.append(f"{stats['median']:.4f} [{stats['min']:.4f}, {stats['max']:.4f}]")
            fields = [row["backend"], row["mode"], row["direction"], str(row["handles"]), row["metric"],
                      *cells, f"{row['noise']['p80_ms']:.4f}"]
            lines.append("| " + " | ".join(fields) + " |")
        lines.append("")
    return "\n".join(lines)
