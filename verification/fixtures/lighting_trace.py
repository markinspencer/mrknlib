import argparse
import re
from collections import Counter
from itertools import zip_longest
from pathlib import Path
from typing import NamedTuple

import solid_mesh
from solid_mesh import D3D12, SHUTDOWN, VULKAN, Trace, after, copy, frame, read_log, require

TRIANGLES = 'print("TRACE vertices %\\n", batch.count * VERTICES_PER_TRIANGLE);\n'
PROBES = {
    D3D12: [
        after("            memcpy(cast(*u8) mapped + vertex_bytes, indices.data, index_bytes);\n",
              '            print("TRACE indices % % %\\n", storage, vertex_bytes, indices);\n'),
        after("    ID3D12GraphicsCommandList_IASetVertexBuffers(commands, 0, 1, *mesh.vertices);\n",
              '    print("TRACE vertex_buffer 0 %\\n", mesh.storage);\n'),
        *[after(f"            ID3D12GraphicsCommandList_IASetVertexBuffers(commands, 0, 1, *views.{name});\n",
                '            print("TRACE vertex_buffer 0 %\\n", vertices);\n') for name in ("triangles", "rectangles")],
        after("    ID3D12GraphicsCommandList_IASetIndexBuffer(commands, *mesh.indices);\n",
              '    print("TRACE index_buffer % %\\n", mesh.storage,\n'
              '          mesh.indices.BufferLocation - ID3D12Resource_GetGPUVirtualAddress(mesh.storage));\n'),
        (TRIANGLES, TRIANGLES.replace("%", "% 1", 1)),
        after("            ID3D12GraphicsCommandList_DrawInstanced(commands, batch.count * VERTICES_PER_RECTANGLE, 1, first, 0);\n",
              '            print("TRACE vertices % 1\\n", batch.count * VERTICES_PER_RECTANGLE);\n'),
    ],
    VULKAN: [
        after("    memcpy(cast(*u8) mesh.storage.mapped + vertex_bytes, indices.data, index_bytes);\n",
              '    print("TRACE indices % % %\\n", *mesh.storage.mapped, vertex_bytes, indices);\n'),
    ],
}
MESHES = {"BUFFER 848x1": ("lit", "36"), "BUFFER 584x1": ("unlit", "36"), "BUFFER 152x1": ("patch", "6")}
WINDINGS = {"[0, 1, 2, 0, 2, 3]": "ordinary", "[0, 2, 1, 0, 3, 2]": "reversed"}
MARKER = re.compile(r"BEGIN .*|END (?:rejected uploads|failed presentation)")
CALL = re.compile(r"^(?:((?:BEGIN|END|TRACE) [^\n]*)|(vk\w+)\([^\n]*\) returns (?:VkResult )?([^\n]*):)\n((?:[ \t]+[^\n]*\n)*)", re.MULTILINE)
DESTROY = {"vkDestroyImage": "image", "vkDestroyBuffer": "buffer", "vkFreeMemory": "memory", "vkDestroyDescriptorPool": "descriptorPool"}


def stage(probe, output):
    solid_mesh.stage(probe, output)
    for name, changes in PROBES.items():
        path = output / name
        source = path.read_text(encoding="utf-8")
        for anchor, replacement in changes:
            require(source.count(anchor) == 1, f"{name} needs one probe anchor {anchor.strip()!r}, found {source.count(anchor)}")
            source = source.replace(anchor, replacement)
        path.write_text(source, encoding="utf-8")


class Mesh(NamedTuple):
    name: str
    count: str
    index_offset: str = None


