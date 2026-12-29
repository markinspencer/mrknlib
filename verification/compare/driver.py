from dataclasses import dataclass
from hashlib import sha256
import re

from .evidence import SCHEMAS, require
from .instrument import (DETAIL_PROBE, FRAME_SOURCE, MODULE, OLD_CALLS, OWNER_CALLS, RAYLIB_CALLS, instrumented_sources,
                         patch_source)
from .native import MODULES, count_native_calls, require_covered_sources
from .placement import OWNER_PATCHES, PLACE_SOURCES, RAYLIB_PATCHES, SHADED_PATCHES, place_meshes


FIXTURES = "verification/fixtures/"
LEGACY = "97b622f2bf0337407fbbfe40e251b94f0cf0ba7c"
LEGACY_SUPPORT = "verification/compare/legacy/"
PROBE = "verification/compare/probe.jai"
PROBE_HASH = "5ef4a3bdac780f8d66ac9ad7cadf907c7bb60941bb8778edb0219735f014b2ec"
QUEUE_DRIVER = FIXTURES + "compare_queue.jai"
QUEUE_HASH = "9744aa1ed540490611a99535d7ce2866e414efaae43323b257ba5e37dfeed0c5"
SUN_SOURCES = {
    FIXTURES + "compare_sun.jai": "682d387fd51f9d1e7719e02dbc02f672da2b6628b98e08d28438a2da02da6d3e",
    FIXTURES + "sunlight.jai": "a0e86f5b4908c6c5bd1f1ce37324b64e75f6b607ba0f973f32e7520fe5d047e4",
}
SUN_SHADERS = {
    "assets/shaders/sun.vs": "ee804916487ebdbb949666268daafbe5c737f2e02ffae91fca3df049f4073bbe",
    "assets/shaders/sun.fs": "322fb5277496ae573cdf692cd0184b145eeb0053ec364b7b7b78b7164a9c59c5",
}
DISTINCT_DRIVER = FIXTURES + "compare_distinct.jai"
DISTINCT_SOURCES = {
    DISTINCT_DRIVER: "7ffdb5528caa270c5e8797604eca2ca6267fc45ab5dfc93c2c8f4416e31b82e8",
    DETAIL_PROBE: "caab84fec0bb8f77b83cc9b10a5d7df49df9e58967df0b18b90e50b2c8aa006e",
}
TYPED_DISTINCT = {**DISTINCT_SOURCES,
                  DISTINCT_DRIVER: "bcb979dae8dba3c8fe96b8300e9b10b7af1517825c8ee3afc99c8f5ba975b4a1"}
OWNER_DISTINCT = {**DISTINCT_SOURCES,
                  DISTINCT_DRIVER: "7e054e05c701a7d28fc675f8dfd1228e9795d706a5bbdbcd35a579b87e2f7a66"}
RAYLIB_DISTINCT = {**DISTINCT_SOURCES,
                   DISTINCT_DRIVER: "27f76f3f705395481cf3ca604819bfd4cd86d2b4cb82a3b63429e318f82ec9fd"}
SHADED_DISTINCT = {**DISTINCT_SOURCES,
                   DISTINCT_DRIVER: "868a4d75acc8a404d50fefd680f2997fa47f997d7c6e2a84837df0985187d85c"}
