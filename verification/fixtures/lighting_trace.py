import argparse
import re
from collections import Counter
from itertools import zip_longest
from pathlib import Path
from typing import NamedTuple

import solid_mesh
from solid_mesh import SHUTDOWN, Trace, after, before, copy, follow, frame, read_log, reading, require

INDICES = 'print("TRACE indices % % %\\n", *mesh.storage.mapped, vertex_bytes, indices);\n'
UPLOAD = [
    after("    copy_mesh_vertices(mesh.storage.mapped, vertices, lit);\n",
          '    print("TRACE mesh_vertices % 0\\n", *mesh.storage.mapped);\n'),
    after("    memcpy(cast(*u8) mesh.storage.mapped + vertex_bytes, indices.data, index_bytes);\n", "    " + INDICES),
]
BIND = {
    "d3d12": ("    ID3D12GraphicsCommandList_IASetVertexBuffers(commands, 0, 1, *mesh.vertices);\n",
              "    ID3D12GraphicsCommandList_IASetIndexBuffer(commands, *mesh.indices);\n"),
    "vulkan": ("            vkCmdBindVertexBuffers(commands, 2, 1, *mesh.storage.buffer, *offset);\n",
               "            vkCmdBindIndexBuffer(commands, mesh.storage.buffer, mesh.index_offset, .UINT32);\n"),
}
REBOUND = {
    "d3d12": [before(BIND["d3d12"][0], """    other := mesh;
    for *candidate: renderer.meshes if candidate.storage && candidate != mesh other = candidate;
    ID3D12GraphicsCommandList_IASetIndexBuffer(commands, *other.indices);
    ID3D12GraphicsCommandList_IASetVertexBuffers(commands, 0, 1, *other.vertices);
"""), after(BIND["d3d12"][1], """    pair := D3D12_VERTEX_BUFFER_VIEW.[mesh.vertices, instance_view.*];
    ID3D12GraphicsCommandList_IASetVertexBuffers(commands, 0, 2, pair.data);
    unread := D3D12_VERTEX_BUFFER_VIEW.[other.vertices, mesh.vertices];
    ID3D12GraphicsCommandList_IASetVertexBuffers(commands, 7, 2, unread.data);
""")],
    "vulkan": [before(BIND["vulkan"][0], """            other := mesh;
            for *candidate: renderer.meshes if candidate.storage.buffer && candidate != mesh other = candidate;
            vkCmdBindIndexBuffer(commands, other.storage.buffer, other.index_offset, .UINT32);
            vkCmdBindVertexBuffers(commands, 2, 1, *other.storage.buffer, *offset);
"""), after(BIND["vulkan"][1], """            starts: [2] VkDeviceSize;
            if triangles.count starts[0] = xx (rectangles.count * size_of(Rectangle));
            pair := VkBuffer.[upload.buffer, mesh.storage.buffer];
            vkCmdBindVertexBuffers(commands, 1, 2, pair.data, starts.data);
            unread := VkBuffer.[other.storage.buffer, mesh.storage.buffer];
            vkCmdBindVertexBuffers(commands, 7, 2, unread.data, starts.data);
""")],
}
CROSSED = {
    "d3d12": [after(BIND["d3d12"][1], """    for *candidate: renderer.meshes {
        if candidate == mesh || mesh.indices.SizeInBytes != 6 * size_of(u32) || candidate.indices.SizeInBytes != 6 * size_of(u32) continue;
        ID3D12GraphicsCommandList_IASetVertexBuffers(commands, 0, 1, *candidate.vertices);
    }
""")],
    "vulkan": [after(BIND["vulkan"][1], """            for *candidate: renderer.meshes {
                if candidate == mesh || mesh.index_count != 6 || candidate.index_count != 6 continue;
                vkCmdBindVertexBuffers(commands, 2, 1, *candidate.storage.buffer, *offset);
            }
""")],
}


def zeroed(marker, mapped):
    return after(marker, f"""    if last_mesh_id == 5 {{
        zeros := NewArray(indices.count, u32);
        memcpy(cast(*u8) {mapped} + vertex_bytes, zeros.data, index_bytes);
        {marker.replace(" indices);", " zeros);")}    }}
""")


