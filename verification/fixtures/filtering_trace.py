import argparse
import math
import re
from functools import partial, partialmethod
from itertools import chain, zip_longest
from pathlib import Path
from typing import NamedTuple

import solid_mesh
import trace_readers
from solid_mesh import Trace, after, before, copy, fault_state, frame, read_log, require
from trace_readers import read_d3d12, read_vulkan

DIGEST = """trace_level :: (staging: *void, level: s64, offset: u64, rows: *u8, width: s64, height: s64, pitch: s64, row_bytes: s64) {
    digest: u64 = 0xcbf29ce484222325;
    for y: 0..height - 1 for x: 0..row_bytes - 1 digest = (digest ^ rows[y * pitch + x]) * 0x100000001b3;
    print("TRACE level % % % % % % %\\n", staging, level, offset, width, height, pitch, digest);
}

"""
PICTURE = "    ID3D12GraphicsCommandList_SetGraphicsRootDescriptorTable(renderer.commands, xx (PICTURES + place), texture.binding);\n"
PICTURE_SAMPLER = "    ID3D12GraphicsCommandList_SetGraphicsRootDescriptorTable(renderer.commands, xx (SAMPLERS + place), mesh_sampler(sampling));\n"
D3D12 = [
    before('    return resource, "";\n', """    if desc.Dimension == .TEXTURE2D {
        allocation: D3D12_RESOURCE_ALLOCATION_INFO;
        ID3D12Device_GetResourceAllocationInfo(renderer.device, *allocation, 0, 1, desc);
        print("TRACE image % % % %\\n", resource, desc.MipLevels, allocation.SizeInBytes, desc.Format);
    }
"""),
    before("transfer_texture :: (", DIGEST),
    before("        ID3D12Resource_Unmap(buffer, 0, null);\n",
           """        for level, index: levels {
            layout := layouts[index];
            trace_level(buffer, index, layout.Offset, mapped + cast(s64) layout.Offset,
                        layout.Footprint.Width, layout.Footprint.Height, layout.Footprint.RowPitch, level.stride);
        }
"""),
    before(solid_mesh.COPY, """            if heap == .UPLOAD {
                placed := copy.PlacedFootprint;
                print("TRACE region % % % % % % % %\\n", renderer.commands, image.pResource, copy.pResource, image.SubresourceIndex,
                      placed.Offset, placed.Footprint.Width, placed.Footprint.Height, placed.Footprint.RowPitch);
            } else print("TRACE readback % % % %\\n", renderer.commands, image.pResource, copy.pResource, image.SubresourceIndex);
"""),
    after("    ID3D12Device_CreateShaderResourceView(renderer.device, texture.image, *desc, cpu.*);\n",
          '    print("TRACE view % % % %\\n", gpu.ptr, texture.image, desc.Texture2D.MostDetailedMip, desc.Texture2D.MipLevels);\n'),
    after(solid_mesh.BIND, '    print("TRACE table % %\\n", commands, wanted.texture.ptr);\n'),
    after("    ID3D12DescriptorHeap_GetCPUDescriptorHandleForHeapStart(heap, *place);\n",
          "    gpu := first.ptr;\n"),
    after("        ID3D12Device_CreateSampler(renderer.device, *sampler, place);\n",
          """        print("TRACE sampler % % % % % % % %\\n", gpu, sampler.Filter, sampler.AddressU, sampler.AddressV,
              sampler.AddressW, sampler.MinLOD, sampler.MaxLOD, sampler.MipLODBias);
        gpu += stride;
"""),
    after("    if batch.smooth ID3D12GraphicsCommandList_SetGraphicsRootDescriptorTable(commands, MESH_SAMPLER, wanted.sampler);\n",
          '    if batch.smooth print("TRACE sampling % %\\n", commands, wanted.sampler.ptr);\n'),
    after(PICTURE, '    if !place print("TRACE table % %\\n", renderer.commands, texture.binding.ptr);\n'),
    after(PICTURE_SAMPLER, '    if !place print("TRACE sampling % %\\n", renderer.commands, mesh_sampler(sampling).ptr);\n'),
]
VULKAN = [
    before("Transfer :: enum { UPLOAD; READBACK; }\n", DIGEST),
    before("    return copy_levels(texture, direction, array_view(copies, 0, levels));\n",
           """    if uploading for level: 0..levels - 1 {
        packed := packed_level(staging.mapped, copies[level], pixel_bytes(texture));
        trace_level(*staging.mapped, level, copies[level].bufferOffset, packed.pixels, packed.width, packed.height, packed.stride, packed.stride);
    }
"""),
]
FAULT = """    if {0} > 1 && !solid_fault_fired {{
        solid_fault_fired = true;
        {1}
    }}
"""
D3D12_LOD = "MaxLOD = ifx smaller_levels then D3D12_FLOAT32_MAX else 0"
VULKAN_LOD = "maxLod = ifx sampling.smaller_levels then VK_LOD_CLAMP_NONE else 0"
STAGED = "    mapped: *u8;\n    empty: D3D12_RANGE;\n    if heap == .UPLOAD {\n"
PROBES = {
    "trace": ([], []),
    "upload": ([fault_state(), before(STAGED, FAULT.format("levels.count", 'return failure("mip upload probe", cast,trunc(s32) 0x8007000e);'))],
               [fault_state(), after("    error := create_host_buffer(*staging, bytes, usage);\n",
                                     FAULT.format("!error && levels", 'return failure("mip upload probe", .ERROR_OUT_OF_DEVICE_MEMORY);'))]),
    "base": ([(D3D12_LOD, "MaxLOD = 0")], [(VULKAN_LOD, "maxLod = 0")]),
    "signal": ([*solid_mesh.signal_fault(1)[:2], before(STAGED, FAULT.format("levels.count", "solid_signal_faults = 1;"))], []),
}
ALIGNMENT = {"d3d12": (256, 512), "vulkan": (4, 4)}
ALL_REMAINING = 4294967295
FONT = "TEXTURE2D 128x128", 1
TEXEL_BYTES = {"R8_UNORM": 1, "R8G8B8A8_UNORM": 4, "D16_UNORM": 2, "D32_FLOAT": 4, "D32_SFLOAT": 4}
FILTERS = "magFilter", "minFilter"
SAMPLER = {
    "addressModeU": "VK_SAMPLER_ADDRESS_MODE_CLAMP_TO_EDGE", "addressModeV": "VK_SAMPLER_ADDRESS_MODE_CLAMP_TO_EDGE",
    "mipLodBias": "0", "minLod": "0", "anisotropyEnable": "0", "compareEnable": "0", "unnormalizedCoordinates": "0",
}
WHOLE_LEVEL = {"x": "0", "y": "0", "z": "0", "depth": "1", "baseArrayLayer": "0", "layerCount": "1"}
SINGLE_LAYER = {"depth": "1", "arrayLayers": "1"}
UPLOADED = "BUFFER", "TEXTURE2D"
FAILED_UPLOAD = "BEGIN failed upload"
PLAIN_DRAW, NEAREST, SMOOTH, LIT_NEAREST, LIT_SMOOTH = "plain", "nearest", "smooth", "lit nearest", "lit smooth"
UNREAD = re.compile(r"vkCmd(?:(?:Blit|Clear|Copy|Fill|Resolve|Update)\w+|BeginRendering\w*)|vk(?!Get)\w*Descriptor\w*|"
                    r"vk(?:Bind(?:Image|Buffer)|Map)Memory2\w*")