IDENTITY = "compare_identity.jai"
SHARED = "mesh_shared.jai"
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
TYPED = "typed renderer"
FRAME_OWNER = "frame owner"
RAYLIB = "raylib calls"
SHADED = "light by shader"
TYPED_FIXTURES = {
    **POSITIONAL,
    "benchmark.jai": "5902ceaa2e8e947dc6dcbad21011dce1085a4475e3472122cf1ce4f08630aa92",
    "large_mesh.jai": "07e23a4ed9e621cc8ad09b27b98795791a515757174b9541b035df3a0828603e",
    "renderer_check.jai": "9fb1641ad7178caae7df3f733605deae15efbc5771874cc053751a89fce3812f",
    "compare_quad.jai": "9afc14480395b72de825897e17ed68b9037701dee5d9b8521cca4ec93c57946b",
    "compare_grid.jai": "91424afb1a2cd359e4f56ff71f4831d7a02882d0e00b3e0856f3b7238040d168",
    "compare_driver.jai": "ad59240a1de9f905e408a4cbb5303540065f517a4f8b517e7a6a4c7517ffce51",
}
RAYLIB_FIXTURES = {
    "benchmark.jai": "7e45fba0fced5b1373597ca9ae8792103dfafbe23612dd118e33759754c8b43f",
    "benchmark_scene.jai": "f55c21489c2e23f3595349eb4de8ecee7da8cc75ea7592b99771f55932ab1a53",
    "large_mesh.jai": "e77616393cf775e72873a455a2c87308a7409755029986abbb619c7b5ee30575",
    "large_mesh_scene.jai": "49da745e3a4b8cb5a1038ed6ed7e5155a306e368424dbd386820093c71ed4b8b",
    SHARED: "8f2c28d6d27da9181e8c3b35a47d9bde83a5fa6303b71e4de48fdef0fadb55f7",
    "renderer_check.jai": "8c2add381a4bf8e043ca14e23e1fe796bdd474f24c2968c4df886b5bb2bbad3c",
    "capture/module.jai": OLD_FIXTURES["capture/module.jai"],
    "compare_quad.jai": "cd1f16f85e6f259c402272d71e35cf392a8d84f89d7e08f3a8fe68c7df8ca0cc",
    "compare_grid.jai": "8a3889ada4c780e4aa5e93d56c8ebd30e7883e93a61950c44ceda34a6ea7479e",
    "compare_driver.jai": "3a2d8648ed0cd7c72d4e1ceb6ae1535bb58bc5b856e7b1ca396c79ea921914ac",
}
REVIEWED = {
    "legacy": OLD_FIXTURES,
    "positional": POSITIONAL,
    TYPED: TYPED_FIXTURES,
    FRAME_OWNER: {
        **TYPED_FIXTURES,
        "benchmark.jai": "457bddef25c0c11ef890887e31a4ff7861258e7854879e4ac70cd26e39ef4708",
        "large_mesh.jai": "da378eba3e0470d9ba78368ecc9dda49d49a4b9467433a24562c84b6a3d27a7f",
    },
    RAYLIB: RAYLIB_FIXTURES,
    SHADED: {
        **RAYLIB_FIXTURES,
        "benchmark.jai": "2dc41208206648ceb630d5a5cd01cd58b2ef0adbedab31bc0693b832f3b5a058",
        "benchmark_scene.jai": "dce08cd0490fbb374064c23d2b2876d1d4e2b8c1baa909577dc6c45e05a6b3b1",
        SHARED: "af95d051652afe47def9e2c4737b46008b2e785376193375ff0f5d2b69132e1d",
        "compare_quad.jai": "28fce4db894a2c0b89714c67ce593b7860fde6072b7732174123803817cd33a9",
    },
    "named": {**POSITIONAL, "large_mesh.jai": "8a809b8ddb5f9d1ae16f4d522bc25659c0e9abfd682bbdfcddcfe93acbb83a9f"},
    DELAYED: {**POSITIONAL, "large_mesh.jai": "204bca35ec2855199577f726929f735b6f9bfcb70edf3e3fb00da3a3215075b1"},
}
REVISION_DISTINCT = {TYPED: TYPED_DISTINCT, FRAME_OWNER: OWNER_DISTINCT, RAYLIB: RAYLIB_DISTINCT,
                     SHADED: SHADED_DISTINCT}