PROBES = {
    "trace": ([], []),
    "upload": solid_mesh.PROBES["upload"],
    "rebound": (REBOUND["d3d12"], REBOUND["vulkan"]),
    "crossed": (CROSSED["d3d12"], CROSSED["vulkan"]),
    "zeroed": ([zeroed(solid_mesh.INDICES, "mapped")], [zeroed(INDICES, "mesh.storage.mapped")]),
}
MESHES = {"BUFFER 848x1": ("lit", "36"), "BUFFER 584x1": ("unlit", "36"), "BUFFER 152x1": ("patch", "6")}
WINDINGS = {(0, 1, 2, 0, 2, 3): "ordinary", (0, 2, 1, 0, 3, 2): "reversed"}
MARKER = re.compile(r"BEGIN .*|END (?:rejected uploads|failed presentation)")
CALL = re.compile(r"^(?:((?:BEGIN|END|TRACE) [^\n]*)|(vk\w+)\([^\n]*\) returns (?:VkResult )?([^\n]*):)\n((?:[ \t]+[^\n]*\n)*)", re.MULTILINE)
BINDING = re.compile(r"^\s+binding:\s+uint32_t = (\d+)\n\s+stride:[^\n]*\n\s+inputRate:[^\n]* \((\d+)\)$", re.MULTILINE)
ATTRIBUTE = re.compile(r"^\s+location:[^\n]*\n\s+binding:\s+uint32_t = (\d+)$", re.MULTILINE)
SUCCESS = "VK_SUCCESS (0)"
MUST_SUCCEED = {"vkResetCommandBuffer", "vkBeginCommandBuffer", "vkEndCommandBuffer", "vkQueueSubmit", "vkWaitForFences"}
DISCARD = {"vkResetCommandPool", "vkFreeCommandBuffers", "vkDestroyCommandPool"}
UNREAD = re.compile(r"vkCmd(?:Draw|BindVertexBuffers|BindIndexBuffer|SetVertexInput|ExecuteCommands)\w*|vkQueueSubmit\w+")
DESTROY = {"vkDestroyImage": "image", "vkDestroyBuffer": "buffer", "vkFreeMemory": "memory", "vkDestroyDescriptorPool": "descriptorPool"}


def stage(probe, output):
    d3d12, vulkan = PROBES[probe]
    solid_mesh.stage(output, d3d12, UPLOAD + vulkan)


class Mesh(NamedTuple):
    kind: str
    name: str
    count: str


class Lighting(Trace):
    def __init__(self):
        super().__init__()
        self.surfaces, self.allocated = {}, Counter()

    def create(self, handle, kind, extent="", address="0"):
        super().create(handle, kind, extent, address)
        if shape := MESHES.get(self.live[handle].details):
            kind, count = shape
            self.allocated[kind] += 1
            mesh = Mesh(kind, f"{kind} {self.allocated[kind]}", count)
            self.surfaces[self.created] = mesh
            self.history.append(("allocate", mesh.name))

    def mesh_draw(self, serial, count, instances, image):
        require(serial in self.surfaces, f"resource {serial} is not a mesh of the scene")
        kind, name, expected = self.surfaces[serial]
        require(count == expected, f"expected {expected} indices for the {name} mesh, got {count}")
        if kind == "patch":
            order = self.meshes[serial].order
            name = WINDINGS.get(order, f"patch with indices {list(order)}")
        return name, instances, image

    def triangle_draw(self, count):
        return int(count)

    def reach(self, call):
        require(self.history[-1:] != ["BEGIN rejected uploads"], f"a rejected upload reached {call}")


def read_d3d12(trace, log, accepted=()):
    require("Direct3D 12 debug layer enabled." in log.split("\n"), "the Direct3D 12 debug layer must be active")
    messages = re.findall(r"^Direct3D 12 (?:CORRUPTION|ERROR|WARNING|INFO|MESSAGE) .*", log, re.MULTILINE)
    message = next((message for message in messages if not message.startswith(accepted)), None)
    require(not message, message)
    for line in log.split("\n"):
        if MARKER.fullmatch(line):
            trace.mark(line)
        elif line.startswith("TRACE"):
            trace.reach(line)
            follow(trace, line)
        elif stopped := SHUTDOWN.fullmatch(line):
            trace.shutdown(*stopped.groups())


