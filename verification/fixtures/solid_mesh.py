import argparse
import re
import shutil
from itertools import zip_longest
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
D3D12 = "mrknlib/d3d12/module.jai"
VULKAN = "mrknlib/vulkan/module.jai"
SCENE = [1, 1, 1, 1, "triangles", 1, 1, 1023, 1024, 1024, 1]

STATE = """renderer: Renderer;
solid_gate: *ID3D12Fence;
solid_gate_closed: bool;
"""
HOLD = """    gate_iid := #run guid_from_text(ID3D12Fence_UUID);
    if ID3D12Device_CreateFence(renderer.device, 0, .NONE, *gate_iid, xx *solid_gate) < 0 return "Could not create the solid upload gate.";
    if ID3D12CommandQueue_Wait(renderer.queue, solid_gate, 1) < 0 return "Could not hold the solid upload.";
    solid_gate_closed = true;
"""
OPEN = """        print("TRACE wait %/%\\n", completed, submitted);
        if solid_gate_closed {
            solid_gate_closed = false;
            ID3D12Fence_Signal(solid_gate, 1);
        }
"""
SIGNAL_FAULT = """    if solid_signal_faults {
        solid_signal_faults -= 1;
        print("TRACE signal rejected\\n");
        return failure("Signal probe", cast,trunc(s32) 0x80004005);
    }
"""
UPLOAD = "    error = transfer_texture(texture, .UPLOAD, white, white.count);\n"


def use(handle):
    return f'print("TRACE use %\\n", {handle});\n'


def before(anchor, text):
    return anchor, text + anchor


def after(anchor, text):
    return anchor, anchor + text


TRACE = [
    ("renderer: Renderer;\n", STATE),
    ("    if object Win.IUnknown_Release(xx object);\n",
     '    if object print("TRACE release % %\\n", object, Win.IUnknown_Release(xx object));\n'),
    after('    if hr < 0 return null, failure("CreateCommittedResource", hr);\n',
          '    print("TRACE create % % %x%\\n", resource, desc.Dimension, desc.Width, desc.Height);\n'),
    before("    hr := ID3D12CommandAllocator_Reset(allocator);\n",
           '    print("TRACE reset %/%\\n", ID3D12Fence_GetCompletedValue(fence), submitted);\n'),
    after("    ID3D12CommandQueue_ExecuteCommandLists(queue, 1, *list);\n", '    print("TRACE execute\\n");\n'),
    after("    submitted += 1;\n", '    print("TRACE signal %\\n", submitted);\n'),
    before("        hr := ID3D12Fence_SetEventOnCompletion(fence, submitted, null);\n", OPEN),
    before("    work = .IDLE;\n    collect_images();\n", '    print("TRACE complete %\\n", completed);\n'),
    after("    release(fence);\n", "    release(solid_gate);\n    solid_gate = null;\n"),
    before("            ID3D12GraphicsCommandList_CopyTextureRegion(renderer.commands, *image, 0, 0, 0, *copy, null);\n",
           '            print("TRACE upload % %\\n", texture.image, buffer);\n'),
    after("        heap = replacement;\n", '        print("TRACE create % HEAP %\\n", heap, count);\n'),
    after("        if images.heap ID3D12GraphicsCommandList_SetDescriptorHeaps(commands, 1, *images.heap);\n",
          "        if images.heap " + use("images.heap")),
    after("            ID3D12GraphicsCommandList_SetGraphicsRootDescriptorTable(commands, TEXTURE, texture.binding);\n",
          '            print("TRACE texture %\\n", texture.image);\n'),
    after("            ID3D12GraphicsCommandList_ClearDepthStencilView(commands, depth.view, .DEPTH, 1, 0, 0, null);\n",
          "            " + use("depth.image")),
    after("    address := ID3D12Resource_GetGPUVirtualAddress(vertices);\n", "    " + use("vertices")),
    after("    ID3D12GraphicsCommandList_IASetIndexBuffer(commands, *mesh.indices);\n", "    " + use("mesh.storage")),
    after("        ID3D12GraphicsCommandList_DrawIndexedInstanced(commands, index_count, 1, 0, 0, 0);\n",
          '        print("TRACE indexed % 1\\n", index_count);\n'),
    after("        ID3D12GraphicsCommandList_DrawIndexedInstanced(commands, index_count, count, 0, 0, 0);\n",
          '        print("TRACE indexed % %\\n", index_count, count);\n'),
    after("            ID3D12GraphicsCommandList_DrawInstanced(commands, batch.count * VERTICES_PER_TRIANGLE, 1, first_3d, 0);\n",
          '            print("TRACE vertices %\\n", batch.count * VERTICES_PER_TRIANGLE);\n'),
    after("    hr := IDXGISwapChain_Present(swapchain, 1, 0);\n", '    print("TRACE present %\\n", hr);\n'),
    before(UPLOAD, HOLD),
]


def fault_state(*fields):
    return after("\nrenderer: Renderer;\n", "".join(f"{field};\n" for field in ("solid_fault_fired: bool", *fields)))


