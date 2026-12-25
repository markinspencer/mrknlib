import argparse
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
        self.alignment, self.known, self.sizes = ALIGNMENT[backend], known_uploads(), []

    def start_session(self):
        super().start_session()
        self.mips, self.staged, self.copied, self.views = {}, {}, {}, {}

    def reach(self, call):
        created = call.startswith(("TRACE create", "vkCreateImage", "vkCreateBuffer"))
        require(not created or self.history[-1:] != ["BEGIN rejected uploads"], f"a rejected upload reached {call}")

    def upload(self, command_list, image, staging):
        self.use(command_list, image)
        self.use(command_list, staging)

    def image(self, handle, levels, allocated):
        self.mips[self.live[handle].serial] = int(levels), int(allocated)

    def level(self, staging, index, *written):
        levels = self.staged.setdefault(self.live[staging].serial, [])
        require(int(index) == len(levels), f"level {index} was written after {len(levels)} levels")
        levels.append(tuple(map(int, written)))

    def region(self, command_list, image, staging, level, *placed):
        self.upload(command_list, image, staging)
        serial, details, _ = self.live[image]
        written = self.staged[self.live[staging].serial]
        copied = self.copied.setdefault(serial, [])
        placed = tuple(map(int, placed))
        require(int(level) == len(copied) < len(written) and placed == written[int(level)][:4],
                f"level {level} of {details} was copied from {placed}, but {written} was written")
        copied.append(written[int(level)])
        levels, allocated = self.mips[serial]
        if len(copied) == levels:
            self.images[serial] = self.identify(details, copied, self.live[staging].details, allocated)
            self.recording(command_list).copies.append(self.images[serial])

    def identify(self, details, levels, staging, allocated):
        contents = tuple((width, height, texels) for _, width, height, _, texels in levels)
        name = "font" if details == "TEXTURE2D 96x91" else self.known.get(contents)
        require(name, f"the {len(levels)} levels of {details} hold unexpected texels")
        placed, size = place([level[:2] for level in contents], *self.alignment)
        require([level[:4] for level in levels] == placed and staging == f"BUFFER {size}x1",
                f"{name} was staged in {staging} at {levels}, expected {size} bytes at {placed}")
        logical = sum(width * height * 4 for width, height, _ in contents)
        self.sizes.append(f"{name}: {logical} texel bytes, {size} staging bytes, {allocated} image bytes")
        return name

    def readback(self, command_list, image, staging, level):
        self.upload(command_list, image, staging)
        require(level == "0", f"a readback copied level {level}")
        self.recording(command_list).copies.append(("readback", self.images[self.live[image].serial]))

    def view(self, handle, image, first, levels):
        require(all(work.complete for work in self.submissions), "a texture view changed before earlier work completed")
        require(first == "0", f"a texture view starts at level {first}")
        self.views[handle] = self.live[image].serial, image, int(levels)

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

    def triangle_draw(self, count):
        return int(count)


class Vulkan(lighting_trace.Vulkan):
    def __init__(self, trace):
        super().__init__(trace)
        self.levels, self.samplers = {}, {}

    def call(self, name, result, body):
        super().call(name, result, body)
        trace = self.trace

        def values(key):
            return re.findall(rf"^\s+{key}:\s+[^=\n]+ = (\S+)", body, re.MULTILINE)

        if name == "vkCreateImage":
            self.levels[values("pImage")[0]] = values("mipLevels")[0]
        elif name == "vkBindImageMemory":
            image, memory = values("image")[0], values("memory")[0]
            trace.image(image, self.levels[image], trace.live[memory].details.split()[1])
        elif name == "vkCreateSampler":
            self.samplers[values("pSampler")[0]] = float(values("maxLod")[0])
        elif name == "vkUpdateDescriptorSets" and values("descriptorType") == ["VK_DESCRIPTOR_TYPE_SAMPLER"]:
            self.samplers[values("dstSet")[0]] = self.samplers[values("sampler")[0]]
        elif name == "vkCmdBindDescriptorSets":
            texture, *sampler = values(r"pDescriptorSets\[\d+\]")
            image, _ = self.sets[texture][1]
            smallest = self.samplers[sampler[0]] if sampler else 0
            trace.sample(values("commandBuffer")[0], image, min(int(self.levels[image]), int(smallest) + 1))
        elif name == "vkCmdCopyBufferToImage":
            regions = zip(*map(values, ("mipLevel", "bufferOffset", "width", "height")), strict=True)
            for level, offset, width, height in regions:
                trace.region(*(values(key)[0] for key in ("commandBuffer", "dstImage", "srcBuffer")),
                             level, offset, width, height, int(width) * 4)
        elif name == "vkCmdCopyImageToBuffer":
            trace.readback(*(values(key)[0] for key in ("commandBuffer", "srcImage", "dstBuffer", "mipLevel")))
        else:
            require(name != "vkCmdBlitImage", "a blit replaced the CPU mip reduction")