class Vulkan:
    def __init__(self, trace):
        self.trace = trace
        self.memory, self.mapped, self.views, self.sets, self.fences = {}, {}, {}, {}, {}

    def allocation(self, handle):
        return handle, self.trace.live.get(handle)

    def follow(self, command_list, allocation):
        handle, created = allocation
        require(created and self.trace.live.get(handle) == created, f"{handle} was used after its allocation ended")
        self.trace.use(command_list, handle)
        return handle

    def use(self, command_list, handle):
        self.trace.use(command_list, handle)
        self.follow(command_list, self.memory[handle])

    def unique_address(self):
        return str((self.trace.created + 1) << 64)

    def address(self, command_list, buffer, offset):
        if not buffer.strip("0") or buffer == "NULL":
            return "0"
        self.use(command_list, buffer)
        return str(self.trace.live[buffer].addresses.start + int(offset))

    def write(self, event, address, *values):
        mapped = self.mapped.get(f"{int(address.replace('_', ''), 16):016X}")
        buffers = [buffer for buffer, memory in self.memory.items() if mapped and memory == mapped]
        require(buffers, f"mesh data was written to {address}, which maps no live buffer")
        for buffer in buffers:
            getattr(self.trace, event)(buffer, *values)

    def call(self, name, result, body):
        trace = self.trace

        def value(key):
            found = re.search(rf"^\s+{re.escape(key)}:\s+[^=\n]+ = (\S+)", body, re.MULTILINE)
            require(found, f"{name} has no {key}")
            return found.group(1)

        def values(key):
            return re.findall(rf"^\s+{re.escape(key)}\[\d+\]:\s+[^=\n]+ = (\S+)", body, re.MULTILINE)

        require(name not in MUST_SUCCEED or result == SUCCESS, f"{name} returned {result}")
        command_list = value("commandBuffer") if name.startswith("vkCmd") else None
        if command_list:
            trace.recording(command_list)
        if name == "vkCreateImage":
            trace.create(value("pImage"), "TEXTURE2D", f"{value('width')}x{value('height')}")
        elif name == "vkCreateBuffer":
            trace.create(value("pBuffer"), "BUFFER", f"{value('size')}x1", self.unique_address())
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
        elif name == "vkCreateGraphicsPipelines":
            _, *infos = re.split(r"^\s+pCreateInfos\[\d+\]:", body, flags=re.MULTILINE)
            for pipeline, info in zip(values("pPipelines"), infos, strict=True):
                rates = dict(BINDING.findall(info))
                trace.pipeline(pipeline, *(f"{slot}:{rates[slot]}" for slot in ATTRIBUTE.findall(info)))
        elif name == "vkDestroyPipeline":
            trace.release(value("pipeline"), "0")
        elif name == "vkResetCommandBuffer":
            trace.discard(value("commandBuffer"))
        elif name in DISCARD:
            trace.discard(*trace.recordings)
        elif name == "vkBeginCommandBuffer":
            trace.begin(value("commandBuffer"), "0", None)
        elif name == "vkEndCommandBuffer":
            trace.close(value("commandBuffer"), "0")
        elif name == "vkCmdCopyBufferToImage":
            self.use(command_list, value("dstImage"))
            self.use(command_list, value("srcBuffer"))
            trace.upload(command_list, value("dstImage"), value("srcBuffer"))
        elif name == "vkCmdBindDescriptorSets":
            pool, image = self.sets[value("pDescriptorSets[0]")]
            self.follow(command_list, pool)
            image = self.follow(command_list, image)
            self.use(command_list, image)
            trace.texture(command_list, image)
        elif name == "vkCmdBindPipeline":
            if value("pipelineBindPoint") == "VK_PIPELINE_BIND_POINT_GRAPHICS":
                trace.select(command_list, value("pipeline"))
        elif name == "vkCmdBindVertexBuffers":
            buffers, offsets = values("pBuffers"), values("pOffsets")
            require(value("bindingCount") == str(len(buffers)) == str(len(offsets)),
                    f"a call binds {value('bindingCount')} vertex buffers but lists {len(buffers)} with {len(offsets)} offsets")
            addresses = [self.address(command_list, *entry) for entry in zip(buffers, offsets)]
            trace.vertex_buffers(command_list, value("firstBinding"), *addresses)
        elif name == "vkCmdBindIndexBuffer":
            trace.index_buffer(command_list, self.address(command_list, value("buffer"), value("offset")))
        elif name == "vkCmdDrawIndexed":
            trace.indexed(command_list, *map(value, ("indexCount", "instanceCount", "firstIndex", "vertexOffset", "firstInstance")))
        elif name == "vkCmdDraw":
            trace.vertices(command_list, *map(value, ("vertexCount", "instanceCount", "firstVertex", "firstInstance")))
        elif name == "vkQueueSubmit":
            submitted = values("pCommandBuffers")
            counts = [int(count) for count in re.findall(r"^\s+commandBufferCount:\s+uint32_t = (\d+)$", body, re.MULTILINE)]
            require(value("submitCount") == str(len(counts)) and sum(counts) == len(submitted),
                    f"{value('submitCount')} submissions with {counts} command buffers list {submitted}")
            trace.execute(*submitted)
            trace.signal(str(trace.fence + 1))
            self.fences[value("fence")] = trace.fence
        elif name == "vkQueuePresentKHR":
            trace.present("0" if result == SUCCESS else result)
        elif name == "vkWaitForFences":
            waited = values("pFences")
            require(value("fenceCount") == str(len(waited)), f"a wait for {value('fenceCount')} fences lists {len(waited)}")
            if len(waited) == 1 or value("waitAll") == "1":
                completed = [self.fences.pop(key) for key in waited if key in self.fences]
                if completed:
                    trace.wait(str(min(completed) - 1), str(trace.fence))
                    trace.complete(str(max(completed)))
        elif name in DESTROY:
            handle = value(DESTROY[name])
            require(handle in trace.live or not handle.strip("0") or handle == "NULL", f"{name} destroyed unknown {handle}")
            trace.release(handle, "0")
        elif name == "vkDestroyDevice":
            trace.shutdown(str(trace.fence), str(trace.fence), "0")
            self.fences.clear()
        else:
            require(not UNREAD.fullmatch(name), f"the trace check cannot read {name}")