def signal_fault(count):
    return [
        fault_state("solid_signal_faults: int"),
        before("    hr := ID3D12CommandQueue_Signal(queue, fence, submitted + 1);\n", SIGNAL_FAULT),
        before(UPLOAD, f"    if !solid_fault_fired solid_signal_faults = {count};\n    solid_fault_fired = true;\n"),
    ]


def upload_fault(status):
    return after(UPLOAD, f"""    if !error && !solid_fault_fired {{
        solid_fault_fired = true;
        return failure("solid texture upload probe", {status});
    }}
""")


PROBES = {
    "trace": ([], []),
    "missing": ([], []),
    "upload": ([fault_state(), upload_fault("cast,trunc(s32) 0x8007000e")],
               [fault_state(), upload_fault(".ERROR_OUT_OF_DEVICE_MEMORY")]),
    "signal": (signal_fault(1), []),
    "deferred": (signal_fault(2), []),
}


def stage(probe, output):
    shutil.copytree(ROOT / "modules", output)
    d3d12, vulkan = PROBES[probe]
    for name, changes in ((D3D12, TRACE + d3d12), (VULKAN, vulkan)):
        path = output / name
        source = path.read_text(encoding="utf-8")
        for anchor, replacement in changes:
            if source.count(anchor) != 1:
                raise SystemExit(f"FAIL {name} needs one probe anchor {anchor.strip()!r}, found {source.count(anchor)}")
            source = source.replace(anchor, replacement)
        path.write_text(source, encoding="utf-8")
    print(f"Prepared the {probe} probe in {output}")


def require(condition, message):
    if not condition:
        raise SystemExit(f"FAIL {message}")


class Submission:
    def __init__(self):
        self.copies, self.draws, self.bound = [], [], None
        self.fence, self.presented, self.complete = 0, False, False


class Trace:
    def __init__(self):
        self.history, self.images, self.awaited = [], {}, set()
        self.executed = self.created = 0
        self.start_session()

    def start_session(self):
        self.live, self.pending, self.last_use = {}, set(), {}
        self.submissions, self.recording = [], None
        self.fence, self.rejected = 0, False

    def commands(self):
        require(self.recording, "work was recorded outside an open command list")
        return self.recording

    def create(self, handle, *details):
        require(handle not in self.live, f"{handle} was created twice")
        self.created += 1
        self.live[handle] = self.created, " ".join(details)

    def use(self, handle):
        require(handle in self.live, f"{handle} was used outside its lifetime")
        self.pending.add(handle)

    def texture(self, handle):
        self.use(handle)
        serial, details = self.live[handle]
        require(serial in self.images, f"a draw sampled {details} before its upload")
        self.commands().bound = self.images[serial]

    def upload(self, image, staging):
        self.use(image)
        self.use(staging)
        serial, details = self.live[image]
        require(details == "TEXTURE2D 1x1", f"unexpected upload to {details}")
        self.commands().copies.append(self.images.setdefault(serial, len(self.images) + 1))

    def indexed(self, indices, instances):
        commands = self.commands()
        require(indices == "6", f"expected six indices, got {indices}")
        require(commands.bound, "an indexed draw has no texture")
        commands.draws.append((int(instances), commands.bound))

    def vertices(self, count):
        require(count == "6", f"expected two triangles, got {count} vertices")
        self.commands().draws.append(("triangles", None))

    def reset(self, completed, submitted):
        require(completed == submitted == str(self.fence) and all(work.complete for work in self.submissions),
                f"commands reset at fence {completed} of {submitted} before earlier work completed")
        require(not self.recording, "commands reset before their execution")
        self.recording = Submission()

    def execute(self):
        commands = self.commands()
        require(commands.copies or commands.draws, "an execution has no upload or draw")
        self.recording = None
        self.executed += 1
        self.submissions.append(commands)
        self.last_use |= dict.fromkeys(self.pending, commands)
        self.pending.clear()
        self.history += [("copy", image) for image in commands.copies]

    def present(self, status):
        require(status == "0", f"presentation returned {status}")
        frame = self.submissions[-1] if self.submissions and not self.recording else None
        require(frame and frame.draws and not frame.presented, "a presentation has no newly executed frame")
        frame.presented = True
        self.history.append(("frame", frame.draws))

    def signal(self, value):
        unsignaled = [work for work in self.submissions if not work.fence]
        require(unsignaled, f"signal {value} has no new submission")
        if value == "rejected":
            self.rejected = True
            self.history.append("signal rejected")
            return
        self.fence += 1
        require(value == str(self.fence), f"expected fence signal {self.fence}, got {value}")
        for work in unsignaled:
            work.fence = self.fence
        if self.rejected:
            self.rejected = False
            self.history.append("signal retried")

    def wait(self, completed, submitted):
        require(submitted == str(self.fence), f"waited for fence {submitted} after signal {self.fence}")
        for work in self.submissions:
            if work.fence > int(completed) and not work.complete:
                self.awaited.update(work.copies)

    def complete(self, value):
        require(value == str(self.fence), f"fence {value} completed after signal {self.fence}")
        for work in self.submissions:
            work.complete = work.fence > 0

    def release(self, handle, references):
        if handle not in self.live:
            return
        last_use = self.last_use.pop(handle, None)
        require(handle not in self.pending and (not last_use or last_use.complete),
                f"released {self.live[handle]} before its last use completed")
        require(references == "0", f"{self.live[handle]} kept {references} references")
        del self.live[handle]

    def mark(self, marker):
        self.require_presented(marker)
        self.history.append(marker)

    def require_presented(self, point):
        require(not self.recording, f"{point} interrupted an unexecuted command list")
        require(all(work.presented for work in self.submissions if work.draws), f"{point} followed an unpresented frame")

    def finish(self):
        self.require_presented("shutdown")
        require(all(work.complete for work in self.submissions), "shutdown left an incomplete submission")
        require(not self.live, f"shutdown left {self.live}")

    def shutdown(self, completed, submitted, references):
        require(completed == submitted == str(self.fence) and references == "0",
                f"unclean shutdown at fence {completed}/{submitted} after signal {self.fence}, device references {references}")
        self.finish()
        self.history.append("shutdown")
        self.start_session()


