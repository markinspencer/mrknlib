import argparse
import re
import shutil
from contextlib import contextmanager
from dataclasses import dataclass
from itertools import zip_longest
from pathlib import Path
from typing import NamedTuple

ROOT = Path(__file__).resolve().parents[2]
CALLS = Path(__file__).with_name("d3d12_calls.jai")
UNTRACED = re.compile(r"\.vtable\.|\bID3D12GraphicsCommandList_(?:ClearState|ExecuteBundle|ExecuteIndirect)\b")
D3D12 = "mrknlib/d3d12/module.jai"
VULKAN = "mrknlib/vulkan/module.jai"
SCENE = [1, 1, 1, 1, "triangles", 1, 1, 1023, 1024, 1024, 1]
PER_VERTEX = "0"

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
UPLOAD = "    if !error error = transfer_texture(texture, .UPLOAD, .{texture.layers, sides.data});\n"
VK_UPLOAD = "    if !error error = transfer_texture(texture, .UPLOAD, .{texture.layers * size_of([4] u8), xx pixels.data}, size_of([4] u8));\n"
COPY = "            if heap == .UPLOAD ID3D12GraphicsCommandList_CopyTextureRegion(renderer.commands, *image, x, y, 0, *copy, null);\n"
BIND = "    ID3D12GraphicsCommandList_SetGraphicsRootDescriptorTable(commands, TEXTURE, wanted.texture);\n"
INDICES = 'print("TRACE indices % % %\\n", storage, vertex_bytes, indices);\n'


def use(handle):
    return f'print("TRACE use % %\\n", commands, {handle});\n'


def before(anchor, text):
    return anchor, text + anchor


def after(anchor, text):
    return anchor, anchor + text