UNPRINTED = re.compile(r"\bID3D12GraphicsCommandList\d*_(?:\w*Copy(?!TextureRegion\b)|Resolve)\w+")
REPORTED = trace_readers.MUST_SUCCEED | {"vkQueuePresentKHR"}


def stage(probe, output):
    module = solid_mesh.ROOT / "modules" / solid_mesh.D3D12
    for path in (module, module.with_name("textures.jai")):
        unprinted = UNPRINTED.search(path.read_text(encoding="utf-8"))
        require(not unprinted, unprinted and f"the trace check cannot read {unprinted.group()}")
    d3d12, vulkan = PROBES[probe]
    solid_mesh.stage(output, D3D12 + d3d12, VULKAN + vulkan)


def checker():
    green = 16, 48, 112, 208
    return 64, 64, [(240 * ((x + y) % 2), green[x // 2 % 4], 40 + y % 8 * 24, 255) for y in range(64) for x in range(64)]


def odd():
    return 5, 3, [(24 if x < 2 else 204, 30 if y < 2 else 180, 10 if x < 4 else 250, 33 + 5 * y + x) for y in range(3) for x in range(5)]


def halve(width, height, texels):
    columns, rows = max(1, width // 2), max(1, height // 2)
    smaller = []
    for y in range(rows):
        for x in range(columns):
            covered = [texels[row * width + column] for row in range(y * height // rows, (y + 1) * height // rows)
                       for column in range(x * width // columns, (x + 1) * width // columns)]
            smaller.append(tuple((2 * sum(channel) + len(covered)) // (2 * len(covered)) for channel in zip(*covered)))
    return columns, rows, smaller


def digest(texels):
    value = 0xcbf29ce484222325
    for byte in chain.from_iterable(texels):
        value = (value ^ byte) * 0x100000001b3 % (1 << 64)
    return value


def known_uploads():
    contents = {"checker": checker(), "odd": odd()}
    width, height, pixels = odd()
    contents["opaque"] = width, height, [(*rgb, 255) for *rgb, _ in pixels]
    contents |= {name: (1, 1, [color]) for name, color in
                 (("one", (19, 83, 211, 255)), ("restarted", (203, 71, 31, 255)), ("white", (255, 255, 255, 255)))}
    names = {}
    for name, level in contents.items():
        levels = [level]
        while levels[-1][:2] != (1, 1):
            levels.append(halve(*levels[-1]))
        uploaded = tuple((width, height, digest(texels)) for width, height, texels in levels)
        names[uploaded[:1]] = f"{name} x1"
        names[uploaded] = f"{name} x{len(uploaded)}"
    return names


def place(sizes, texel_bytes, row_alignment, level_alignment):
    placed, end = [], 0
    for width, height in sizes:
        offset = -(-end // level_alignment) * level_alignment
        pitch = -(-width * texel_bytes // row_alignment) * row_alignment
        placed.append((offset, width, height, pitch))
        end = offset + pitch * (height - 1) + width * texel_bytes
    return placed, end


class Storage(NamedTuple):
    extents: list
    texel_bytes: int
    allocated: int


class View(NamedTuple):
    image: str
    resource: solid_mesh.Resource
    first: int
    levels: int


class Sampler(NamedTuple):
    wrong: dict
    nearest: bool
    blended: bool
    largest: float
    repeat: bool


class Read(NamedTuple):
    indexed: bool
    pipeline: int
    view: object
    sampler: object


class Filtering(Trace):
    def __init__(self, backend, kinds):
        super().__init__()
        self.alignment, self.known, self.sizes, self.cleanup = ALIGNMENT[backend], known_uploads(), [], []
        self.kinds, self.served, self.scene = iter(kinds), {}, "startup"

    def start_session(self):
        super().start_session()
        self.mips, self.level_writes, self.copied, self.views, self.slots, self.swapchains = {}, {}, {}, {}, {}, {}
        self.samplers = {}
        self.attempted = []

    def mark(self, marker):
        super().mark(marker)
        self.scene, self.attempted = marker.split(" ", 1)[1], []

    def resource(self, handle):
        require(handle in self.live, f"{handle} was used outside its lifetime")
        return self.live[handle]

    def idle(self, handle):
        last_use = self.last_use.get(handle)
        return (not last_use or last_use.complete) and all(handle not in work.used for work in self.recordings.values())

    def begin(self, command_list, status, pipeline):
        super().begin(command_list, status, pipeline)
        recording = self.recordings[command_list]
        recording.filled, recording.reads, recording.sets = {}, [], {}
        recording.heap, recording.sampler, recording.layouts = None, None, set()

    def use(self, command_list, handle):
        super().use(command_list, handle)
        serial, details, _ = self.live[handle]
        recording = self.recording(command_list)
        if details.startswith("HEAP ") and recording.heap != serial:
            recording.heap, recording.bound, recording.sampler = serial, None, None

    def create(self, handle, kind, extent="", address="0"):
        super().create(handle, kind, extent, address)
        if kind in UPLOADED:
            self.attempted.append(kind)

    def reach(self, call):
        created = call.startswith(("TRACE create", "vkCreateImage", "vkCreateBuffer"))
        require(not created or self.history[-1:] != ["BEGIN rejected uploads"], f"a rejected upload reached {call}")

    def upload(self, command_list, image, staging):
        self.use(command_list, image)
        self.use(command_list, staging)

    def image(self, handle, levels, allocated, texel_format):
        serial, details, _ = self.resource(handle)
        width, height = map(int, details.split()[1].split("x"))
        extents = [(max(1, width >> level), max(1, height >> level)) for level in range(int(levels))]
        texel_format = texel_format.removeprefix("VK_FORMAT_")
        require(texel_format in TEXEL_BYTES, f"{details} has the unexpected format {texel_format}")
        texel_bytes = TEXEL_BYTES[texel_format]
        held = texel_bytes * sum(columns * rows for columns, rows in extents)
        require(int(allocated) >= held, f"{details} holds {held} texel bytes in an image of {allocated} bytes")
        self.mips[serial] = Storage(extents, texel_bytes, int(allocated))

    def storage(self, image):
        serial, details, _ = self.resource(image)
        require(serial in self.mips, f"{details} was used before it had memory")
        return self.mips[serial]

    def same_texels(self, found, expected, texel_bytes):
        (*start, pitch), (*wanted, stride) = found, expected
        _, width, height = wanted
        row_alignment, _ = self.alignment
        return start == wanted and (pitch == stride or height == 1 and pitch >= width * texel_bytes and pitch % row_alignment == 0)

    def level(self, staging, index, *written):
        serial = self.resource(staging).serial
        require(self.idle(staging), "a staging buffer changed before earlier work completed")
        if index == "0" and staging in self.last_use:
            self.level_writes[serial] = []
        levels = self.level_writes.setdefault(serial, [])
        require(int(index) == len(levels), f"level {index} was written after {len(levels)} levels")
        levels.append(tuple(map(int, written)))

    def region(self, command_list, image, staging, level, *placed):
        self.upload(command_list, image, staging)
        serial, details, _ = self.live[image]
        written = self.level_writes.get(self.live[staging].serial, [])
        copied = self.copied.setdefault(serial, {})
        extents, texel_bytes, allocated = self.storage(image)
        level, placed = int(level), tuple(map(int, placed))
        require(level not in copied and level < len(written) and self.same_texels(placed, written[level][:4], texel_bytes),
                f"level {level} of {details} was copied from {placed}, but {written} was written")
        require(placed[1:3] in extents[level:level + 1],
                f"level {level} of {details} received {placed[1]}x{placed[2]} texels, but its levels measure {extents}")
        copied[level] = written[level]
        if len(copied) == len(extents):
            received = [copied[number] for number in sorted(copied)]
            require(received == written, f"{details} received {received}, but {written} was written")
            recording = self.recording(command_list)
            name = self.identify(details, received, self.live[staging].details, texel_bytes, allocated)
            recording.filled[serial] = len(recording.draws), name
            recording.copies.append(name)

    def contents(self, recording, position, resource):
        start, name = recording.filled.get(resource.serial, (0, self.images.get(resource.serial)))
        require(name and start <= position, f"{resource.details} was read before its upload")
        return name

    def identify(self, details, levels, staging, texel_bytes, allocated):
        contents = tuple((width, height, texels) for _, width, height, _, texels in levels)
        name = f"font x{len(levels)}" if (details, texel_bytes) == FONT else self.known.get(contents)
        require(name, f"the {len(levels)} levels of {details} hold unexpected texels")
        placed, size = place([level[:2] for level in contents], texel_bytes, *self.alignment)
        aligned = all(self.same_texels(level[:4], wanted, texel_bytes) for level, wanted in zip(levels, placed))
        require(aligned and staging == f"BUFFER {size}x1",
                f"{name} was staged in {staging} at {levels}, expected {size} bytes at {placed}")
        logical = sum(width * height * texel_bytes for width, height, _ in contents)
        self.sizes.append(f"{name}: {logical} texel bytes, {size} staging bytes, {allocated} image bytes")
        return name

    def readback(self, command_list, image, staging, level, *placed):
        self.upload(command_list, image, staging)
        require(level == "0", f"a readback copied level {level}")
        recording, details = self.recording(command_list), self.live[image].details
        extents, texel_bytes, _ = self.storage(image)
        (whole,), size = place(extents[:1], texel_bytes, *self.alignment)
        require(len(self.live[staging].addresses) >= size,
                f"a readback of {details} needs {size} bytes, not {self.live[staging].details}")
        placed = tuple(map(int, placed))
        require(not placed or self.same_texels(placed, whole, texel_bytes), f"a readback of {details} was copied to {placed}, expected {whole}")
        recording.copies.append(("readback", self.contents(recording, len(recording.draws), self.live[image])))

    def execute(self, *command_lists):
        for serial, copied in self.copied.items():
            extents = self.mips[serial].extents
            require(len(copied) == len(extents), f"an execution fills {len(copied)} of the {len(extents)} levels {extents}")
        for recording in filter(None, map(self.recordings.get, command_lists)):
            if recording.draws:
                kinds = next(self.kinds, [])
                require(len(recording.draws) == len(kinds), f"{self.scene} has {len(recording.draws)} draws, expected {len(kinds)}")
                recording.draws = [self.consume(recording, *draw) for draw in enumerate(zip(kinds, recording.reads, recording.draws))]
            self.images |= {serial: name for serial, (_, name) in recording.filled.items()}
        super().execute(*command_lists)

    def consume(self, recording, position, draw):
        kind, read, counts = draw
        label = f"draw {position} in {self.scene} ({kind})"
        family = "lit" if kind in (LIT_NEAREST, LIT_SMOOTH) else kind
        served, first = self.served.setdefault(read.pipeline, (family, label))
        require(family == served, f"{label} uses the pipeline of {first}")
        texture = () if kind == PLAIN_DRAW else self.sample(recording, position, kind, label, read)
        return (*texture, *counts) if read.indexed else (*counts, *texture)

    def sample(self, recording, position, kind, label, read):
        view = self.views.get(read.view)
        require(view, f"{label} reads no live texture view")
        require(self.live.get(view.image) == view.resource, f"{label} reads a view of a released texture")
        require(view.first == 0, f"a texture view starts at level {view.first}")
        recording.used |= {read.view, view.image}
        target = view.resource.details == "TEXTURE2D 2x1"
        name = "target" if target else self.contents(recording, position, view.resource)
        if kind not in (SMOOTH, LIT_NEAREST, LIT_SMOOTH):
            return name, 1
        require(read.sampler, f"{label} has no sampler")
        wrong, nearest, blended, largest, repeat = self.samplers[read.sampler]
        require(repeat == target, f"{label} uses the wrong texture wrap")
        require(not wrong, f"a sampler has {wrong}")
        require(nearest == (kind == LIT_NEAREST), f"{label} uses the wrong texture filter")
        levels = min(view.levels, 1 + (math.ceil(largest) if blended else math.floor(largest + 0.5)))
        require(blended or levels == 1, f"a sampler reads {levels} levels without blending them")
        require(levels < view.levels or largest >= view.levels - 1,
                f"a sampler stops at level {largest} and never reads level {view.levels - 1} alone")
        return name, levels

    def shown(self, image, first, count):
        extents, first = self.storage(image).extents, int(first)
        levels = len(extents) - first if int(count) == ALL_REMAINING else int(count)
        require(1 <= levels <= len(extents) - first, f"a texture view shows {levels} levels of an image with {len(extents)}")
        return View(image, self.live[image], first, levels)

    def view(self, slot, image, first, levels):
        heaps = {resource.serial: resource.details for resource in self.live.values() if resource.details.startswith("HEAP ")}
        require(heaps, "a texture view was written without a descriptor heap")
        if len(heaps) == 1:
            (heap, details), = heaps.items()
            slots = self.slots.setdefault(heap, set())
            slots.add(slot)
            require(len(slots) <= int(details.split()[1]), f"{details} received texture views in {len(slots)} slots")
        require(all(self.idle((heap, slot)) for heap in heaps), "a texture view changed before earlier work completed")
        self.views |= dict.fromkeys(((heap, slot) for heap in heaps), self.shown(image, first, levels))

    def sampler(self, slot, mode, u, v, w, low, high, bias):
        wrong = {}
        if mode not in ("MIN_MAG_MIP_LINEAR", "MIN_MAG_LINEAR_MIP_POINT", "MIN_MAG_MIP_POINT"):
            wrong["filter"] = mode
        repeat = (u, v, w) == ("WRAP",) * 3
        if (not repeat and (u, v, w) != ("CLAMP",) * 3) or float(low) or float(bias):
            wrong["sampling"] = (u, v, w, low, bias)
        self.samplers[slot] = Sampler(wrong, mode == "MIN_MAG_MIP_POINT", mode == "MIN_MAG_MIP_LINEAR", float(high), repeat)

    def sampling(self, command_list, slot):
        self.recording(command_list).sampler = slot

    def table(self, command_list, slot):
        recording = self.recording(command_list)
        recording.bound = recording.heap, slot

    def texture(self, command_list, image):
        pass

    def indexed(self, command_list, *counts):
        super().indexed(command_list, *counts)
        self.read(command_list, True)

    def vertices(self, command_list, *counts):
        super().vertices(command_list, *counts)
        self.read(command_list, False)

    def read(self, command_list, indexed):
        recording = self.recording(command_list)
        recording.reads.append(Read(indexed, self.live[recording.pipeline].serial, recording.bound, recording.sampler))

    def mesh_draw(self, serial, count, instances, image):
        require(count == "6", f"expected six indices, got {count}")
        return (instances,)

    def triangle_draw(self, count):
        return (int(count),)

    def release(self, handle, references):
        resource = self.live.get(handle)
        super().release(handle, references)
        kind = resource and resource.details.split()[0]
        retried = len(self.attempted) > len(set(self.attempted))
        if kind in UPLOADED and self.history[-1:] == [FAILED_UPLOAD] and not retried:
            self.cleanup.append(("written" if resource.serial in self.level_writes else "unused", kind))


class Call(NamedTuple):
    name: str
    result: str
    body: str

    def every(self, key):
        return re.findall(rf"^\s+{key}:\s+[^=\n]+ = (\S+)", self.body, re.MULTILINE)

    def one(self, key):
        found = self.every(key)
        require(found, f"{self.name} has no {key}")
        return found[0]

    def parts(self, key, count):
        _, *bodies = re.split(rf"^\s+(?={key}\[\d+\]:)", self.body, flags=re.MULTILINE)
        require(self.one(count) == str(len(bodies)), f"{self.name} counts {self.one(count)} {key} but lists {len(bodies)}")
        return [self._replace(body=f" {body}") for body in bodies]

    def listed(self, key, count):
        return [part.one(rf"{key}\[\d+\]") for part in self.parts(key, count)]


class Layout(NamedTuple):
    constants: frozenset
    sets: tuple

    def agrees(self, other, index):
        return self.constants == other.constants and self.sets[:index + 1] == other.sets[:index + 1]


class Set(NamedTuple):
    layout: tuple
    bindings: frozenset
    written: dict


class Vulkan(trace_readers.Vulkan):
    def __init__(self, trace):
        super().__init__(trace)
        self.images, self.requirements, self.placed, self.starts, self.objects = {}, {}, {}, {}, {}

    def call(self, name, result, body):
        require(not name.startswith("vkCmdBlitImage"), "a blit replaced the CPU mip reduction")
        call, own = Call(name, result, body), getattr(self, name, None)
        require(own or not UNREAD.fullmatch(name), f"the trace check cannot read {name}")
        if result.startswith("VK_ERROR") and name not in REPORTED:
            return
        if own:
            own(call)
        else:
            super().call(*call)

    def alive(self, allocation):
        handle, resource = allocation
        return self.trace.live.get(handle) == resource

    def object(self, handle):
        self.trace.resource(handle)
        return self.objects[handle]

    def create(self, kind, key, call, state=None):
        handle = call.one(key)
        self.trace.create(handle, kind)
        self.objects[handle] = state
        return self.trace.live[handle].serial

    def destroy(self, key, call):
        handle = call.one(key)
        require(handle in self.trace.live or not handle.strip("0") or handle == "NULL", f"{call.name} destroyed unknown {handle}")
        self.trace.release(handle, "0")
        return handle

    def use(self, command_list, handle):
        require(handle in self.memory, f"{self.trace.resource(handle).details} was used before it had memory")
        super().use(command_list, handle)

    def readable(self, allocation):
        view = self.trace.views.get(allocation[1].serial)
        return self.alive(allocation) and (not view or self.alive(view[:2]))

    def refer(self, command_list, allocation):
        self.follow(command_list, allocation)
        if view := self.trace.views.get(allocation[1].serial):
            self.use(command_list, self.follow(command_list, view[:2]))

    def vkCreateImage(self, call):
        shape = {key: call.one(key) for key in SINGLE_LAYER}
        require(shape == SINGLE_LAYER, f"an image has {dict(shape.items() - SINGLE_LAYER.items())}")
        super().call(*call)
        self.images[call.one("pImage")] = call.one("mipLevels"), call.one("format")

    def query(self, kind, call):
        resource, found = call.one(kind), (int(call.one("size")), int(call.one("alignment")))
        self.trace.resource(resource)
        known = self.requirements.setdefault(resource, found)
        require(found == known, f"the memory requirements of one {kind} changed from {known} to {found}")

    def bind(self, kind, call):
        resource, memory, offset = call.one(kind), call.one("memory"), int(call.one("memoryOffset"))
        live, details = self.trace.live, self.trace.resource(resource).details
        require(memory in live, f"{details} was bound to memory {memory} outside its lifetime")
        require(resource not in self.memory, f"{details} was bound to memory twice")
        require(resource in self.requirements, f"{details} was bound without its memory requirements")
        capacity, (size, alignment) = int(live[memory].details.split()[1]), self.requirements[resource]
        require(size >= len(live[resource].addresses), f"{details} requires only {size} bytes of memory")
        require(offset % alignment == 0, f"{details} starts at byte {offset} of its memory, not at a multiple of {alignment}")
        require(offset + size <= capacity, f"{details} needs {size} bytes at byte {offset} of a memory allocation of {capacity}")
        self.memory[resource] = self.allocation(memory)
        shared = [live[other].details for other, (start, end) in self.placed.items()
                  if self.memory[other] == self.memory[resource] and start < offset + size and offset < end]
        require(not shared, f"{details} overlaps the memory of {shared}")
        self.placed[resource] = offset, offset + size
        if kind == "image":
            levels, texel_format = self.images[resource]
            self.trace.image(resource, levels, size, texel_format)

    def unbind(self, key, call):
        handle = self.destroy(key, call)
        for state in self.memory, self.requirements, self.placed, self.images:
            state.pop(handle, None)

    def vkMapMemory(self, call):
        super().call(*call)
        self.starts[call.one("ppData")] = int(call.one("offset"))

    def vkCmdCopyBuffer(self, call):
        commands, source, target = map(call.one, ("commandBuffer", "srcBuffer", "dstBuffer"))
        for region in call.parts("pRegions", "regionCount"):
            self.trace.mesh_copy(commands, source, target, *map(region.one, ("srcOffset", "dstOffset", "size")))
        self.use(commands, source)
        self.use(commands, target)

    def write(self, event, address, *values):
        pointer = f"{int(address.replace('_', ''), 16):016X}"
        require(pointer in self.mapped, f"the trace check cannot read a write through {address}, which no vkMapMemory call filled")
        memory, start = self.mapped[pointer], self.starts[pointer]
        buffers = [buffer for buffer, held in self.memory.items() if held == memory and self.placed[buffer][0] == start]
        require(buffers, f"mesh data was written to {address}, which maps the start of no live buffer")
        if event == "staged":
            commands, target, *rest = values
            values = [f"{int(commands, 16):016X}", f"{int(target, 16):016X}", *rest]
        for buffer in buffers:
            getattr(self.trace, event)(buffer, *values)

    def vkFreeMemory(self, call):
        memory = call.one("memory"), self.trace.live.get(call.one("memory"))
        self.destroy("memory", call)
        held = [self.trace.live[resource].details for resource, allocation in self.memory.items() if allocation == memory]
        require(not held, f"the renderer freed memory before it destroyed {held}")

    def vkGetSwapchainImagesKHR(self, call):
        self.trace.swapchains.setdefault(call.one("swapchain"), set()).update(call.every(r"pSwapchainImages\[\d+\]"))

    def vkDestroySwapchainKHR(self, call):
        self.trace.swapchains.pop(call.one("swapchain"), None)

    def vkQueuePresentKHR(self, call):
        shown = call.result.startswith(("VK_SUCCESS", "VK_SUBOPTIMAL_KHR"))
        self.trace.present("0" if shown else call.result)

    def vkCreateImageView(self, call):
        image, first, count = map(call.one, ("image", "baseMipLevel", "levelCount"))
        view = self.create("VIEW", "pView", call)
        if image in self.images or image not in chain(*self.trace.swapchains.values()):
            self.trace.views[view] = self.trace.shown(image, first, count)

    def vkCreateSampler(self, call):
        found = {key: call.one(key) for key in (*FILTERS, *SAMPLER)}
        nearest = all(found[key] == "VK_FILTER_NEAREST" for key in FILTERS)
        repeat = found["addressModeU"] == found["addressModeV"] == "VK_SAMPLER_ADDRESS_MODE_REPEAT"
        expected = dict.fromkeys(FILTERS, "VK_FILTER_NEAREST" if nearest else "VK_FILTER_LINEAR") | SAMPLER
        if repeat:
            expected |= {key: found[key] for key in ("addressModeU", "addressModeV")}
        wrong = {key: value for key, value in found.items() if value != expected[key] and (expected[key] != "0" or float(value))}
        blended, largest = call.one("mipmapMode") == "VK_SAMPLER_MIPMAP_MODE_LINEAR", float(call.one("maxLod"))
        self.trace.samplers[self.create("SAMPLER", "pSampler", call)] = Sampler(wrong, nearest, blended, largest, repeat)

    def vkCreateDescriptorSetLayout(self, call):
        require(not call.every(r"pImmutableSamplers\[\d+\]"), "the trace check cannot read immutable samplers")
        keys = "binding", "descriptorType", "descriptorCount", "stageFlags"
        bindings = frozenset(tuple(map(part.one, keys)) for part in call.parts("pBindings", "bindingCount"))
        self.create("SET LAYOUT", "pSetLayout", call, bindings)

    def vkCreatePipelineLayout(self, call):
        ranges = call.parts("pPushConstantRanges", "pushConstantRangeCount")
        constants = frozenset(tuple(map(part.one, ("stageFlags", "offset", "size"))) for part in ranges)
        sets = tuple(map(self.object, call.listed("pSetLayouts", "setLayoutCount")))
        self.create("PIPELINE LAYOUT", "pPipelineLayout", call, Layout(constants, sets))

    def vkDestroyPipelineLayout(self, call):
        handle = self.destroy("pipelineLayout", call)
        recorded = any(handle in work.layouts for work in self.trace.recordings.values() if not work.closed)
        require(not recorded, "a pipeline layout was destroyed while a command list that uses it was recorded")

    def vkCreateGraphicsPipelines(self, call):
        super().call(*call)
        for pipeline, info in zip(call.every(r"pPipelines\[\d+\]"), call.parts("pCreateInfos", "createInfoCount"), strict=True):
            self.objects[pipeline] = self.object(info.one("layout"))

    def vkCreateFramebuffer(self, call):
        attachments = list(map(self.allocation, call.listed("pAttachments", "attachmentCount")))
        self.create("FRAMEBUFFER", "pFramebuffer", call, attachments)

    def vkCreateDescriptorPool(self, call):
        self.create("POOL", "pDescriptorPool", call, set())

    def vkAllocateDescriptorSets(self, call):
        pool, layouts = self.object(call.one("descriptorPool")), call.listed("pSetLayouts", "descriptorSetCount")
        for handle, layout in zip(call.listed("pDescriptorSets", "descriptorSetCount"), layouts, strict=True):
            self.trace.create(handle, "DESCRIPTOR SET")
            self.objects[handle] = Set(self.allocation(layout), self.object(layout), {})
            pool.add(handle)

    def release_sets(self, pool, handles):
        for handle in handles:
            self.trace.release(handle, "0")
        pool.difference_update(handles)

    def vkFreeDescriptorSets(self, call):
        self.release_sets(self.object(call.one("descriptorPool")), call.listed("pDescriptorSets", "descriptorSetCount"))

    def vkResetDescriptorPool(self, call):
        pool = self.object(call.one("descriptorPool"))
        self.release_sets(pool, list(pool))

    def vkDestroyDescriptorPool(self, call):
        if call.one("descriptorPool") in self.trace.live:
            self.vkResetDescriptorPool(call)
        self.destroy("descriptorPool", call)

    def vkUpdateDescriptorSets(self, call):
        require(call.one("descriptorCopyCount") == "0", "the trace check cannot read descriptor copies")
        for write in call.parts("pDescriptorWrites", "descriptorWriteCount"):
            handle, binding, kind = map(write.one, ("dstSet", "dstBinding", "descriptorType"))
            layout, bindings, written = self.object(handle)
            require(self.trace.idle(handle), "a descriptor set changed before earlier work completed")
            require(self.alive(layout), "a descriptor set changed after its layout was destroyed")
            types = {number: descriptor for number, descriptor, *_ in bindings}
            require(types.get(binding) == kind, f"a {kind} was written to binding {binding} of a set with {types}")
            whole = write.one("dstArrayElement"), write.one("descriptorCount")
            require(whole == ("0", "1"), "the trace check cannot read arrays of descriptors")
            written[binding] = tuple(self.allocation(write.one(key)) if part in kind else None
                                     for part, key in (("IMAGE", "imageView"), ("SAMPLER", "sampler")))

    def vkCmdPushConstants(self, call):
        layout = call.one("layout")
        self.object(layout)
        self.trace.recording(call.one("commandBuffer")).layouts.add(layout)

    def vkCmdBindDescriptorSets(self, call):
        command_list, layout, first = call.one("commandBuffer"), call.one("layout"), int(call.one("firstSet"))
        recording, bound = self.trace.recording(command_list), {}
        recording.layouts.add(layout)
        layout = self.object(layout)
        for index, handle in enumerate(call.listed("pDescriptorSets", "descriptorSetCount"), first):
            _, bindings, written = self.object(handle)
            self.trace.use(command_list, handle)
            require(layout.sets[index:index + 1] == (bindings,), f"set {index} of a layout was bound to a set with other bindings")
            for allocation in filter(None, chain(*written.values())):
                if self.readable(allocation):
                    self.refer(command_list, allocation)
            bound[index] = layout, written
        if call.one("pipelineBindPoint") == "VK_PIPELINE_BIND_POINT_GRAPHICS":
            last = max(bound)
            replaced, _ = recording.sets.get(last, (layout, None))
            kept = {index: held for index, held in recording.sets.items()
                    if (held[0].agrees(layout, index) if index < first else replaced.agrees(layout, last))}
            recording.sets = kept | bound

    def vkCmdBeginRenderPass(self, call):
        command_list, framebuffer = call.one("commandBuffer"), call.one("framebuffer")
        self.trace.use(command_list, framebuffer)
        for allocation in self.object(framebuffer):
            self.refer(command_list, allocation)

    def descriptors(self, recording):
        wanted = self.objects.get(recording.pipeline) or Layout(frozenset(), ())
        for index, bindings in enumerate(wanted.sets):
            layout, written = recording.sets.get(index, (wanted, {}))
            for number, kind, *_ in bindings:
                if layout.agrees(wanted, index) and number in written:
                    yield kind, *(allocation and self.alive(allocation) and allocation[1].serial for allocation in written[number])

    def draw(self, call):
        recording = self.trace.recording(call.one("commandBuffer"))
        found = list(self.descriptors(recording))
        views = [view for kind, view, _ in found if "IMAGE" in kind]
        samplers = [sampler for kind, _, sampler in found if "SAMPLER" in kind]
        require(len(views) < 2 and len(samplers) < 2, "the trace check cannot read a pipeline with several textures or samplers")
        recording.bound, recording.sampler = next(iter(views), None), next(iter(samplers), None)
        super().call(*call)

    def transfer(self, event, image, buffer, call):
        handles = call.one("commandBuffer"), call.one(image), call.one(buffer)
        for handle in handles[1:]:
            self.use(handles[0], handle)
        texel_bytes = self.trace.storage(handles[1]).texel_bytes
        for region in call.parts("pRegions", "regionCount"):
            level, offset, width, height = map(region.one, ("mipLevel", "bufferOffset", "width", "height"))
            row_texels, rows = int(region.one("bufferRowLength")), int(region.one("bufferImageHeight"))
            require(rows not in range(1, int(height)), f"a copy of level {level} moves {height} rows with an image height of {rows}")
            part = {key: region.one(key) for key in WHOLE_LEVEL}
            require(part == WHOLE_LEVEL, f"a copy of level {level} has {dict(part.items() - WHOLE_LEVEL.items())}")
            getattr(self.trace, event)(*handles, level, offset, width, height, (row_texels or int(width)) * texel_bytes)

    def wait_idle(self, call):
        self.trace.complete(str(self.trace.fence))
        self.fences.clear()

    vkGetImageMemoryRequirements = vkGetImageMemoryRequirements2 = partialmethod(query, "image")
    vkGetBufferMemoryRequirements = vkGetBufferMemoryRequirements2 = partialmethod(query, "buffer")
    vkBindImageMemory, vkBindBufferMemory = partialmethod(bind, "image"), partialmethod(bind, "buffer")
    vkDestroyImage, vkDestroyBuffer = partialmethod(unbind, "image"), partialmethod(unbind, "buffer")
    vkDestroyImageView, vkDestroySampler = partialmethod(destroy, "imageView"), partialmethod(destroy, "sampler")
    vkDestroyPipeline, vkDestroyFramebuffer = partialmethod(destroy, "pipeline"), partialmethod(destroy, "framebuffer")
    vkDestroyDescriptorSetLayout = partialmethod(destroy, "descriptorSetLayout")
    vkCmdCopyBufferToImage = partialmethod(transfer, "region", "dstImage", "srcBuffer")
    vkCmdCopyImageToBuffer = partialmethod(transfer, "readback", "srcImage", "dstBuffer")
    vkCmdDraw = vkCmdDrawIndexed = draw
    vkCmdBeginRenderPass2 = vkCmdBeginRenderPass
    vkDeviceWaitIdle = vkQueueWaitIdle = wait_idle


CHECKER = "checker x7"
BASE, FIRST_LEVEL, FULL = ("checker x1", 1), (CHECKER, 1), (CHECKER, 7)
TARGET, WHITE = ("target", 1), ("white x1", 1)
PLAIN = (6,)
SPRITE, TARGET_SPRITE, TEXT = (6, *FIRST_LEVEL), (6, *TARGET), (6, "font x1", 1)


def mesh(kind, view=BASE, instances=1):
    return kind, (*view, instances)


def uploaded(name):
    return [copy(name), copy(("readback", name))]


MARKER, SPRITES = (PLAIN_DRAW, PLAIN), [("sprite", draw) for draw in (SPRITE, TARGET_SPRITE, TEXT)]
SHARED = [mesh(SMOOTH, FULL), mesh(LIT_SMOOTH), mesh(LIT_SMOOTH, FULL), mesh(SMOOTH, TARGET), mesh(SMOOTH), mesh(SMOOTH, FULL, 2),
          mesh(SMOOTH, BASE, 2), mesh(LIT_SMOOTH, BASE, 2), mesh(LIT_SMOOTH, FULL), mesh(NEAREST), mesh(SMOOTH), mesh(SMOOTH, FULL),
          *SPRITES, MARKER]
ORDER = [(NEAREST, BASE), (SMOOTH, FULL), (SMOOTH, BASE), (SMOOTH, FULL), (NEAREST, BASE), (SMOOTH, BASE)]
LIT_ORDER = [(LIT_NEAREST if kind == NEAREST else LIT_SMOOTH, view) for kind, view in ORDER]
VARIANTS = [mesh(kind, view, instances) for order, rows in ((ORDER, (1, 2, 1)), (LIT_ORDER, (1, 2))) for instances in rows for kind, view in order]
NEAREST_ONLY = [mesh(NEAREST), mesh(LIT_NEAREST, BASE, 2), MARKER]
RECOVERED = [mesh(SMOOTH), mesh(LIT_SMOOTH, FULL), mesh(LIT_SMOOTH, BASE, 2), MARKER]
RECOVERY = ["BEGIN recovered", copy("white x1"), RECOVERED, "shutdown"]
PLANS = {
    "frames": [
        copy("checker x1"), *uploaded(CHECKER), "BEGIN rejected uploads", "END rejected uploads", *uploaded("odd x3"), copy("opaque x3"), copy("one x1"),
        copy("font x1"), "BEGIN first", copy("white x1"), [MARKER, mesh(NEAREST), mesh(NEAREST), mesh(SMOOTH), *SHARED],
        "BEGIN alternate", [mesh(NEAREST), mesh(SMOOTH), mesh(NEAREST), *SHARED],
        "BEGIN variants", [*VARIANTS, mesh(NEAREST), mesh(NEAREST, WHITE), mesh(SMOOTH, FULL), ("sprite", (6, "checker x1", 1)), MARKER],
        "BEGIN levels", [*[mesh(SMOOTH, FULL)] * 3, *[mesh(SMOOTH, ("opaque x3", 3))] * 4, mesh(SMOOTH, ("one x1", 1)), mesh(SMOOTH),
                         mesh(SMOOTH, TARGET), mesh(NEAREST, TARGET), mesh(SMOOTH, ("checker x1", 1)), MARKER],
        "BEGIN nearest", [mesh(NEAREST, BASE, 3), MARKER], "BEGIN linear", [mesh(SMOOTH, BASE, 3), MARKER],
        "BEGIN trilinear", [mesh(SMOOTH, FULL, 3), MARKER], copy(CHECKER), "BEGIN resized", [mesh(SMOOTH), MARKER], "shutdown",
        copy("restarted x1"), "BEGIN restarted", [mesh(SMOOTH, ("restarted x1", 1)), MARKER], "shutdown",
    ],
    "package": [
        copy(CHECKER), copy("checker x1"), "BEGIN nearest-only", copy("white x1"), NEAREST_ONLY,
        "BEGIN failed presentation", "END failed presentation", "BEGIN nearest-again", NEAREST_ONLY, "BEGIN recovered", RECOVERED, "shutdown",
    ],
    "upload": [FAILED_UPLOAD, *uploaded(CHECKER), copy("checker x1"), *RECOVERY],
    "signal": [FAILED_UPLOAD, copy(CHECKER), "signal rejected", "signal retried", "shutdown", *uploaded(CHECKER), copy("checker x1"),
               *RECOVERY],
}
KINDS = {probe: [[kind for kind, _ in step] for step in plan if isinstance(step, list)] for probe, plan in PLANS.items()}
EVIDENCE = {probe: [frame(*(draw for _, draw in step)) if isinstance(step, list) else step for step in plan] for probe, plan in PLANS.items()}
CLEANUP = {"upload": [("unused", "BUFFER"), ("unused", "TEXTURE2D")]}
CLEAR_HINT = ("Direct3D 12 WARNING 820 ID3D12CommandList::ClearRenderTargetView: "
              "The application did not pass any clear value to resource creation. "
              "The clear operation is typically slower as a result; but will still clear to the desired value.")
HINTS = {("d3d12", "frames"): [CLEAR_HINT]}
READERS = {"d3d12": ("Direct3D 12", partial(read_d3d12, accepted=CLEAR_HINT)), "vulkan": ("Vulkan", partial(read_vulkan, reader=Vulkan))}


def check(backend, probe, path):
    log = read_log(path)
    label, read = READERS[backend]
    require(f"\nPASS {label} mesh filtering\n" in log, "the fixture must pass")
    trace = Filtering(backend, KINDS[probe])
    read(trace, log)
    trace.finish()
    hints, allowed = [line for line in log.split("\n") if line.startswith(CLEAR_HINT)], HINTS.get((backend, probe), [])
    require(hints == allowed[:len(hints)], f"expected warning 820 at most {len(allowed)} times in full, found {hints}")
    released, unused = sorted(trace.cleanup), CLEANUP.get(probe, [])
    require(released == unused, f"the failed upload released {released} before a retry, expected {unused} in any order")
    for step, (expected, found) in enumerate(zip_longest(EVIDENCE[probe], trace.history), 1):
        require(found == expected, f"step {step} expected {expected}, found {found}")
    print(*trace.history, *trace.cleanup, *trace.sizes, sep="\n")
    print(f"PASS {probe} on {label}, {trace.executed} submissions, {trace.created} objects")


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description="Compare native mesh filtering work on either Windows renderer with its expected history.")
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
