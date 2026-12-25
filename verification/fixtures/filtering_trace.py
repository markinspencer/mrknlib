import argparse
import math
import re
from functools import partial
from itertools import chain, zip_longest
from pathlib import Path

import lighting_trace
import solid_mesh
from lighting_trace import read_d3d12, read_vulkan
from solid_mesh import Trace, after, before, copy, fault_state, frame, read_log, require

DIGEST = """trace_level :: (staging: *void, level: s64, offset: u64, rows: *u8, width: s64, height: s64, pitch: s64) {
    digest: u64 = 0xcbf29ce484222325;
    for y: 0..height - 1 for x: 0..width * 4 - 1 digest = (digest ^ rows[y * pitch + x]) * 0x100000001b3;
    print("TRACE level % % % % % % %\\n", staging, level, offset, width, height, pitch, digest);
}

"""
D3D12 = [
    before('    return resource, "";\n', """    if desc.Dimension == .TEXTURE2D {
        allocation: D3D12_RESOURCE_ALLOCATION_INFO;
        ID3D12Device_GetResourceAllocationInfo(renderer.device, *allocation, 0, 1, desc);
        print("TRACE image % % %\\n", resource, desc.MipLevels, allocation.SizeInBytes);
    }
"""),
    before("write_levels :: (", DIGEST),
    after("        write_levels(mapped, .{levels, layouts.data}, .{pixels.data, texture.width, texture.height, stride}, reduced);\n",
          """        for level: 0..levels - 1 {
            layout := layouts[level];
            trace_level(buffer, level, layout.Offset, mapped + cast(s64) layout.Offset,
                        layout.Footprint.Width, layout.Footprint.Height, layout.Footprint.RowPitch);
        }
"""),
    before("            ID3D12GraphicsCommandList_CopyTextureRegion(renderer.commands, *image, 0, 0, 0, *copy, null);\n",
           """                placed := copy.PlacedFootprint;
                print("TRACE region % % % % % % % %\\n", renderer.commands, image.pResource, copy.pResource, image.SubresourceIndex,
                      placed.Offset, placed.Footprint.Width, placed.Footprint.Height, placed.Footprint.RowPitch);
"""),
    before("            ID3D12GraphicsCommandList_CopyTextureRegion(renderer.commands, *copy, 0, 0, 0, *image, null);\n",
           '            print("TRACE readback % % % %\\n", renderer.commands, image.pResource, copy.pResource, image.SubresourceIndex);\n'),
    after("    ID3D12Device_CreateShaderResourceView(renderer.device, image, *desc, cpu.*);\n",
          '    print("TRACE view % % % %\\n", gpu.ptr, image, desc.Texture2D.MostDetailedMip, desc.Texture2D.MipLevels);\n'),
    after("            ID3D12GraphicsCommandList_SetGraphicsRootDescriptorTable(commands, TEXTURE, binding);\n",
          '            print("TRACE table % %\\n", commands, binding.ptr);\n'),
]
VULKAN = [
    before("Transfer :: enum { UPLOAD; READBACK; }\n", DIGEST),
    after("            build_mip_level(packed_level(staging.mapped, copies[level - 1]), packed_level(staging.mapped, copies[level]));\n"
          "        }\n",
          """        for level: 0..levels - 1 {
            packed := packed_level(staging.mapped, copies[level]);
            trace_level(*staging.mapped, level, copies[level].bufferOffset, packed.pixels, packed.width, packed.height, packed.stride);
        }
"""),
]
FAULT = """    if {0}levels > 1 && !solid_fault_fired {{
        solid_fault_fired = true;
        {1}
    }}
"""
D3D12_VIEW = "binding := ifx batch.filter == .TRILINEAR then texture.mip_binding else texture.binding;"
VULKAN_SAMPLER = "filter_index := ifx batch.filter == .TRILINEAR then 1 else 0;"
STAGED = "    mapped: *u8;\n    empty: D3D12_RANGE;\n    if heap == .UPLOAD {\n"
PROBES = {
    "trace": ([], []),
    "upload": ([fault_state(), before(STAGED, FAULT.format("", 'return failure("mip upload probe", cast,trunc(s32) 0x8007000e);'))],
               [fault_state(), after("    error := create_host_buffer(*staging, bytes, usage);\n",
                                     FAULT.format("!error && ", 'return failure("mip upload probe", .ERROR_OUT_OF_DEVICE_MEMORY);'))]),
    "base": ([(D3D12_VIEW, "binding := texture.binding;")], [(VULKAN_SAMPLER, "filter_index := 0;")]),
    "chain": ([(D3D12_VIEW, "binding := ifx batch.filter != .NEAREST && texture.mipmapped then texture.mip_binding else texture.binding;")],
              [(VULKAN_SAMPLER, "filter_index := 1;")]),
    "signal": ([*solid_mesh.signal_fault(1)[:2], before(STAGED, FAULT.format("", "solid_signal_faults = 1;"))], []),
}
ALIGNMENT = {"d3d12": (256, 512), "vulkan": (4, 4)}
ALL_REMAINING = 4294967295
TEXEL_BYTES = {"VK_FORMAT_D16_UNORM": 2}
SAMPLER = {
    "magFilter": "VK_FILTER_LINEAR", "minFilter": "VK_FILTER_LINEAR",
    "addressModeU": "VK_SAMPLER_ADDRESS_MODE_CLAMP_TO_EDGE", "addressModeV": "VK_SAMPLER_ADDRESS_MODE_CLAMP_TO_EDGE",
    "mipLodBias": "0", "minLod": "0", "anisotropyEnable": "0", "compareEnable": "0", "unnormalizedCoordinates": "0",
}
WHOLE_LEVEL = {"x": "0", "y": "0", "z": "0", "depth": "1", "baseArrayLayer": "0", "layerCount": "1"}
SINGLE_LAYER = {"depth": "1", "arrayLayers": "1"}
UPLOADED = "BUFFER", "TEXTURE2D"
FAILED_UPLOAD = "BEGIN failed upload"
TRANSFER = re.compile(r"vkCmd(?:Blit|Clear|Copy|Fill|Resolve|Update)\w+")