LIBRARY_CALLS = {FRAME_OWNER: OWNER_CALLS, RAYLIB: RAYLIB_CALLS, SHADED: RAYLIB_CALLS}
NATIVE_SOURCES = {
    "verification/compare/native_probe.jai": "0ab9ee4f5de99c1316be4e5bb2215d573a7698e8623868273b9f96a3ed2c24e3",
    "verification/compare/native_vulkan.jai": "87c4ba298e862ed1a268c9cd1e0bbc2b5b208134127770a12c2785346dac1230",
    "verification/compare/native_d3d12.jai": "e074075d2c0f6aa59a028b2a384616d5644a2947b13f050972dbaa1ff6f61da8",
}
EARLIER_RUNNER_SOURCES = {
    QUEUE_DRIVER: "ec5f27fbc033360fadcf002782c3a2f22c2d88dfda16308bdb8788907ae6122a",
    "verification/compare/native_d3d12.jai": "7615745b047d50b5f101eaf3d95626589d592ef3bbb04352b66c9577cd60c7ee",
}
LIT_CAPTURE = {FIXTURES + "lighting/module.jai": "19c7388e0a892719d16c44127c38ffefe486a35292ff22b6beacda8cf4c97a14"}
OWNER_SCENE = {FIXTURES + "compare_scene.jai": "3189c358505cb94e1dc1f91a903aa1476742d9f16566caffea7b88cf26892b98"}
RAYLIB_SCENE = {FIXTURES + "compare_scene.jai": "19c94621d4d1b149e2a9f32dbe611c2649a49aa12c4e448fb2c054be48259a92"}
SHADED_SCENE = {FIXTURES + "compare_scene.jai": "dc626dae1d76d3607e8c325b493e4f01e00da5d4bc81bacdea9fa90db50474a3"}
PROFILE_DRIVERS = {
    FRAME_OWNER: {
        "startup": OWNER_SCENE | LIT_CAPTURE | {
            FIXTURES + "compare_settle.jai": "3e4a2de70d18a3f51a62fb847f7022249c518e6beaa140c70f4f60f439e3f6f0",
            FIXTURES + "compare_startup.jai": "8a211b96b83f095e33b23b7b75c59ce12dd57de18f0dfb096833f040357d5e84",
        },
        "focused": OWNER_SCENE | LIT_CAPTURE | {
            FIXTURES + "compare_focused.jai": "b511f0b2d19c6135dd19e15aac423a15aaf7180478564a1434671c0844d21dfb",
            FIXTURES + "lighting_scene.jai": "a0790f86f9f7711512c75f26fa7813324051e570be817f648ae58b63192bcb43",
        },
    },
    RAYLIB: {
        "startup": RAYLIB_SCENE | LIT_CAPTURE | {
            FIXTURES + "compare_settle.jai": "f0a0df08572604a4499f9266af4be3c10ed5363e3c104459bf0c437ce61921f2",
            FIXTURES + "compare_startup.jai": "8b082b5ed67aa3594d20b22dd072e080c3735535912621e57b915735c6a96eab",
        },
        "focused": RAYLIB_SCENE | LIT_CAPTURE | {
            FIXTURES + "compare_focused.jai": "8da18b03ca49edebea0806d4e305c24dbb233c5ca60293c0cc395c5fc3c43b00",
            FIXTURES + "lighting_scene.jai": "f72d386dfa9711e304e6784e7108b1f3029afd4e93b784e65d5e42b69f752553",
        },
    },
    SHADED: {
        "startup": SHADED_SCENE | LIT_CAPTURE | {
            FIXTURES + "compare_settle.jai": "f0a0df08572604a4499f9266af4be3c10ed5363e3c104459bf0c437ce61921f2",
            FIXTURES + "compare_startup.jai": "0ee293590bf55734de8394518b3aaef661d654fa894d7a7f04e0097b7c4af705",
        },
        "focused": SHADED_SCENE | LIT_CAPTURE | {
            FIXTURES + "compare_focused.jai": "4de6611c9a1b0a8e6c44e7eb17f8531587d468ddac64854ca083422b1a1daa68",
            FIXTURES + "lighting_scene.jai": "cc1cb6528ad098f70f9f3fff277705c6b6f8010f2754854b6736d95a2b82c6c5",
            FIXTURES + "sunlight.jai": "a0e86f5b4908c6c5bd1f1ce37324b64e75f6b607ba0f973f32e7520fe5d047e4",
        },
    },
}
for drivers in PROFILE_DRIVERS.values():
    drivers["placement"] = drivers["focused"]
