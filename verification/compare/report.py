from collections import Counter, defaultdict
from math import ceil
from statistics import median

from .evidence import (BLOCKS, DISTINCT_DIRECTIONS, DISTINCT_HANDLES, DISTINCT_INTERVALS, LIVE_MESHES,
                       REUSED_SLOT, distribution, require, summarize)


RULES = {
    "original": (
        ("regression", "slower", "changed"),
        ("inconclusive", "unstable"),
        ("inconclusive", "above"),
        ("inconclusive", "faster", "uneven"),
        ("improvement", "faster", "gain"),
    ),
    "comparison": (
        ("regression", "slower"),
        ("inconclusive", "unstable"),
        ("inconclusive", "above"),
        ("no-slowdown", "always faster", "uneven"),
        ("inconclusive", "faster", "uneven"),
        ("improvement", "faster", "gain"),
    ),
    "qualification": (
        ("repeated-difference", "slower"),
        ("repeated-difference", "faster"),
        ("inconclusive", "unstable"),
        ("inconclusive", "above"),
        ("inconclusive", "below"),
    ),
}
ALWAYS_BLOCKING = ("regression", "repeated-difference")
NEXT_STEPS = {
    "pass": "The original uncertainty stays open until an explanation and an independent review clear it.",
    "unapproved": "The original uncertainty stays open. The proposed limits need an approval and a new run.",
    "inconclusive": "A second inconclusive result goes to the maintainer.",
    "regression": "Fix the repeated slowdown before any further run.",
}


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
                lane = launch.block, launch.pair, launch.side
                require(lane not in groups[key], f"{launch.log}: duplicate metric key {'/'.join(key)}")
                groups[key][lane] = value

    return groups, records


def nearest_rank_p80(differences):
    return sorted(differences)[ceil(len(differences) * 0.80) - 1]


def calibrate(measurements):
    groups, _ = measurements_by_metric({launch: measurement for launch, measurement in measurements.items()
                                       if launch.block == "calibration"})
    limits = {}
    for key, values in groups.items():
        pair_ids = sorted(pair for _, pair, side in values if side == "baseline")
        controls = [values["calibration", pair, "baseline"] for pair in pair_ids]
        deviations = [abs(values["calibration", pair, "calibration"] - baseline)
                      for pair, baseline in zip(pair_ids, controls)]
        noise = nearest_rank_p80(deviations)
        central = median(controls)
        floor = max(0.05, central * 0.05)
        limits["/".join(key)] = {
            "noise_ms": noise, "max_control_deviation_ms": max(deviations),
            "floor_ms": floor, "limit_ms": max(noise, floor),
            "calibration_unstable": noise > max(0.25, 0.20 * central),
        }
    require(limits, "missing calibration evidence")
    return limits


def require_pinned(keys, pinned):
    for problem, names in (("missing", pinned.keys() - keys), ("unexpected", keys - pinned.keys())):
        require(not names, f"{len(names)} {problem} metric keys, starting with {min(names, default=None)}")


def first_match(profile, findings):
    return next((result for result, *needed in RULES[profile] if all(findings[name] for name in needed)), "within-band")


def long_frames(measurements, profile):
    counts = defaultdict(Counter)
    for launch, measured in measurements.items():
        if launch.mode != "normal":
            continue
        numerator, denominator = map(int, measured.device[6].split("/"))
        for name, case in measured.cases.items():
            counts[launch.backend, name][f"{launch.block}/{launch.side}"] += sum(
                2 * frame["frame"] * numerator > 3 * measured.frequency * denominator for frame in case.rows)
    rows = []
    for (backend, name), frames in counts.items():
        excess = [[frames[f"{block}/candidate"] - frames[f"{block}/baseline"]] for block in BLOCKS[1:]]
        result = first_match(profile, {**paired_findings(excess, 0), "unstable": False, "gain": False})
        rows.append({"backend": backend, "mode": "normal", "case": name, "metric": "long_frames",
                     "result": result, "blocks": result != "within-band", "frames": dict(frames)})
    return rows


def withhold_gains(decisions):
    for row in decisions:
        if row["result"] == "improvement":
            row["result"] = "faster-in-both-blocks"


def paired_findings(blocks, limit):
    def shifted(block, sign):
        beyond = [sign * delta > limit for delta in block]
        return sign * median(block) > limit and sum(beyond) * 5 >= 4 * len(block)

    return {
        "above": any(median(block) > limit for block in blocks),
        "below": any(median(block) < -limit for block in blocks),
        "slower": all(shifted(block, 1) for block in blocks),
        "faster": all(shifted(block, -1) for block in blocks),
        "always faster": all(max(block) < -limit for block in blocks),
        "uneven": any(max(block) > 0 or max(block) - min(block) > max(4 * limit, abs(median(block)))
                      for block in blocks),
    }