def copy(image):
    return "copy", image


def frame(*draws):
    return "frame", list(draws)


def scene(image):
    return frame(*[(draw, None if draw == "triangles" else image) for draw in SCENE])


CANCEL = "BEGIN cancel before first solid"
RETIREMENT = "wait", "complete", "release"
SHUTDOWN = re.compile(r"Direct3D 12 shutdown fence (\d+)/(\d+), device references (\d+)")
FAILURE = ["BEGIN failed presentation", copy(1)]
RECOVERY = ["BEGIN retry", copy(2), frame((1, 2)), "shutdown"]
EVIDENCE = {
    "trace": ((2, 5), [
        copy(1), "BEGIN explicit reference", scene(1),
        CANCEL, "END cancel before first solid",
        "BEGIN solid scene culled false", copy(2), scene(2),
        "BEGIN solid scene culled true", scene(2),
        copy(3), copy(4), "BEGIN mixed textures", frame((1, 3), (1, 2), (1, 4)),
        "BEGIN resized frame 0", frame((1, 2)),
        "BEGIN resized frame 1", frame((1, 2)),
        "BEGIN restart", "shutdown",
        "BEGIN restarted frame", copy(5), frame((1, 5)), "shutdown",
    ]),
    "missing": ((1,), [*FAILURE, "END failed presentation", "BEGIN retry", frame((1, 1)), "shutdown"]),
    "upload": ((1, 2), [*FAILURE, "shutdown", "END failed presentation", *RECOVERY]),
    "signal": ((1, 2), [*FAILURE, "signal rejected", "signal retried", "shutdown", "END failed presentation", *RECOVERY]),
    "deferred": ((1, 2), [*FAILURE, "signal rejected", "signal rejected", "END failed presentation",
                          "signal retried", "shutdown", *RECOVERY]),
}


def read_log(path):
    raw = path.read_bytes()
    return raw.decode("utf-16" if raw.startswith((b"\xff\xfe", b"\xfe\xff")) else "utf-8").replace("\r\n", "\n")


def check(probe, path):
    log = read_log(path)
    require("\nDirect3D 12 debug layer enabled.\n" in log, "the Direct3D 12 debug layer must be active")
    message = re.search(r"^Direct3D 12 (?:CORRUPTION|ERROR|WARNING|INFO|MESSAGE) .*", log, re.MULTILINE)
    require(not message, message and message.group())
    require("\nPASS Direct3D 12 solid mesh checks\n" in log, "the fixture must pass")

    trace = Trace()
    for line in log.split("\n"):
        if line.startswith(("BEGIN ", "END ")):
            trace.mark(line)
        elif line.startswith("Rejected "):
            require(trace.history.count("BEGIN failed presentation") == trace.history.count("END failed presentation"),
                    f"the failed presentation was not marked as ended before {line}")
        elif line.startswith("TRACE "):
            event, *values = line.replace("/", " ").split(" ")[1:]
            require(trace.history[-1:] != [CANCEL] or event in RETIREMENT, f"the canceled frame reached {line}")
            getattr(trace, event)(*values)
        elif stopped := SHUTDOWN.fullmatch(line):
            trace.shutdown(*stopped.groups())
    trace.finish()

    private, history = EVIDENCE[probe]
    for step, (expected, found) in enumerate(zip_longest(history, trace.history), 1):
        require(found == expected, f"step {step} expected {expected}, found {found}")
    require(trace.awaited.issuperset(private), "a solid upload finished before the renderer waited")
    print(*trace.history, sep="\n")
    print(f"PASS {probe} probe, {trace.executed} submissions, {trace.created} resources, private images {private}")


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description="Trace solid mesh resources on Direct3D 12 and inject upload failures.")
    parser.add_argument("action", choices=("stage", "check"))
    parser.add_argument("probe", choices=PROBES)
    parser.add_argument("path", type=Path)
    args = parser.parse_args()
    (stage if args.action == "stage" else check)(args.probe, args.path)