class Lighting(Trace):
    def __init__(self):
        super().__init__()
        self.meshes, self.allocated = {}, Counter()

    def create(self, handle, *details):
        super().create(handle, *details)
        if shape := MESHES.get(" ".join(details)):
            kind, count = shape
            self.allocated[kind] += 1
            mesh = Mesh(f"{kind} {self.allocated[kind]}", count)
            self.meshes[self.created] = mesh
            self.history.append(("allocate", mesh.name))

    def allocation(self, handle):
        require(handle in self.live, f"{handle} is not a live mesh")
        serial, details = self.live[handle]
        require(serial in self.meshes, f"{details} is not a mesh")
        return serial

    def indices(self, handle, offset, *order):
        serial = self.allocation(handle)
        mesh = self.meshes[serial]
        require(handle not in self.pending and handle not in self.last_use, f"the index data of {mesh.name} changed after its first use")
        self.meshes[serial] = mesh._replace(name=WINDINGS.get(" ".join(order), mesh.name), index_offset=offset)

    def reset(self, completed, submitted):
        super().reset(completed, submitted)
        self.recording.vertex_buffers, self.recording.index_buffer = {}, None

    def vertex_buffer(self, slot, handle):
        self.use(handle)
        self.commands().vertex_buffers[slot] = handle

    def index_buffer(self, handle, offset):
        self.use(handle)
        mesh = self.meshes[self.allocation(handle)]
        require(offset == mesh.index_offset, f"the index buffer of {mesh.name} starts at byte {offset}, its data at {mesh.index_offset}")
        self.commands().index_buffer = handle, mesh

    def indexed(self, indices, instances):
        commands = self.commands()
        require(commands.index_buffer, "an indexed draw has no index buffer in its command list")
        handle, mesh = commands.index_buffer
        require(handle in commands.vertex_buffers.values(), f"a draw of {mesh.name} has no vertex buffer in its command list")
        require(indices == mesh.count, f"expected {mesh.count} indices for the {mesh.name} mesh, got {indices}")
        require(commands.bound, "an indexed draw has no texture")
        commands.draws.append((mesh.name, int(instances), commands.bound))

    def vertices(self, count, instances):
        require(instances == "1", f"a draw of {count} vertices has {instances} instances")
        self.commands().draws.append(int(count))

    def reach(self, call):
        require(self.history[-1:] != ["BEGIN rejected uploads"], f"a rejected upload reached {call}")


def read_d3d12(trace, log):
    require("\nDirect3D 12 debug layer enabled.\n" in log, "the Direct3D 12 debug layer must be active")
    message = re.search(r"^Direct3D 12 (?:CORRUPTION|ERROR|WARNING|INFO|MESSAGE) .*", log, re.MULTILINE)
    require(not message, message and message.group())
    for line in log.split("\n"):
        if MARKER.fullmatch(line):
            trace.mark(line)
        elif line.startswith("TRACE "):
            trace.reach(line)
            event, *values = line.replace("/", " ").split(" ")[1:]
            getattr(trace, event)(*values)
        elif stopped := SHUTDOWN.fullmatch(line):
            trace.shutdown(*stopped.groups())