def read_vulkan(trace, log, reader=Vulkan):
    blocks = re.findall(r"Current Validation Enabled:\n((?:\s+- [^\n]+\n)+)", log)
    require(blocks and all(name in block for block in blocks for name in ("Core Checks", "Synchronization", "Object lifetime")),
            f"validation blocks {blocks}")
    problem = re.search(r"Validation (?:Error|Warning|Performance Warning):.*|VUID-\S+|SYNC-HAZARD\S*|UNASSIGNED-\S+", log)
    require(not problem, problem and problem.group())
    renderer = reader(trace)
    for marker, *call in CALL.findall(log):
        if marker.startswith("TRACE "):
            trace.reach(marker)
            with reading(marker):
                renderer.write(*marker.split(" ")[1:])
        elif not marker:
            trace.reach(call[0])
            with reading(call[0]):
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
    staging = actions.add_parser("stage", help="copy the modules and trace their native work")
    staging.add_argument("probe", choices=PROBES)
    staging.add_argument("path", type=Path)
    staging.set_defaults(run=lambda args: stage(args.probe, args.path))
    checking = actions.add_parser("check", help="read a fixture log")
    checking.add_argument("backend", choices=READERS)
    checking.add_argument("probe", choices=EVIDENCE)
    checking.add_argument("path", type=Path)
    checking.set_defaults(run=lambda args: check(args.backend, args.probe, args.path))
    options = parser.parse_args()
    options.run(options)