def grade(measurements, limits, allow_gain, same_revision=False, pinned=None):
    groups, records = measurements_by_metric(measurements)
    profile = "original" if pinned is None else "qualification" if same_revision else "comparison"
    if pinned is not None:
        require_pinned({"/".join(key) for key in groups}, pinned)
    decisions = []
    for (backend, mode, name, metric), values in groups.items():
        pair_ids = sorted({pair for _, pair, _ in values})
        deltas = {
            block: [values[block, pair, side] - values[block, pair, "baseline"] for pair in pair_ids]
            for block, side in zip(BLOCKS, ("calibration", "candidate", "candidate"))
        }
        band = limits["/".join((backend, mode, name, metric))]
        findings = {
            **paired_findings([deltas[block] for block in BLOCKS[1:]], band["limit_ms"]),
            "changed": not same_revision, "gain": allow_gain, "unstable": band["calibration_unstable"],
        }
        result = first_match(profile, findings)
        summaries = {
            f"{block}/{side}": distribution([value for (phase, _, lane), value in values.items()
                                             if (phase, lane) == (block, side)])
            for block, side in dict.fromkeys((block, side) for block, _, side in values)
        }
        row = {
            "backend": backend, "mode": mode, "case": name, "metric": metric, "result": result,
            **band,
            "paired_deltas_ms": deltas, "launch_statistic_distributions_ms": summaries,
        }
        if pinned is not None:
            uncertainty_blocks = pinned["/".join((backend, mode, name, metric))]
            row["blocks"] = result in ALWAYS_BLOCKING or result == "inconclusive" and uncertainty_blocks
        if profile == "qualification":
            row["noise_by_block_ms"] = {
                block: nearest_rank_p80([abs(delta) for delta in samples]) for block, samples in deltas.items()}
        decisions.append(row)

    require(decisions, "no comparison metrics")
    blocking, policy = decisions, {}
    if pinned is not None:
        frames = long_frames(measurements, profile)
        blocking = [row for row in (*decisions, *frames) if row["blocks"]]
        policy = {
            "profile": profile, "long_frames": frames,
            "reported_only": sum(row["result"] == "inconclusive" and not row["blocks"] for row in decisions),
            "blocking": [{field: row[field] for field in ("backend", "mode", "case", "metric", "result")}
                         for row in blocking],
        }
    statuses = {row["result"] for row in blocking}
    verdict = next((status for status in ("regression", "inconclusive") if status in statuses), "pass")
    if profile == "qualification" and blocking:
        verdict = "rejected"
    if verdict != "pass":
        withhold_gains(decisions)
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
                                  "throughput.drain": "see final_drain_ticks for the only timed explicit drain"},
            **policy}


def confirmation_report(report, original_run, findings):
    shows = report["verdict"]
    if shows == "pass":
        withhold_gains(report["decisions"])
    results = {(row["case"], row["metric"]): row["result"] for row in (*report["decisions"], *report["long_frames"])}
    return {**report, "verdict": "inconclusive" if shows in ("pass", "unapproved") else shows, "confirmation": {
        "original_run": original_run, "backend": findings[0]["backend"], "mode": findings[0]["mode"],
        "shows": shows, "next_step": NEXT_STEPS[shows],
        "findings": [{"case": row["case"], "metric": row["metric"], "original": row["result"],
                      "confirmation": results[row["case"], row["metric"]]} for row in findings]}}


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
        differences = [abs(values["calibration", pair, "calibration"] - baseline)
                       for (_, pair, side), baseline in values.items() if side == "baseline"]
        limits["/".join(key)] = {"p80_ms": nearest_rank_p80(differences), "max_ms": max(differences)}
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


def verify_matches(*evidence):
    inputs, devices = {}, {}
    for launch, measured in (entry for measurements in evidence for entry in measurements.items()):
        key = launch.backend, "paced" if launch.mode in ("check", "normal") else "unpaced", launch.selection
        require(devices.setdefault(key, measured.device) == measured.device,
                f"{launch.log}: device, display or presentation settings changed")
        for name, case in measured.cases.items():
            require(inputs.setdefault(name, case.fingerprint) == case.fingerprint,
                    f"{launch.log}: {name} changed workload input or camera fingerprint")
    return inputs