class Vulkan:
    def __init__(self, trace):
        self.trace = trace
        self.memory, self.mapped, self.views, self.sets, self.fences = {}, {}, {}, {}, {}

    def allocation(self, handle):
        return handle, self.trace.live.get(handle)

    def follow(self, allocation):
        handle, created = allocation
        require(created and self.trace.live.get(handle) == created, f"{handle} was used after its allocation ended")
        self.trace.use(handle)
        return handle

    def use(self, handle):
        self.trace.use(handle)
        self.follow(self.memory[handle])

    def indices(self, address, offset, *order):
        mapped = self.mapped.get(f"{int(address.replace('_', ''), 16):016X}")
        for buffer, memory in self.memory.items():
            if memory == mapped:
                self.trace.indices(buffer, offset, *order)

    def call(self, name, result, body):
        trace = self.trace

        def value(key):
            return re.search(rf"^\s+{re.escape(key)}:\s+[^=\n]+ = (\S+)", body, re.MULTILINE).group(1)

        if name == "vkCreateImage":
            trace.create(value("pImage"), "TEXTURE2D", f"{value('width')}x{value('height')}")
        elif name == "vkCreateBuffer":
            trace.create(value("pBuffer"), "BUFFER", f"{value('size')}x1")
        elif name == "vkAllocateMemory":
            trace.create(value("pMemory"), "MEMORY", value("allocationSize"))
        elif name in ("vkBindImageMemory", "vkBindBufferMemory"):
            self.memory[value("image" if "Image" in name else "buffer")] = self.allocation(value("memory"))
        elif name == "vkMapMemory":
            self.mapped[value("ppData")] = self.allocation(value("memory"))
        elif name == "vkCreateImageView":
            self.views[value("pView")] = self.allocation(value("image"))
        elif name == "vkCreateDescriptorPool":
            trace.create(value("pDescriptorPool"), "POOL")
        elif name == "vkAllocateDescriptorSets":
            self.sets[value("pDescriptorSets[0]")] = [self.allocation(value("descriptorPool")), (None, None)]
        elif name == "vkUpdateDescriptorSets" and value("imageView").strip("0"):
            self.sets[value("dstSet")][1] = self.views[value("imageView")]
        elif name == "vkBeginCommandBuffer":
            trace.reset(str(trace.fence), str(trace.fence))
        elif name == "vkCmdCopyBufferToImage":
            self.use(value("dstImage"))
            self.use(value("srcBuffer"))
            trace.upload(value("dstImage"), value("srcBuffer"))
        elif name == "vkCmdBindDescriptorSets":
            pool, image = map(self.follow, self.sets[value("pDescriptorSets[0]")])
            self.use(image)
            trace.texture(image)
        elif name == "vkCmdBindVertexBuffers":
            self.use(value("pBuffers[0]"))
            trace.vertex_buffer(value("firstBinding"), value("pBuffers[0]"))
        elif name == "vkCmdBindIndexBuffer":
            self.use(value("buffer"))
            trace.index_buffer(value("buffer"), value("offset"))
        elif name == "vkCmdDrawIndexed":
            require(value("firstIndex") == value("vertexOffset") == value("firstInstance") == "0", "an indexed draw starts past its first index")
            trace.indexed(value("indexCount"), value("instanceCount"))
        elif name == "vkCmdDraw":
            trace.vertices(value("vertexCount"), value("instanceCount"))
        elif name == "vkQueueSubmit":
            require(result == "VK_SUCCESS (0)", f"submission returned {result}")
            trace.execute()
            trace.signal(str(trace.fence + 1))
            self.fences[value("fence")] = trace.fence
        elif name == "vkQueuePresentKHR":
            trace.present("0" if result == "VK_SUCCESS (0)" else result)
        elif name == "vkWaitForFences":
            require(result == "VK_SUCCESS (0)", f"fence wait returned {result}")
            for key in re.findall(r"^\s+pFences\[\d+\]:\s+[^=\n]+ = (\S+)", body, re.MULTILINE):
                if fence := self.fences.pop(key, None):
                    trace.wait(str(fence - 1), str(fence))
                    trace.complete(str(fence))
        elif name in DESTROY:
            handle = value(DESTROY[name])
            require(handle in trace.live or not handle.strip("0") or handle == "NULL", f"{name} destroyed unknown {handle}")
            trace.release(handle, "0")
        elif name == "vkDestroyDevice":
            trace.shutdown(str(trace.fence), str(trace.fence), "0")
            self.fences.clear()


def read_vulkan(trace, log):
    blocks = re.findall(r"Current Validation Enabled:\n((?:\s+- [^\n]+\n)+)", log)
    require(blocks and all(name in block for block in blocks for name in ("Core Checks", "Synchronization", "Object lifetime")),
            f"validation blocks {blocks}")
    problem = re.search(r"Validation (?:Error|Warning|Performance Warning):.*|VUID-\S+|SYNC-HAZARD\S*|UNASSIGNED-\S+", log)
    require(not problem, problem and problem.group())
    renderer = Vulkan(trace)
    for marker, *call in CALL.findall(log):
        if marker.startswith("TRACE indices "):
            trace.reach(marker)
            renderer.indices(*marker.split(" ")[2:])
        elif not marker:
            trace.reach(call[0])
            renderer.call(*call)
        elif MARKER.fullmatch(marker):
            trace.mark(marker)
    sessions = trace.history.count("shutdown")
    require(len(blocks) == log.count("\nvkDestroyInstance(") == sessions, "every validated instance must be destroyed")


