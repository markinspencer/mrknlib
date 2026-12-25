import argparse
import re
from itertools import zip_longest
from pathlib import Path

import solid_mesh
from solid_mesh import D3D12, SHUTDOWN, Trace, after, copy, frame, read_log, require

DRAWS = [
    after("    ID3D12GraphicsCommandList_IASetIndexBuffer(commands, *mesh.indices);\n", '    print("TRACE mesh %\\n", mesh.storage);\n'),
    after("            ID3D12GraphicsCommandList_DrawInstanced(commands, batch.count * VERTICES_PER_RECTANGLE, 1, first, 0);\n",
          '            print("TRACE vertices %\\n", batch.count * VERTICES_PER_RECTANGLE);\n'),
]
MESHES = {"BUFFER 848x1": ("lit", "36"), "BUFFER 584x1": ("unlit", "36"), "BUFFER 152x1": ("patch", "6")}
MARKER = re.compile(r"BEGIN .*|END (?:rejected uploads|failed presentation)")
CALL = re.compile(r"^(?:((?:BEGIN|END) [^\n]*)|(vk\w+)\([^\n]*\) returns (?:VkResult )?([^\n]*):)\n((?:[ \t]+[^\n]*\n)*)", re.MULTILINE)
DESTROY = {"vkDestroyImage": "image", "vkDestroyBuffer": "buffer", "vkFreeMemory": "memory", "vkDestroyDescriptorPool": "descriptorPool"}


def stage(probe, output):
    solid_mesh.stage(probe, output)
    path = output / D3D12
    source = path.read_text(encoding="utf-8")
    for anchor, replacement in DRAWS:
        require(source.count(anchor) == 1, f"{D3D12} needs one probe anchor {anchor.strip()!r}, found {source.count(anchor)}")
        source = source.replace(anchor, replacement)
    path.write_text(source, encoding="utf-8")


class Lighting(Trace):
    def create(self, handle, *details):
        super().create(handle, *details)
        if mesh := MESHES.get(" ".join(details)):
            self.history.append(("allocate", mesh[0]))

    def mesh(self, handle):
        self.use(handle)
        self.drawn = MESHES[self.live[handle][1]]

    def indexed(self, indices, instances):
        commands = self.commands()
        name, count = self.drawn
        require(indices == count, f"expected {count} indices for the {name} mesh, got {indices}")
        require(commands.bound, "an indexed draw has no texture")
        commands.draws.append((name, int(instances), commands.bound))

    def vertices(self, count):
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
        self.memory, self.views, self.sets, self.fences = {}, {}, {}, {}

    def use(self, handle):
        self.trace.use(handle)
        self.trace.use(self.memory[handle])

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
            self.memory[value("image" if "Image" in name else "buffer")] = value("memory")
        elif name == "vkCreateImageView":
            self.views[value("pView")] = value("image")
        elif name == "vkCreateDescriptorPool":
            trace.create(value("pDescriptorPool"), "POOL")
        elif name == "vkAllocateDescriptorSets":
            self.sets[value("pDescriptorSets[0]")] = [value("descriptorPool"), None]
        elif name == "vkUpdateDescriptorSets" and value("imageView").strip("0"):
            self.sets[value("dstSet")][1] = self.views[value("imageView")]
        elif name == "vkBeginCommandBuffer":
            trace.reset(str(trace.fence), str(trace.fence))
        elif name == "vkCmdCopyBufferToImage":
            self.use(value("dstImage"))
            self.use(value("srcBuffer"))
            trace.upload(value("dstImage"), value("srcBuffer"))
        elif name == "vkCmdBindDescriptorSets":
            pool, image = self.sets[value("pDescriptorSets[0]")]
            trace.use(pool)
            self.use(image)
            trace.texture(image)
        elif name == "vkCmdBindVertexBuffers":
            self.use(value("pBuffers[0]"))
        elif name == "vkCmdBindIndexBuffer":
            self.use(value("buffer"))
            trace.mesh(value("buffer"))
        elif name == "vkCmdDrawIndexed":
            trace.indexed(value("indexCount"), value("instanceCount"))
        elif name == "vkCmdDraw":
            trace.vertices(value("vertexCount"))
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
        if not marker:
            trace.reach(call[0])
            renderer.call(*call)
        elif MARKER.fullmatch(marker):
            trace.mark(marker)
    sessions = trace.history.count("shutdown")
    require(len(blocks) == log.count("\nvkDestroyInstance(") == sessions, "every validated instance must be destroyed")


def one(name, image):
    return frame((name, 1, image), 6)


LIT, UNLIT, PATCH = (("allocate", name) for name in ("lit", "unlit", "patch"))
REJECTED = ["BEGIN rejected uploads", "END rejected uploads"]
GROUPED = frame(("lit", 1, 1), 6, ("lit", 2, 2), 12)
EVIDENCE = {
    "frames": (2, [
        *REJECTED, LIT, UNLIT, copy(1),
        "BEGIN scalar", copy(2), frame(("lit", 1, 1), 6, ("lit", 1, 2), ("lit", 1, 2), 12),
        "BEGIN grouped", GROUPED, "BEGIN culled", GROUPED,
        "BEGIN unlit", one("unlit", 1),
        "BEGIN camera", one("lit", 1), "BEGIN rotated-scaled", one("lit", 1), "BEGIN reflected", one("lit", 1),
        "BEGIN split", frame(("lit", 1024, 1), ("lit", 1, 1), 6),
        "BEGIN split-culled-released", frame(("lit", 2, 1), 6),
        LIT, "BEGIN defaults", one("lit", 2), copy(3),
        PATCH, PATCH, "BEGIN banked", frame(*[("patch", 1, 3)] * 4, 6),
        "BEGIN shadow", one("lit", 3),
        "BEGIN interleaved", frame(("unlit", 2, 3), ("lit", 2, 3), ("unlit", 1, 3), ("lit", 3, 3), 6),
        *REJECTED, LIT, "BEGIN recovered", one("lit", 3), "shutdown",
    ]),
    "package": (1, [
        LIT, UNLIT, "BEGIN failed presentation", copy(1), "END failed presentation",
        "BEGIN unlit-only", one("unlit", 1), "BEGIN recovered", one("lit", 1), "shutdown",
    ]),
    "upload": (2, [
        LIT, UNLIT, "BEGIN failed presentation", copy(1), "shutdown", "END failed presentation",
        LIT, "BEGIN recovered", copy(2), one("lit", 2), "shutdown",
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