def policy_section(report):
    lines = [
        f"## M12 {report['profile']}", "",
        *[f"{side.capitalize()} build `{identity}`." for side, identity in report["build_identities"].items()],
        f"{len(report['decisions'])} metrics checked. {len(report['blocking'])} findings block acceptance. "
        f"{report['reported_only']} uncertain metrics are reported only and support no gain claim.",
    ]
    if report["profile"] == "qualification":
        rejected = {row["backend"] for row in report["blocking"]}
        lines += [f"{backend} control {'rejected' if backend in rejected else 'accepted'}."
                  for backend in report["plan"]["backends"]]
    if "confirmation" in report:
        lines += confirmation_lines(report["confirmation"])
    if report["blocking"]:
        lines += ["", "| Backend | Mode | Workload | Metric | Blocking result |", "| --- | --- | --- | --- | --- |",
                  *["| " + " | ".join(row.values()) + " |" for row in report["blocking"]]]
    slow = [row for row in report["long_frames"] if any(row["frames"].values())]
    if report["long_frames"]:
        lines += ["", "Normal frames longer than 1.5 refresh periods, by block and side. These CPU intervals "
                      "cannot show whether the display missed a refresh.", "",
                  *([f"- {row['backend']} {row['case']}. {row['frames']}. {row['result']}." for row in slow]
                    or ["- None."])]
    return [*lines, ""]


def confirmation_lines(confirmation):
    return [
        f"Confirmation of run `{confirmation['original_run']}` for {confirmation['backend']} {confirmation['mode']}.",
        f"It shows {confirmation['shows']}. {confirmation['next_step']}",
        *[f"- {row['case']} {row['metric']} was {row['original']}, now {row['confirmation']}."
          for row in confirmation["findings"]],
    ]


def startup_section(report):
    plan = report["plan"]
    load = plan["outside_load"]
    lines = [
        *([f"The candidate contains the {plan['control']} fault. This run is never release evidence.", ""]
          if "control" in plan else []),
        *[f"- The {size} limit of {limit:g} ms is {state}."
          for state, limits in (("approved", plan["limits"]), ("only proposed", plan["proposed_limits"]))
          for size, limit in limits.items()],
        f"- Other processes used at most {report['outside_load_cores']:.2f} cores on average over "
        f"{load['launches']} launches in a row. The limit is {load['cores']:.2f}.",
        "",
        "Each interval starts at the first creation call. The control compares one binary with itself.",
        "",
        "| Backend | Workload | Interval | Baseline | Control median | Control p80 | Quarter of limit | Limit "
        "| Limit in 60 Hz frames | Limit / baseline | Control |",
        "| --- | --- | --- | ---: | ---: | ---: | ---: | ---: | ---: | ---: | --- |",
    ]
    for row in report["decisions"]:
        cost, control, limit = row["launch_statistic_distributions_ms"]["calibration/baseline"], row["control"], row["limit_ms"]
        fields = [row["backend"], row["case"], row["metric"], f"{cost['median']:.3f} [{cost['min']:.3f}, {cost['max']:.3f}]",
                  f"{control['median_ms']:+.3f}", f"{control['p80_ms']:.3f}", f"{limit / 4:.3f}", f"{limit:g}",
                  f"{limit * 60 / 1000:.0%}", f"{limit / cost['median']:.0%}",
                  "resolves" if control["resolves"] else "unresolved"]
        lines.append("| " + " | ".join(fields) + " |")
    lines += ["", "Native memory of the measured meshes in bytes, one row for each different launch result.", "",
              "| Backend | Workload | Build | Mesh data | Resident | Temporary peak | Copies | Copied |",
              "| --- | --- | --- | ---: | ---: | ---: | ---: | ---: |",
              *["| " + " | ".join(map(str, row.values())) + " |" for row in report["storage"]]]
    return [*lines, ""]


def left_out_rows(report):
    if "left_out" not in report:
        return []
    if report["plan"].get("profile", "common") == "common":
        lines = []
        for row in report["left_out"]:
            need = "the matching 2D calls"
            if row.endswith("/text"):
                need += " or the same default font"
            if "/sun-" in row:
                need = "support for mesh draws with a custom shader on this renderer"
            lines.append(f"Left out {row}. At least one revision lacks {need}.")
        return lines
    return [f"Left out {', '.join(report['left_out'])}. Both sides must draw each row, and at least one of the two revisions "
            "has no calls for lit meshes."]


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
        *[f"Both builds used `{path}` with SHA-256 `{digest}`." for path, digest in report.get("sun_shaders", {}).items()],
        *left_out_rows(report),
        "",
        *(policy_section(report) if "profile" in report else []),
        *(startup_section(report) if report.get("profile") == "startup" else []),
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
        reported_only = row["result"] == "inconclusive" and not row.get("blocks", True)
        fields = [row["backend"], row["mode"], row["case"], row["metric"], *cells,
                  f"{row['limit_ms']:.4f}", row["result"] + " (reported only)" * reported_only]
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