def stage(probe, output):
    d3d12, vulkan = PROBES[probe]
    solid_mesh.stage(output, D3D12 + d3d12, lighting_trace.UPLOAD + VULKAN + vulkan)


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


def place(sizes, row_alignment, level_alignment):
    placed, end = [], 0
    for width, height in sizes:
        offset = -(-end // level_alignment) * level_alignment
        pitch = -(-width * 4 // row_alignment) * row_alignment
        placed.append((offset, width, height, pitch))
        end = offset + pitch * (height - 1) + width * 4
    return placed, end



class Filtering(Trace):
    def __init__(self, backend):
        super().__init__()
        self.alignment, self.known, self.sizes, self.cleanup = ALIGNMENT[backend], known_uploads(), [], []

    def start_session(self):
        super().start_session()
        self.mips, self.staged, self.copied, self.views, self.untextured = {}, {}, {}, {}, set()
        self.attempted = []

    def mark(self, marker):
        super().mark(marker)
        self.attempted = []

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

    def image(self, handle, levels, allocated, texel_bytes=4):
        serial, details, _ = self.live[handle]
        width, height = map(int, details.split()[1].split("x"))
        extents = [(max(1, width >> level), max(1, height >> level)) for level in range(int(levels))]
        held = texel_bytes * sum(columns * rows for columns, rows in extents)
        require(int(allocated) >= held, f"{details} holds {held} texel bytes in an image of {allocated} bytes")
        self.mips[serial] = extents, int(allocated)

    def same_texels(self, found, expected):
        (*start, pitch), (*wanted, stride) = found, expected
        _, width, height = wanted
        row_alignment, _ = self.alignment
        return start == wanted and (pitch == stride or height == 1 and pitch >= width * 4 and pitch % row_alignment == 0)

    def level(self, staging, index, *written):
        levels = self.staged.setdefault(self.live[staging].serial, [])
        require(int(index) == len(levels), f"level {index} was written after {len(levels)} levels")
        levels.append(tuple(map(int, written)))

    def region(self, command_list, image, staging, level, *placed):
        self.upload(command_list, image, staging)
        serial, details, _ = self.live[image]
        written = self.staged.get(self.live[staging].serial, [])
        copied = self.copied.setdefault(serial, [])
        level, placed = int(level), tuple(map(int, placed))
        require(level == len(copied) < len(written) and self.same_texels(placed, written[level][:4]),
                f"level {level} of {details} was copied from {placed}, but {written} was written")
        extents, allocated = self.mips[serial]
        require(placed[1:3] in extents[level:level + 1],
                f"level {level} of {details} received {placed[1]}x{placed[2]} texels, but its levels measure {extents}")
        copied.append(written[level])
        if len(copied) == len(extents):
            require(copied == written, f"{details} received {copied}, but {written} was written")
            self.images[serial] = self.identify(details, copied, self.live[staging].details, allocated)
            self.recording(command_list).copies.append(self.images[serial])

    def identify(self, details, levels, staging, allocated):
        contents = tuple((width, height, texels) for _, width, height, _, texels in levels)
        name = "font" if details == "TEXTURE2D 96x91" else self.known.get(contents)
        require(name, f"the {len(levels)} levels of {details} hold unexpected texels")
        placed, size = place([level[:2] for level in contents], *self.alignment)
        aligned = all(self.same_texels(level[:4], wanted) for level, wanted in zip(levels, placed))
        require(aligned and staging == f"BUFFER {size}x1",
                f"{name} was staged in {staging} at {levels}, expected {size} bytes at {placed}")
        logical = sum(width * height * 4 for width, height, _ in contents)
        self.sizes.append(f"{name}: {logical} texel bytes, {size} staging bytes, {allocated} image bytes")
        return name

    def readback(self, command_list, image, staging, level, *placed):
        self.upload(command_list, image, staging)
        require(level == "0", f"a readback copied level {level}")
        serial, details, _ = self.live[image]
        extents, _ = self.mips[serial]
        (whole,), size = place(extents[:1], *self.alignment)
        require(len(self.live[staging].addresses) >= size,
                f"a readback of {details} needs {size} bytes, not {self.live[staging].details}")
        placed = tuple(map(int, placed))
        require(not placed or self.same_texels(placed, whole), f"a readback of {details} was copied to {placed}, expected {whole}")
        self.recording(command_list).copies.append(("readback", self.images[serial]))

    def execute(self, *command_lists):
        for serial, copied in self.copied.items():
            extents, _ = self.mips[serial]
            require(len(copied) == len(extents), f"an execution fills {len(copied)} of the {len(extents)} levels {extents}")
        super().execute(*command_lists)

    def visible(self, image, first, count):
        extents, _ = self.mips[self.live[image].serial]
        levels = len(extents) - int(first) if int(count) == ALL_REMAINING else int(count)
        require(first == "0", f"a texture view starts at level {first}")
        require(1 <= levels <= len(extents), f"a texture view shows {levels} levels of an image with {len(extents)}")
        return levels

    def view(self, handle, image, first, levels):
        require(all(work.complete for work in self.submissions), "a texture view changed before earlier work completed")
        self.views[handle] = self.live[image].serial, image, self.visible(image, first, levels)

    def table(self, command_list, handle):
        serial, image, levels = self.views[handle]
        require(image in self.live and self.live[image].serial == serial, "a draw reads a view of a released texture")
        self.sample(command_list, image, levels)

    def texture(self, command_list, handle):
        self.use(command_list, handle)

    def sample(self, command_list, image, levels):
        self.use(command_list, image)
        serial, details, _ = self.live[image]
        name = self.images.get(serial, "target" if details == "TEXTURE2D 2x1" else None)
        require(name, f"a draw sampled {details} before its upload")
        self.recording(command_list).bound = name, levels

    def mesh_draw(self, serial, count, instances, image):
        require(count == "6", f"expected six indices, got {count}")
        return *image, instances

    def release(self, handle, references):
        resource = self.live.get(handle)
        super().release(handle, references)
        kind = resource and resource.details.split()[0]
        retried = len(self.attempted) > len(set(self.attempted))
        if kind in UPLOADED and self.history[-1:] == [FAILED_UPLOAD] and not retried:
            self.cleanup.append(("written" if resource.serial in self.staged else "unused", kind))

    def triangle_draw(self, count):
        return (int(count),)

    def pipeline(self, handle, *elements):
        super().pipeline(handle, *elements)
        self.untextured.discard(handle)

    def vertices(self, command_list, *counts):
        super().vertices(command_list, *counts)
        recording = self.recording(command_list)
        if not recording.bound:
            self.untextured.add(recording.pipeline)
        elif recording.pipeline not in self.untextured:
            recording.draws[-1] += recording.bound


class Vulkan(lighting_trace.Vulkan):
    def __init__(self, trace):
        super().__init__(trace)
        self.images, self.requirements, self.placed = {}, {}, {}
        self.ranges, self.shown, self.samplers, self.layouts = {}, {}, {}, {}

    def bind(self, resource, memory, offset):
        live = self.trace.live
        require(memory in live, f"{live[resource].details} was bound to memory {memory} outside its lifetime")
        details, capacity = live[resource].details, int(live[memory].details.split()[1])
        size, alignment = self.requirements[resource]
        require(size >= len(live[resource].addresses), f"{details} requires only {size} bytes of memory")
        require(offset % alignment == 0, f"{details} starts at byte {offset} of its memory, not at a multiple of {alignment}")
        require(offset + size <= capacity, f"{details} needs {size} bytes at byte {offset} of a memory allocation of {capacity}")
        shared = [live[other].details for other, (start, end) in self.placed.items()
                  if self.memory[other] == self.memory[resource] and start < offset + size and offset < end]
        require(not shared, f"{details} overlaps the memory of {shared}")
        self.placed[resource] = offset, offset + size
        return size

    def free(self, memory):
        held = [self.trace.live[resource].details for resource, allocation in self.memory.items() if allocation == memory]
        require(not held, f"the renderer freed memory before it destroyed {held}")

    def sampled(self, shown, sampler=None):
        blended, smallest = self.samplers[sampler] if sampler else (False, 0)
        levels = min(shown, 1 + (math.ceil(smallest) if blended else math.floor(smallest + 0.5)))
        require(blended or levels == 1, f"a sampler reads {levels} levels without blending them")
        require(levels < shown or smallest >= shown - 1, f"a sampler stops at level {smallest} and never reads level {shown - 1} alone")
        return levels

    def call(self, name, result, body):
        trace = self.trace

        def values(key):
            return re.findall(rf"^\s+{key}:\s+[^=\n]+ = (\S+)", body, re.MULTILINE)

        def regions():
            keys = "mipLevel", "bufferOffset", "width", "height", "bufferRowLength", "bufferImageHeight"
            (count,), levels = values("regionCount"), values("mipLevel")
            require(count == str(len(levels)), f"a call copies {count} regions but lists {len(levels)}")
            for level, offset, width, height, row_texels, rows, *part in zip(*map(values, (*keys, *WHOLE_LEVEL)), strict=True):
                require(int(rows) not in range(1, int(height)), f"a copy of level {level} moves {height} rows with an image height of {rows}")
                part = dict(zip(WHOLE_LEVEL, part))
                require(part == WHOLE_LEVEL, f"a copy of level {level} has {dict(part.items() - WHOLE_LEVEL.items())}")
                yield level, offset, width, height, (int(row_texels) or int(width)) * 4

        freed = self.allocation(values("memory")[0]) if name == "vkFreeMemory" else None
        super().call(name, result, body)
        kind = "image" if "Image" in name else "buffer"
        if name == "vkCreateImage":
            shape = {key: values(key)[0] for key in SINGLE_LAYER}
            require(shape == SINGLE_LAYER, f"an image has {dict(shape.items() - SINGLE_LAYER.items())}")
            self.images[values("pImage")[0]] = values("mipLevels")[0], TEXEL_BYTES.get(values("format")[0], 4)
        elif name.startswith(("vkGetImageMemoryRequirements", "vkGetBufferMemoryRequirements")):
            found = int(values("size")[0]), int(values("alignment")[0])
            known = self.requirements.setdefault(values(kind)[0], found)
            require(found == known, f"the memory requirements of one {kind} changed from {known} to {found}")
        elif name in ("vkBindImageMemory", "vkBindBufferMemory"):
            resource = values(kind)[0]
            size = self.bind(resource, values("memory")[0], int(values("memoryOffset")[0]))
            if kind == "image":
                levels, texel_bytes = self.images[resource]
                trace.image(resource, levels, size, texel_bytes)
        elif name == "vkFreeMemory":
            self.free(freed)
        elif name in ("vkDestroyImage", "vkDestroyBuffer"):
            for state in self.memory, self.requirements, self.placed:
                state.pop(values(kind)[0], None)
        elif name == "vkCreateImageView":
            self.ranges[values("pView")[0]] = values("baseMipLevel")[0], values("levelCount")[0]
        elif name == "vkCreatePipelineLayout":
            self.layouts[values("pPipelineLayout")[0]] = values("setLayoutCount")[0]
        elif name == "vkCreateSampler":
            state = {key: values(key)[0] for key in SAMPLER}
            require(state == SAMPLER, f"a sampler has {dict(state.items() - SAMPLER.items())}")
            blended = values("mipmapMode") == ["VK_SAMPLER_MIPMAP_MODE_LINEAR"]
            self.samplers[values("pSampler")[0]] = blended, float(values("maxLod")[0])
        elif name == "vkUpdateDescriptorSets" and values("descriptorType") == ["VK_DESCRIPTOR_TYPE_SAMPLER"]:
            self.samplers[values("dstSet")[0]] = self.samplers[values("sampler")[0]]
        elif name == "vkUpdateDescriptorSets":
            view = values("imageView")[0]
            image, _ = self.views[view]
            self.shown[values("dstSet")[0]] = trace.visible(image, *self.ranges[view])
        elif name == "vkCmdBindDescriptorSets":
            texture, *sampler = values(r"pDescriptorSets\[\d+\]")
            first, wanted = values("firstSet")[0], self.layouts[values("layout")[0]]
            require(first == "0" and wanted == str(1 + len(sampler)),
                    f"a draw binds {1 + len(sampler)} texture and sampler sets from set {first}, but its layout has {wanted}")
            image, _ = self.sets[texture][1]
            trace.sample(values("commandBuffer")[0], image, self.sampled(self.shown[texture], *sampler))
        elif name == "vkCmdCopyBufferToImage":
            for region in regions():
                trace.region(*(values(key)[0] for key in ("commandBuffer", "dstImage", "srcBuffer")), *region)
        elif name == "vkCmdCopyImageToBuffer":
            command_list, image, staging = (values(key)[0] for key in ("commandBuffer", "srcImage", "dstBuffer"))
            self.use(command_list, image)
            self.use(command_list, staging)
            for region in regions():
                trace.readback(command_list, image, staging, *region)
        else:
            require(not name.startswith("vkCmdBlitImage"), "a blit replaced the CPU mip reduction")
            require(not TRANSFER.fullmatch(name), f"the trace check cannot read {name}")


CHECKER = "checker x7"
BASE, FULL = (CHECKER, 1), (CHECKER, 7)
TARGET, WHITE = ("target", 1), ("white x1", 1)
PLAIN = (6,)
SPRITE, TARGET_SPRITE, TEXT = (6, *BASE), (6, *TARGET), (6, "font", 1)


def one(*draw):
    return *draw, 1


def pair(*draw):
    return *draw, 2


def uploaded(name):
    return [copy(name), copy(("readback", name))]


SMOOTH = [one(*FULL), one(*BASE), one(*FULL), one(*TARGET), one(*BASE), pair(*FULL), pair(*BASE), pair(*BASE), one(*FULL),
          one(*BASE), one(*BASE), one(*FULL), SPRITE, TARGET_SPRITE, TEXT, PLAIN]
ORDER = [BASE, FULL, BASE, FULL, BASE, BASE]
VARIANTS = [(*view, instances) for instances in (1, 2, 1, 1, 2, 1) for view in ORDER]
EVIDENCE = {
    "frames": [
        copy("checker x1"), *uploaded(CHECKER), "BEGIN rejected uploads", "END rejected uploads", *uploaded("odd x3"), copy("one x1"),
        copy("font"), "BEGIN first", frame(PLAIN, one(*BASE), one(*BASE), one(*BASE), *SMOOTH),
        "BEGIN alternate", frame(one(*BASE), one(*BASE), one(*BASE), *SMOOTH),
        "BEGIN variants", copy("white x1"), frame(*VARIANTS, one(*BASE), one(*WHITE), one(*FULL), SPRITE, PLAIN),
        "BEGIN levels", frame(*[one(*FULL)] * 3, *[one("odd x3", 3)] * 4, one("one x1", 1), one(*BASE),
                              one(*TARGET), one(*TARGET), one("checker x1", 1), PLAIN),
        "BEGIN nearest", frame((*BASE, 3), PLAIN), "BEGIN linear", frame((*BASE, 3), PLAIN), "BEGIN trilinear", frame((*FULL, 3), PLAIN),
        copy(CHECKER), "BEGIN resized", frame(one(*BASE), PLAIN), "shutdown",
        copy("restarted x1"), "BEGIN restarted", frame(one("restarted x1", 1), PLAIN), "shutdown",
    ],
    "package": [
        copy(CHECKER), "BEGIN nearest-only", frame(one(*BASE), PLAIN), "BEGIN failed presentation", "END failed presentation",
        "BEGIN nearest-again", frame(one(*BASE), PLAIN), "BEGIN recovered", frame(one(*BASE), one(*FULL), PLAIN), "shutdown",
    ],
    "upload": [FAILED_UPLOAD, *uploaded(CHECKER), "BEGIN recovered", frame(one(*BASE), one(*FULL), PLAIN), "shutdown"],
    "signal": [FAILED_UPLOAD, copy(CHECKER), "signal rejected", "signal retried", "shutdown", *uploaded(CHECKER),
               "BEGIN recovered", frame(one(*BASE), one(*FULL), PLAIN), "shutdown"],
}
CLEANUP = {"upload": [("unused", "BUFFER"), ("unused", "TEXTURE2D")]}
CLEAR_HINT = ("Direct3D 12 WARNING 820 ID3D12CommandList::ClearRenderTargetView: "
              "The application did not pass any clear value to resource creation. "
              "The clear operation is typically slower as a result; but will still clear to the desired value.")
HINTS = {("d3d12", "frames"): [CLEAR_HINT]}
READERS = {"d3d12": ("Direct3D 12", partial(read_d3d12, accepted=CLEAR_HINT)), "vulkan": ("Vulkan", partial(read_vulkan, reader=Vulkan))}


def without_idle_textures(expected, found):
    match expected, found:
        case ("frame", wanted), ("frame", draws) if len(wanted) == len(draws):
            return frame(*[PLAIN if plan == PLAIN == draw[:1] else draw for plan, draw in zip(wanted, draws)])
    return found


def check(backend, probe, path):
    log = read_log(path)
    label, read = READERS[backend]
    require(f"\nPASS {label} mesh filtering\n" in log, "the fixture must pass")
    trace = Filtering(backend)
    read(trace, log)
    trace.finish()
    hints, allowed = [line for line in log.split("\n") if line.startswith(CLEAR_HINT)], HINTS.get((backend, probe), [])
    require(hints == allowed[:len(hints)], f"expected warning 820 at most {len(allowed)} times in full, found {hints}")
    released, unused = sorted(trace.cleanup), CLEANUP.get(probe, [])
    require(released == unused, f"the failed upload released {released} before a retry, expected {unused} in any order")
    history = [without_idle_textures(*steps) for steps in zip_longest(EVIDENCE[probe], trace.history)]
    for step, (expected, found) in enumerate(zip_longest(EVIDENCE[probe], history), 1):
        require(found == expected, f"step {step} expected {expected}, found {found}")
    print(*history, *trace.cleanup, *trace.sizes, sep="\n")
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
