import re

from solid_mesh import SHUTDOWN, follow, reading, require

MARKER = re.compile(r"BEGIN .*|END (?:rejected uploads|failed presentation)")
CALL = re.compile(r"^(?:((?:BEGIN|END|TRACE) [^\n]*)|(vk\w+)\([^\n]*\) returns (?:VkResult )?([^\n]*):)\n((?:[ \t]+[^\n]*\n)*)", re.MULTILINE)
BINDING = re.compile(r"^\s+binding:\s+uint32_t = (\d+)\n\s+stride:[^\n]*\n\s+inputRate:[^\n]* \((\d+)\)$", re.MULTILINE)
ATTRIBUTE = re.compile(r"^\s+location:[^\n]*\n\s+binding:\s+uint32_t = (\d+)$", re.MULTILINE)
SUCCESS = "VK_SUCCESS (0)"
MUST_SUCCEED = {"vkResetCommandBuffer", "vkBeginCommandBuffer", "vkEndCommandBuffer", "vkQueueSubmit", "vkWaitForFences"}
DISCARD = {"vkResetCommandPool", "vkFreeCommandBuffers", "vkDestroyCommandPool"}
UNREAD = re.compile(r"vkCmd(?:Draw|BindVertexBuffers|BindIndexBuffer|SetVertexInput|ExecuteCommands)\w*|vkQueueSubmit\w+")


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
        self.memory, self.mapped, self.fences = {}, {}, {}

    def allocation(self, handle):
        return handle, self.trace.resource(handle)

    def follow(self, command_list, allocation):
        handle, created = allocation
        require(self.trace.live.get(handle) == created, f"{handle} was used after its allocation ended")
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
        elif name == "vkMapMemory":
            self.mapped[value("ppData")] = self.allocation(value("memory"))
        elif name == "vkCreateGraphicsPipelines":
            _, *infos = re.split(r"^\s+pCreateInfos\[\d+\]:", body, flags=re.MULTILINE)
            for pipeline, info in zip(values("pPipelines"), infos, strict=True):
                rates = dict(BINDING.findall(info))
                trace.pipeline(pipeline, *(f"{slot}:{rates[slot]}" for slot in ATTRIBUTE.findall(info)))
        elif name == "vkResetCommandBuffer":
            trace.discard(value("commandBuffer"))
        elif name in DISCARD:
            trace.discard(*trace.recordings)
        elif name == "vkBeginCommandBuffer":
            trace.begin(value("commandBuffer"), "0", None)
        elif name == "vkEndCommandBuffer":
            trace.close(value("commandBuffer"), "0")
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
        elif name == "vkWaitForFences":
            waited = values("pFences")
            require(value("fenceCount") == str(len(waited)), f"a wait for {value('fenceCount')} fences lists {len(waited)}")
            if len(waited) == 1 or value("waitAll") == "1":
                completed = [self.fences.pop(key) for key in waited if key in self.fences]
                if completed:
                    trace.wait(str(min(completed) - 1), str(trace.fence))
                    trace.complete(str(max(completed)))
        elif name == "vkDestroyDevice":
            trace.shutdown(str(trace.fence), str(trace.fence), "0")
            self.fences.clear()
        else:
            require(not UNREAD.fullmatch(name), f"the trace check cannot read {name}")


def read_vulkan(trace, log, reader):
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