def one(name, image):
    return frame((name, 1, image), 6)


def allocate(name):
    return "allocate", name


REJECTED = ["BEGIN rejected uploads", "END rejected uploads"]
GROUPED = frame(("lit 1", 1, 1), 6, ("lit 1", 2, 2), 12)
EVIDENCE = {
    "frames": (2, [
        *REJECTED, allocate("lit 1"), allocate("unlit 1"), copy(1),
        "BEGIN scalar", copy(2), frame(("lit 1", 1, 1), 6, ("lit 1", 1, 2), ("lit 1", 1, 2), 12),
        "BEGIN grouped", GROUPED, "BEGIN culled", GROUPED,
        "BEGIN unlit", one("unlit 1", 1),
        "BEGIN camera", one("lit 1", 1), "BEGIN rotated-scaled", one("lit 1", 1), "BEGIN reflected", one("lit 1", 1),
        "BEGIN split", frame(("lit 1", 1024, 1), ("lit 1", 1, 1), 6),
        "BEGIN split-culled-released", frame(("lit 1", 2, 1), 6),
        allocate("lit 2"), "BEGIN defaults", one("lit 2", 2), copy(3),
        allocate("patch 1"), allocate("patch 2"),
        "BEGIN banked", frame(("reversed", 1, 3), ("reversed", 1, 3), ("ordinary", 1, 3), ("reversed", 1, 3), 6),
        "BEGIN shadow", one("lit 2", 3),
        "BEGIN interleaved", frame(("unlit 1", 2, 3), ("lit 2", 2, 3), ("unlit 1", 1, 3), ("lit 2", 3, 3), 6),
        *REJECTED, allocate("lit 3"), "BEGIN recovered", one("lit 3", 3), "shutdown",
    ]),
    "package": (1, [
        allocate("lit 1"), allocate("unlit 1"), "BEGIN failed presentation", copy(1), "END failed presentation",
        "BEGIN unlit-only", one("unlit 1", 1), "BEGIN recovered", one("lit 1", 1), "shutdown",
    ]),
    "upload": (2, [
        allocate("lit 1"), allocate("unlit 1"), "BEGIN failed presentation", copy(1), "shutdown", "END failed presentation",
        allocate("lit 2"), "BEGIN recovered", copy(2), one("lit 2", 2), "shutdown",
    ]),
}
READERS = {"d3d12": ("Direct3D 12", read_d3d12), "vulkan": ("Vulkan", read_vulkan)}


def check(backend, probe, path):
    log = read_log(path)
    label, read = READERS[backend]
    require(f"\nPASS {label} lighting fixture" in log, "the fixture must pass")
    require(not re.search(r"^BEGIN failed presentation\n(?:(?!END ).*\n)*Rejected ", log, re.MULTILINE),
            "the failed presentation was not marked as ended before its error")
    trace = Lighting()
    read(trace, log)
    trace.finish()
    private, history = EVIDENCE[probe]
    for step, (expected, found) in enumerate(zip_longest(history, trace.history), 1):
        require(found == expected, f"step {step} expected {expected}, found {found}")
    require(private in trace.awaited, "the private white upload finished before the renderer waited")
    print(*trace.history, sep="\n")
    print(f"PASS {probe} on {label}, {trace.executed} submissions, {trace.created} objects")


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description="Compare native lighting work on either Windows renderer with its expected history.")
    actions = parser.add_subparsers(required=True)
    staging = actions.add_parser("stage", help="copy the modules and trace Direct3D 12")
    staging.add_argument("probe", choices=("trace", "upload"))
    staging.add_argument("path", type=Path)
    staging.set_defaults(run=lambda args: stage(args.probe, args.path))
    checking = actions.add_parser("check", help="read a fixture log")
    checking.add_argument("backend", choices=READERS)
    checking.add_argument("probe", choices=EVIDENCE)
    checking.add_argument("path", type=Path)
    checking.set_defaults(run=lambda args: check(args.backend, args.probe, args.path))
    options = parser.parse_args()
    options.run(options)