TRACE = [
    ("renderer: Renderer;\n", STATE),
    ("    if object Win.IUnknown_Release(xx object);\n",
     '    if object print("TRACE release % %\\n", object, Win.IUnknown_Release(xx object));\n'),
    after('    if hr < 0 return null, failure("CreateCommittedResource", hr);\n',
          '    print("TRACE create % % %x% %\\n", resource, desc.Dimension, desc.Width, desc.Height,\n'
          '          ifx desc.Dimension == .BUFFER then ID3D12Resource_GetGPUVirtualAddress(resource) else 0);\n'),
    before("    hr := ID3D12CommandAllocator_Reset(allocator);\n",
           '    print("TRACE reset %/%\\n", ID3D12Fence_GetCompletedValue(fence), submitted);\n'),
    after("    submitted += 1;\n", '    print("TRACE signal %\\n", submitted);\n'),
    before("        hr := ID3D12Fence_SetEventOnCompletion(fence, submitted, null);\n", OPEN),
    before("    work = .IDLE;\n    collect_images();\n", '    print("TRACE complete %\\n", completed);\n'),
    after("    release(fence);\n", "    release(solid_gate);\n    solid_gate = null;\n"),
    before(COPY,
           '            if heap == .UPLOAD print("TRACE upload % % %\\n", renderer.commands, texture.image, buffer);\n'),
    after("        heap = replacement;\n", '        print("TRACE create % HEAP %\\n", heap, count);\n'),
    after("        ID3D12GraphicsCommandList_SetDescriptorHeaps(commands, ifx images.heap then 2 else 1, heaps.data);\n",
          "        if images.heap " + use("images.heap")),
    after(BIND,
          '    print("TRACE texture % %\\n", commands, texture.image);\n'),
    after("        if batch.clear_depth ID3D12GraphicsCommandList_ClearDepthStencilView(commands, depth.view, .DEPTH, 1, 0, 0, null);\n",
          "        if batch.clear_depth " + use("depth.image")),
    after("    hr := IDXGISwapChain_Present(swapchain, waits, ifx tearing && !waits then DXGI_PRESENT_ALLOW_TEARING else 0);\n", '    print("TRACE present %\\n", hr);\n'),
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


def upload_fault(status, upload=UPLOAD):
    return after(upload, f"""    if !error && !solid_fault_fired {{
        solid_fault_fired = true;
        return failure("solid texture upload probe", {status});
    }}
""")


PROBES = {
    "trace": ([], []),
    "missing": ([], []),
    "upload": ([fault_state(), upload_fault("cast,trunc(s32) 0x8007000e")],
               [fault_state(), upload_fault(".ERROR_OUT_OF_DEVICE_MEMORY", VK_UPLOAD)]),
    "signal": (signal_fault(1), []),
    "deferred": (signal_fault(2), []),
}


def require(condition, message):
    if not condition:
        raise SystemExit(f"FAIL {message}")


def trace_calls(source):
    untraced = UNTRACED.search(source)
    require(not untraced, untraced and f"{D3D12} binds or draws through untraced {untraced.group()!r}")
    calls = CALLS.read_text(encoding="utf-8")
    names = "|".join(re.findall(r"^traced_(\w+) ::", calls, re.MULTILINE))
    return re.sub(rf"\b(?:{names})\b", r"traced_\g<0>", source)


def stage(output, d3d12, vulkan):
    shutil.copytree(ROOT / "modules", output)
    for name, changes in ((D3D12, TRACE + d3d12), (VULKAN, vulkan)):
        main = output / name
        sources = {p: p.read_text(encoding="utf-8") for p in main.parent.glob("*.jai")}
        for anchor, replacement in changes:
            count = sum(source.count(anchor) for source in sources.values())
            require(count == 1, f"{name} needs one probe anchor {anchor.strip()!r}, found {count}")
            for path in sources:
                sources[path] = sources[path].replace(anchor, replacement)
        if name == D3D12:
            sources = {path: trace_calls(source) for path, source in sources.items()}
            sources[main] += "\n#scope_module\n" + CALLS.read_text(encoding="utf-8")
        else:
            sources[main] += """
#scope_module
trace_mesh_source :: inline () -> *void {
    return *renderer.mesh_staging.mapped;
}
"""
        for path, source in sources.items():
            path.write_text(source, encoding="utf-8")
    staging = output / "mrknlib/mesh_staging.jai"
    anchor = "        put_array(place, buffer, .{amount * step, data.data + first});\n"
    source = staging.read_text(encoding="utf-8")
    require(source.count(anchor) == 1, "cannot locate staged mesh arrays")
    staging.write_text(source.replace(anchor, anchor + """        if buffer == .INDICES {
            indices: [] u32 = .{amount, xx place};
            start := place - renderer.mesh_staging.mapped - offset;
            print("TRACE staged % % % % % %\\n", trace_mesh_source(), renderer.commands, cast(*void) mesh_destination(mesh),
                  start, offset, indices);
        }
"""), encoding="utf-8")
    print(f"Prepared traced modules in {output}")


@contextmanager
def reading(line):
    try:
        yield
    except (AttributeError, IndexError, KeyError, TypeError, ValueError) as error:
        raise SystemExit(f"FAIL cannot read {line!r}, {type(error).__name__}: {error}") from error


class Resource(NamedTuple):
    serial: int
    details: str
    addresses: range


class Mesh_Data(NamedTuple):
    vertices: int = None
    indices: int = None
    order: tuple = ()


class Recording:
    def __init__(self):
        self.pipeline, self.vertex_buffers, self.repeated, self.index_buffer, self.bound = None, {}, set(), 0, None
        self.copies, self.draws, self.used, self.closed = [], [], set(), False
        self.fence, self.presented, self.complete = 0, False, False


@dataclass
class StagedMesh:
    commands: str
    source: Resource
    span: range
    indices: int
    order: tuple
    copy: Recording = None


class Trace:
    def __init__(self):
        self.history, self.images, self.meshes, self.awaited = [], {}, {}, set()
        self.executed = self.created = 0
        self.start_session()

    def start_session(self):
        self.live, self.last_use, self.layouts = {}, {}, {}
        self.staging = {}
        self.submissions, self.recordings = [], {}
        self.fence, self.rejected = 0, False

    def recording(self, command_list):
        recording = self.recordings.get(command_list)
        require(recording and not recording.closed, f"work was recorded outside an open command list, on {command_list}")
        return recording

    def create(self, handle, kind, extent="", address="0"):
        require(handle not in self.live, f"{handle} was created twice")
        self.created += 1
        start = int(address)
        size = int(extent.split("x")[0]) if start else 0
        self.live[handle] = Resource(self.created, f"{kind} {extent}".strip(), range(start, start + size))

    def use(self, command_list, handle):
        require(handle in self.live, f"{handle} was used outside its lifetime")
        self.recording(command_list).used.add(handle)

    def texture(self, command_list, handle):
        self.use(command_list, handle)
        serial, details, _ = self.live[handle]
        require(serial in self.images, f"a draw sampled {details} before its upload")
        self.recording(command_list).bound = self.images[serial]

    def upload(self, command_list, image, staging):
        self.use(command_list, image)
        self.use(command_list, staging)
        serial, details, _ = self.live[image]
        require(details == "TEXTURE2D 1x1", f"unexpected upload to {details}")
        self.recording(command_list).copies.append(self.images.setdefault(serial, len(self.images) + 1))

    def write_mesh(self, handle, **data):
        require(handle in self.live, f"mesh data was written to {handle} outside its lifetime")
        serial, details, _ = self.live[handle]
        require(handle not in self.last_use and all(handle not in work.used for work in self.recordings.values()),
                f"the mesh data of {details} changed after its first use")
        self.meshes[serial] = self.meshes.get(serial, Mesh_Data())._replace(**data)

    def staged(self, source, commands, target, start, offset, *order):
        indices = tuple(int(index.strip("[,]")) for index in order)
        span = range(int(start), int(start) + int(offset) + 4 * len(indices))
        require(source in self.live and target in self.live, "mesh staged outside its buffer lifetime")
        buffer, mesh = self.live[source], self.live[target]
        require(0 <= span.start < span.stop <= len(buffer.addresses), "mesh staging write outside the source buffer")
        for serial, previous in self.staging.items():
            if previous.source != buffer or span.stop <= previous.span.start or span.start >= previous.span.stop:
                continue
            if previous.copy:
                require(previous.copy.complete, "mesh staging overwritten before its copy completed")
            else:
                require(serial == mesh.serial, "mesh staging overwrote another pending mesh")
        self.staging[mesh.serial] = StagedMesh(commands, buffer, span, int(offset), indices)

    def mesh_copy(self, command_list, source, target, start, destination, size):
        require(target in self.live, "mesh copy to a buffer outside its lifetime")
        staged = self.staging.get(self.live[target].serial)
        require(staged, "mesh copy to a buffer without staged data")
        require(not staged.copy, "repeated mesh copy")
        require(command_list == staged.commands, "mesh copy on the wrong command list")
        require(self.live.get(source) == staged.source, "mesh copy from the wrong source buffer")
        require(int(start) == staged.span.start, "mesh copy from the wrong staging offset")
        require(destination == "0", "mesh copy to the wrong destination offset")
        require(int(size) == len(staged.span), "incomplete mesh transfer")
        staged.copy = self.recording(command_list)
        self.write_mesh(target, vertices=0, indices=staged.indices, order=staged.order)
        self.use(command_list, source)
        self.use(command_list, target)

    def mesh_vertices(self, handle, offset):
        self.write_mesh(handle, vertices=int(offset))

    def indices(self, handle, offset, *order):
        self.write_mesh(handle, indices=int(offset), order=tuple(int(index.strip("[,]")) for index in order))

    def pipeline(self, handle, *elements):
        self.create(handle, "PIPELINE")
        self.layouts[handle] = {int(slot): rate for slot, rate in (element.split(":") for element in elements)}

    def select(self, command_list, pipeline):
        self.use(command_list, pipeline)
        self.recording(command_list).pipeline = pipeline

    def vertex_buffers(self, command_list, first, *addresses):
        require(addresses, "a call binds no vertex buffers")
        recording, bound = self.recording(command_list), dict(enumerate(map(int, addresses), int(first)))
        recording.vertex_buffers |= bound
        recording.repeated -= bound.keys()

    def repeated(self, command_list, slot):
        self.recording(command_list).repeated.add(int(slot))

    def index_buffer(self, command_list, address):
        self.recording(command_list).index_buffer = int(address)

    def locate(self, command_list, address):
        handle = next((handle for handle, resource in self.live.items() if address in resource.addresses), None)
        require(handle, f"a draw reads address {address:#x}, which no live buffer holds")
        self.use(command_list, handle)
        serial, details, addresses = self.live[handle]
        return serial, details, address - addresses.start

    def read_vertices(self, command_list):
        recording = self.recording(command_list)
        require(recording.pipeline in self.layouts, "a draw has no live pipeline")
        sources = []
        for slot, rate in self.layouts[recording.pipeline].items():
            address = recording.vertex_buffers.get(slot)
            require(address, f"a draw has no vertex buffer at slot {slot}, which its pipeline reads")
            source = self.locate(command_list, address)
            if rate == PER_VERTEX and slot not in recording.repeated:
                sources.append(source)
        require(sources, "a draw reads no vertices")
        return sources

    def indexed(self, command_list, count, instances, first_index, first_vertex, first_instance):
        recording = self.recording(command_list)
        sources = self.read_vertices(command_list)
        require(recording.index_buffer, "an indexed draw has no index buffer in its command list")
        serial, details, start = self.locate(command_list, recording.index_buffer)
        staged = self.staging.get(serial)
        if staged:
            require(staged.copy, "draw before the staged mesh was copied")
            require(staged.copy is recording or staged.copy in self.submissions, "draw before the mesh copy was submitted")
        mesh = self.meshes.get(serial, Mesh_Data())
        require(mesh.order, f"a draw takes indices from {details}, which holds none")
        require(start == mesh.indices, f"the index buffer of {details} starts at byte {start}, its data at {mesh.indices}")
        for other, kind, offset in sources:
            require((other, offset) == (serial, mesh.vertices),
                    f"a draw takes indices from resource {serial}, {details}, but vertices from resource {other}, {kind}, at byte {offset}")
        starts = int(first_index), int(first_vertex), int(first_instance)
        require(not any(starts), f"an indexed draw starts past its first index, vertex or instance, at {starts}")
        require(int(count) == len(mesh.order), f"a draw of {count} indices reads a mesh that holds {len(mesh.order)}")
        require(all(len(set(mesh.order[corner:corner + 3])) == 3 for corner in range(0, len(mesh.order), 3)),
                f"the index data {list(mesh.order)} has a triangle without three different vertices")
        require(recording.bound, "an indexed draw has no texture")
        recording.draws.append(self.mesh_draw(serial, count, int(instances), recording.bound))

    def mesh_draw(self, serial, count, instances, image):
        require(count == "6", f"expected six indices, got {count}")
        return instances, image

    def vertices(self, command_list, count, instances, first_vertex, first_instance):
        for serial, details, _ in self.read_vertices(command_list):
            require(serial not in self.meshes, f"a draw without indices reads the mesh in {details}")
        require(int(first_vertex) >= 0 and int(first_instance) == 0, f"a draw starts at vertex {first_vertex}, instance {first_instance}")
        require(instances == "1", f"a draw of {count} vertices has {instances} instances")
        self.recording(command_list).draws.append(self.triangle_draw(count))

    def triangle_draw(self, count):
        require(count == "6", f"expected two triangles, got {count} vertices")
        return "triangles", None

    def discard(self, *command_lists):
        require(all(work.complete for work in self.submissions), "commands reset before earlier work completed")
        require(not self.recordings.keys() & set(command_lists), "commands reset before their execution")

    def reset(self, completed, submitted):
        require(completed == submitted == str(self.fence), f"commands reset at fence {completed} of {submitted} after signal {self.fence}")
        self.discard(*self.recordings)

    def begin(self, command_list, status, pipeline):
        require(status == "0", f"opening {command_list} returned {status}")
        self.discard(command_list)
        self.recordings[command_list] = Recording()
        if pipeline not in (None, "null"):
            self.select(command_list, pipeline)

    def close(self, command_list, status):
        require(status == "0", f"closing {command_list} returned {status}")
        if command_list in self.recordings:
            self.recording(command_list).closed = True

    def execute(self, *command_lists):
        require(command_lists, "an execution has no command list")
        for command_list in command_lists:
            recording = self.recordings.pop(command_list, None)
            require(recording and recording.closed, f"an execution of {command_list} has no closed recording")
            require(recording.copies or recording.draws, "an execution has no upload or draw")
            self.executed += 1
            self.submissions.append(recording)
            self.last_use |= dict.fromkeys(recording.used, recording)
            self.history += [("copy", image) for image in recording.copies]

    def present(self, status):
        require(status == "0", f"presentation returned {status}")
        frame = self.submissions[-1] if self.submissions and not self.recordings else None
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
        self.layouts.pop(handle, None)
        if handle not in self.live:
            return
        details = self.live[handle].details
        last_use = self.last_use.pop(handle, None)
        require(all(handle not in work.used for work in self.recordings.values()) and (not last_use or last_use.complete),
                f"released {details} before its last use completed")
        require(references == "0", f"{details} kept {references} references")
        self.staging.pop(self.live[handle].serial, None)
        del self.live[handle]

    def mark(self, marker):
        self.require_presented(marker)
        self.history.append(marker)

    def require_presented(self, point):
        require(not self.recordings, f"{point} interrupted an unexecuted command list")
        require(all(work.presented for work in self.submissions if work.draws), f"{point} followed an unpresented frame")

    def finish(self):
        self.require_presented("shutdown")
        require(all(work.complete for work in self.submissions), "shutdown left an incomplete submission")
        require(not self.live, f"shutdown left {[resource.details for resource in self.live.values()]}")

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


def follow(trace, line):
    with reading(line):
        event, *values = line.replace("/", " ").split(" ")[1:]
        getattr(trace, event)(*values)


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
        elif line.startswith("TRACE"):
            require(trace.history[-1:] != [CANCEL] or line.split(" ")[1] in RETIREMENT, f"the canceled frame reached {line}")
            follow(trace, line)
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
    if args.action == "stage":
        stage(args.path, *PROBES[args.probe])
    else:
        check(args.probe, args.path)
