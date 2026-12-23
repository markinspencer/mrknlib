from dataclasses import dataclass
from hashlib import sha256
import re

from .evidence import require
from .instrument import DETAIL_PROBE, FRAME_SOURCE, MODULE, instrumented_sources, patch_source


FIXTURES = "verification/fixtures/"
LEGACY = "97b622f2bf0337407fbbfe40e251b94f0cf0ba7c"
PROBE = "verification/compare/probe.jai"
PROBE_HASH = "5ef4a3bdac780f8d66ac9ad7cadf907c7bb60941bb8778edb0219735f014b2ec"
DISTINCT_SOURCES = {
    FIXTURES + "compare_distinct.jai": "7ffdb5528caa270c5e8797604eca2ca6267fc45ab5dfc93c2c8f4416e31b82e8",
    DETAIL_PROBE: "caab84fec0bb8f77b83cc9b10a5d7df49df9e58967df0b18b90e50b2c8aa006e",
}
IDENTITY = "compare_identity.jai"
CLOCK_PATCHES = {
    "benchmark.jai": "    sample.frame_ticks = finish - start;",
    "large_mesh.jai": "    return .{finish - start, submitted - submit, draws, foreground};",
}
DRIVERS = {
    "compare_quad.jai": "72256242f3d04ef260d03201fa5e221e08bc508374a42547e008971b045767b2",
    "compare_grid.jai": "7ed45cd10d1e69e759b1f382faaaa29cdb4de592ced4cbce6a4dfbade72ebc48",
    "compare_driver.jai": "ed9c468e857ad5f48ce46512183408ba2b625d2092cbdf64e79527bf780d451d",
}
OLD_FIXTURES = {
    "benchmark.jai": "606df29e5c611193d0db2f5e91307d290815380f91ba92433bb93ac4a1ca3824",
    "benchmark_scene.jai": "274bc34a42dbfa3cb4de85a9fa8511f51902a8bf804e83f72e91579374ab1182",
    "large_mesh.jai": "6b21cefef6ca9bd1485552dc710651426590e736cc59c0f8283bdcd718ae10ed",
    "large_mesh_scene.jai": "1052b8d27afe7200cf2c72ddd7fbc94534230615422fce9372da4e545bee77a6",
    "renderer_check.jai": "65981fb27563ab4a9e51751bb8e63c8914f6ee4632c32646045be4870a4025e6",
    "capture/module.jai": "2839d9da0e2e1dcae834a091aa61395a4351ab9637e2ff3c0ed11c9ba2802808",
}
POSITIONAL = {**OLD_FIXTURES, **DRIVERS}
DELAYED = "delayed smoke control"
REVIEWED = {
    "legacy": OLD_FIXTURES,
    "positional": POSITIONAL,
    "named": {**POSITIONAL, "large_mesh.jai": "8a809b8ddb5f9d1ae16f4d522bc25659c0e9abfd682bbdfcddcfe93acbb83a9f"},
    DELAYED: {**POSITIONAL, "large_mesh.jai": "204bca35ec2855199577f726929f735b6f9bfcb70edf3e3fb00da3a3215075b1"},
}


@dataclass(frozen=True)
class PreparedSources:
    adapter: str
    before: dict[str, str]
    patched: dict[str, bytes]
    drivers: dict[str, bytes]
    unchanged: dict[str, bytes]
    distinct_origin: str | None

    @property
    def origin(self):
        base = f"legacy adapter for {LEGACY}" if self.adapter == "legacy" else "revision"
        if self.distinct_origin is None:
            return base
        return f"{base}; distinct: {self.distinct_origin}"

    def verify(self, stage):
        for file, expected in (self.patched | self.drivers | self.unchanged).items():
            require((stage / file).is_file() and (stage / file).read_bytes() == expected,
                    f"staged source differs from the archive or reviewed instrumentation: {file}")


def identify(fingerprints, smoke):
    def differences(expected):
        return [file for file in sorted(fingerprints.keys() | expected.keys())
                if fingerprints.get(file) != expected.get(file)]

    adapter = min(REVIEWED, key=lambda name: len(differences(REVIEWED[name])))
    changed = differences(REVIEWED[adapter])
    require(not changed, f"unreviewed workload driver files: {', '.join(changed)}. "
                         "Review workload equivalence before registering a new adapter.")
    require(adapter != DELAYED or smoke is True, "the delayed driver is a smoke control. Use --smoke.")
    return adapter


def reconstruct(archive, support, revision, identity, smoke, schema=1):
    names = archive.namelist()
    require(len(names) == len(set(names)), "duplicate paths in the source archive")
    require(archive.comment == revision.encode("ascii"), "source archive revision mismatch")
    require(re.fullmatch(re.escape(revision) + r"-[0-9a-f]{32}", identity), "invalid generated driver identity")
    names = set(names)
    files = {name: archive.read(FIXTURES + name) for name in (*POSITIONAL, IDENTITY)
             if FIXTURES + name in names}
    adapter = identify({name: sha256(data).hexdigest() for name, data in files.items()}, smoke)
    probe = (support / PROBE).read_text(encoding="utf-8").encode()
    require(sha256(probe).hexdigest() == PROBE_HASH, "unreviewed comparison probe in the runner")
    if PROBE in names:
        require(archive.read(PROBE) == probe, "unreviewed comparison probe in the source archive")
    elif adapter != "legacy":
        raise ValueError("missing comparison probe in the revision-local source archive")
    if adapter == "legacy":
        for file, expected in DRIVERS.items():
            data = (support / (FIXTURES + file)).read_text(encoding="utf-8").encode()
            require(sha256(data).hexdigest() == expected, f"unreviewed legacy comparison driver: {file}")
            files[file] = data

    distinct = {}
    distinct_origin = None
    archived = names & DISTINCT_SOURCES.keys()
    if schema == 2:
        require(not archived or archived == DISTINCT_SOURCES.keys(), "incomplete distinct workload sources")
        distinct_origin = "revision" if archived else "reviewed schema 2 adapter"
        for path, expected in DISTINCT_SOURCES.items():
            data = archive.read(path) if archived else (support / path).read_text(encoding="utf-8").encode()
            require(sha256(data).hexdigest() == expected, f"unreviewed distinct workload source: {path}")
            distinct[path] = data
    else:
        require(not archived, "distinct workload sources require comparison schema 2")

    split = FRAME_SOURCE in names
    before, patched = instrumented_sources(archive.read, probe, distinct.pop(DETAIL_PROBE, None), split=split)
    unchanged = {}
    if split:
        for name in sorted(names - patched.keys()):
            if name.startswith(MODULE) and name.endswith(".jai"):
                data = archive.read(name)
                unchanged[name] = data
                before[name] = sha256(data).hexdigest()
    for driver, old in (("quad", "benchmark.jai"), ("grid", "large_mesh.jai")):
        if f'#load "{old}";'.encode() in files[f"compare_{driver}.jai"]:
            before[FIXTURES + old] = sha256(files[old]).hexdigest()
            clock = CLOCK_PATCHES[old]
            files[old] = patch_source(old, files[old], [
                ("main :: () {", "legacy_main :: () {"),
                (clock, "    compare_clock = .{start, submit, submitted, finish};\n" + clock),
            ])
            patched[FIXTURES + old] = files[old]
    files[IDENTITY] = f'BENCH_IDENTITY :: "{identity}";\n'.encode()
    drivers = {FIXTURES + name: data for name, data in files.items()} | distinct
    return PreparedSources(adapter, before, patched, drivers, unchanged, distinct_origin)