CHECKER = "checker x7"
BASE, FULL = (CHECKER, 1), (CHECKER, 7)
TARGET, WHITE = ("target", 1), ("white x1", 1)


def one(*draw):
    return *draw, 1


def pair(*draw):
    return *draw, 2


def uploaded(name):
    return [copy(name), copy(("readback", name))]


SMOOTH = [one(*FULL), one(*BASE), one(*FULL), one(*TARGET), one(*BASE), pair(*FULL), pair(*BASE), pair(*BASE), one(*FULL),
          one(*BASE), one(*BASE), one(*FULL), 6, 6, 6, 6]
ORDER = [BASE, FULL, BASE, FULL, BASE, BASE]
VARIANTS = [(*view, instances) for instances in (1, 2, 1, 1, 2, 1) for view in ORDER]
EVIDENCE = {
    "frames": [
        copy("checker x1"), *uploaded(CHECKER), "BEGIN rejected uploads", "END rejected uploads", *uploaded("odd x3"), copy("one x1"),
        copy("font"), "BEGIN first", frame(6, one(*BASE), one(*BASE), one(*BASE), *SMOOTH),
        "BEGIN alternate", frame(one(*BASE), one(*BASE), one(*BASE), *SMOOTH),
        "BEGIN variants", copy("white x1"), frame(*VARIANTS, one(*BASE), one(*WHITE), one(*FULL), 6, 6),
        "BEGIN levels", frame(*[one(*FULL)] * 3, *[one("odd x3", 3)] * 4, one("one x1", 1), one(*BASE),
                              one(*TARGET), one(*TARGET), one("checker x1", 1), 6),
        "BEGIN nearest", frame((*BASE, 3), 6), "BEGIN linear", frame((*BASE, 3), 6), "BEGIN trilinear", frame((*FULL, 3), 6),
        copy(CHECKER), "BEGIN resized", frame(one(*BASE), 6), "shutdown",
        copy("restarted x1"), "BEGIN restarted", frame(one("restarted x1", 1), 6), "shutdown",
    ],
    "package": [
        copy(CHECKER), "BEGIN nearest-only", frame(one(*BASE), 6), "BEGIN failed presentation", "END failed presentation",
        "BEGIN nearest-again", frame(one(*BASE), 6), "BEGIN recovered", frame(one(*BASE), one(*FULL), 6), "shutdown",
    ],
    "upload": ["BEGIN failed upload", *uploaded(CHECKER), "BEGIN recovered", frame(one(*BASE), one(*FULL), 6), "shutdown"],
    "signal": ["BEGIN failed upload", copy(CHECKER), "signal rejected", "signal retried", "shutdown", *uploaded(CHECKER),
               "BEGIN recovered", frame(one(*BASE), one(*FULL), 6), "shutdown"],
}
CLEAR_HINT = ("Direct3D 12 WARNING 820 ID3D12CommandList::ClearRenderTargetView: "
              "The application did not pass any clear value to resource creation.")
READERS = {"d3d12": ("Direct3D 12", partial(read_d3d12, accepted=CLEAR_HINT)), "vulkan": ("Vulkan", partial(read_vulkan, reader=Vulkan))}


def check(backend, probe, path):
    log = read_log(path)
    label, read = READERS[backend]
    require(f"\nPASS {label} mesh filtering\n" in log, "the fixture must pass")
    trace = Filtering(backend)
    read(trace, log)
    trace.finish()
    for step, (expected, found) in enumerate(zip_longest(EVIDENCE[probe], trace.history), 1):
        require(found == expected, f"step {step} expected {expected}, found {found}")
    print(*trace.history, *trace.sizes, sep="\n")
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