RUNNER_COPIES = {
    FRAME_OWNER: {FIXTURES + name: LEGACY_SUPPORT + name for name in (
        "compare_scene.jai", "compare_settle.jai", "compare_startup.jai", "compare_focused.jai", "lighting_scene.jai")},
    SHADED: {},
}
PLACE_PATCHES = {FRAME_OWNER: OWNER_PATCHES, RAYLIB: RAYLIB_PATCHES, SHADED: SHADED_PATCHES}
PLACE_HASHES = {
    PLACE_SOURCES["vulkan"]: "1b6f3d931571a329544724d10e477dc2c028590c04bcf4909f52e20a76f29bdc",
    PLACE_SOURCES["d3d12"]: "2661c59b2bf1323c043cddff3ca6d2c08d0cb9a631d497899143a7ba345d04f8",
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


def runner_sources(archive, support, reviewed, copies={}):
    sources = {}
    for path, expected in reviewed.items():
        sources[path] = (support / copies.get(path, path)).read_text(encoding="utf-8").encode()
        require(sha256(sources[path]).hexdigest() == expected, f"unreviewed runner source: {path}")
        if path in SUN_SHADERS:
            continue
        known = {expected, EARLIER_RUNNER_SOURCES.get(path)}
        require(path not in archive.namelist() or sha256(archive.read(path)).hexdigest() in known,
                f"source archive differs from the runner: {path}")
    return sources


def archived_sources(archive, reviewed):
    sources = {path: archive.read(path) for path in reviewed}
    for path, data in sources.items():
        require(sha256(data).hexdigest() == reviewed[path], f"unreviewed workload driver: {path}")
    return sources


def reconstruct(archive, support, revision, identity, smoke, schema=1, profile="common", placement="host", queue=()):
    names = archive.namelist()
    require(len(names) == len(set(names)), "duplicate paths in the source archive")
    require(archive.comment == revision.encode("ascii"), "source archive revision mismatch")
    require(re.fullmatch(re.escape(revision) + r"-[0-9a-f]{32}", identity), "invalid generated driver identity")
    names = set(names)
    files = {name: archive.read(FIXTURES + name) for name in (*POSITIONAL, SHARED, IDENTITY)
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
            data = (support / (LEGACY_SUPPORT + file)).read_text(encoding="utf-8").encode()
            require(sha256(data).hexdigest() == expected, f"unreviewed legacy comparison driver: {file}")
            files[file] = data

    distinct = {}
    distinct_origin = None
    archived = names & DISTINCT_SOURCES.keys()
    if SCHEMAS[schema].distinct_meshes:
        require(archived == DISTINCT_SOURCES.keys() or (not archived and adapter not in REVISION_DISTINCT),
                "incomplete distinct workload sources")
        distinct_origin = "revision" if archived else "reviewed schema 2 adapter"
        expected_sources = REVISION_DISTINCT.get(adapter, DISTINCT_SOURCES)
        for path, expected in expected_sources.items():
            support_path = LEGACY_SUPPORT + "compare_distinct.jai" if path == DISTINCT_DRIVER else path
            data = archive.read(path) if archived else (support / support_path).read_text(encoding="utf-8").encode()
            require(sha256(data).hexdigest() == expected, f"unreviewed distinct workload source: {path}")
            distinct[path] = data
    else:
        require(not archived, "distinct workload sources require comparison schema 2 or later")

    split = FRAME_SOURCE in names
    before, patched = instrumented_sources(archive.read, probe, distinct.pop(DETAIL_PROBE, None), split=split,
                                          calls=LIBRARY_CALLS.get(adapter, OLD_CALLS))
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
    if queue:
        drivers |= runner_sources(archive, support, LIT_CAPTURE | {QUEUE_DRIVER: QUEUE_HASH})
        text = any(row.endswith("/text") for row in queue)
        drivers[FIXTURES + IDENTITY] += f"QUEUE_TEXT :: {str(text).lower()};\n".encode()
        for backend, draw in (
            ("vulkan", "vkCmdDraw(commands, count, 1, first, 0);"),
            ("d3d12", "ID3D12GraphicsCommandList_DrawInstanced(commands, batch.count * VERTICES_PER_RECTANGLE, 1, first, 0);"),
        ):
            path = MODULE + backend + "/module.jai"
            patched[path] = patch_source(path, patched[path], [(draw, draw + "\n            bench_indexed(0, 1);")])
        if any("/sun-" in row for row in queue):
            drivers |= runner_sources(archive, support, SUN_SOURCES | SUN_SHADERS)
        for backend, module, draw in (
            ("vulkan", "shaders", "vkCmdDrawIndexed(renderer.commands, call.index_count, batch.count, 0, 0, 0);"),
            ("d3d12", "meshes", "ID3D12GraphicsCommandList_DrawIndexedInstanced(commands, call.index_count, batch.count, 0, 0, 0);"),
        ):
            if f"{backend}/sun-1000" in queue:
                path = MODULE + f"{backend}/{module}.jai"
                data = patched[path] if path in patched else unchanged.pop(path)
                changes = [(draw, draw + "\n    bench_indexed(call.index_count, batch.count);")]
                if backend == "d3d12":
                    changes.append(("bench.upload_bytes += vertex_bytes + index_bytes;", "bench.upload_bytes += bytes + index_bytes;"))
                patched[path] = patch_source(path, data, changes)
    if profile != "common":
        require(adapter in PROFILE_DRIVERS,
                f"{profile} workloads need the {' or '.join(PROFILE_DRIVERS)} API, found the {adapter} adapter")
        native = runner_sources(archive, support, NATIVE_SOURCES)
        sources = {name: archive.read(name) for name in sorted(names) if name.startswith(MODULES) and name.endswith(".jai")}
        require_covered_sources(sources)
        modules = sources | {name: data for name, data in patched.items() if name.startswith(MODULE)}
        require(placement in ("host", "device"), f"unknown mesh placement {placement!r}")
        if placement == "device":
            modules |= place_meshes(modules, runner_sources(archive, support, PLACE_HASHES), PLACE_PATCHES[adapter])
        patched |= count_native_calls(modules, native) | native
        unchanged = {name: data for name, data in sources.items() if name not in patched}
        reviewed = PROFILE_DRIVERS[adapter][profile]
        drivers |= (runner_sources(archive, support, reviewed, RUNNER_COPIES[adapter]) if adapter in RUNNER_COPIES
                    else archived_sources(archive, reviewed))
    return PreparedSources(adapter, before, patched, drivers, unchanged, distinct_origin)
