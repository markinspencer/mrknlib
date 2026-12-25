import argparse
import contextlib
import io
import re
import shutil
import subprocess
import sys
import tempfile
from pathlib import Path

from filtering_trace import ALL_REMAINING, BASE, CLEAR_HINT, EVIDENCE, FULL, PLAIN, SPRITE, TARGET_SPRITE, TEXT, check
from solid_mesh import frame, read_log

PIXELS = Path(__file__).parents[1] / "filtering.py"
FIRST, VARIANTS, UPLOAD = "BEGIN first", "BEGIN variants", "BEGIN failed upload"
SPRITE_DRAW, TARGET_DRAW, TEXT_DRAW, MARKER_DRAW = range(16, 20)
LINEAR_DRAWS, TRILINEAR_DRAW, REDUCED_SPRITE_DRAW = (3, 5, 8, 10, 11, 14), 4, 39
SOURCES = {"checker": (FIRST, 1), "every level": (FIRST, TRILINEAR_DRAW), "target": (FIRST, 7), "font": (FIRST, TEXT_DRAW), "white": (VARIANTS, 37)}
IMAGE, STAGED, READBACK = "TEXTURE2D 64x64", 16384, "BUFFER 16384x1"
TEXELS = 4 * sum(4 ** level for level in range(7))
NEAREST_MODE, LINEAR_MODE = "VK_SAMPLER_MIPMAP_MODE_NEAREST", "VK_SAMPLER_MIPMAP_MODE_LINEAR"
STATIC, CHECKER, ODD, ONE = ("64x64", 1), ("64x64", 7), ("5x3", 3), ("1x1", 1)
WRITTEN = {"offset": 2, "height": 4, "pitch": 5}


def field(entry, key):
    return re.search(rf"^\s+{key}:\s+[^=\n]+ = (\S+)", entry, re.MULTILINE).group(1)


class Log:
    def __init__(self, path):
        self.entries = re.split(r"^(?=\S)", read_log(path), flags=re.MULTILINE)

    def index(self, start, after=0):
        return next(index for index in range(after, len(self.entries)) if self.entries[index].startswith(start))

    def last(self, start, before):
        return next(index for index in reversed(range(before)) if self.entries[index].startswith(start))

    def value(self, index, pattern):
        return re.search(rf"(?:{pattern})(\S+)", self.entries[index], re.MULTILINE).group(1)

    def write(self, index, pattern, value):
        self.entries[index], count = re.subn(rf"({pattern})\S+", rf"\g<1>{value}", self.entries[index], count=1, flags=re.MULTILINE)
        if not count:
            raise SystemExit(f"FAIL {self.entries[index]!r} does not match {pattern!r}")

    def move(self, index, before, count=1):
        moved = self.entries[index:index + count]
        del self.entries[index:index + count]
        target = before - count if before > index else before
        self.entries[target:target] = moved

    def draw(self, marker, position):
        start = self.index(f"{marker}\n")
        return [index for index in range(start, len(self.entries)) if self.entries[index].startswith(self.DRAWS)][position]

    def binding(self, marker, position):
        return self.last(self.BIND, self.draw(marker, position))

    def read_instead(self, position, name, marker=FIRST):
        self.write(self.binding(marker, position), self.TEXTURE, self.value(self.binding(*SOURCES[name]), self.TEXTURE))

    def bind_first(self, position, name):
        self.entries.insert(self.binding(FIRST, position), self.entries[self.binding(*SOURCES[name])])

    def bind_before_marker(self):
        self.entries.insert(self.draw(FIRST, MARKER_DRAW), self.entries[self.binding(*SOURCES["target"])])

    def keep_binding(self, position):
        del self.entries[self.binding(FIRST, position)]

    def draw_sprites_without_texture(self):
        plain, first = (self.last(self.SELECT, self.draw(FIRST, position)) for position in (0, SPRITE_DRAW))
        for index in range(first, self.draw(FIRST, TEXT_DRAW)):
            if self.entries[index].startswith(self.SELECT):
                self.write(index, self.PIPELINE, self.value(plain, self.PIPELINE))

    def staged(self, level, image=CHECKER):
        return next(index for index in range(self.created(*image), len(self.entries)) if re.match(rf"TRACE level \S+ {level} ", self.entries[index]))

    def write_level(self, level, key, value, image=CHECKER):
        self.write(self.staged(level, image), rf"^TRACE level(?: \S+){{{WRITTEN[key]}}} ", value)

    def write_and_copy_level(self, level, key, value, image=CHECKER):
        self.write_level(level, key, value, image)
        self.copy_level(level, key, value, image)

    def write_extra_level(self):
        last = self.staged(6)
        self.entries.insert(last + 1, self.entries[last].replace(" 6 ", " 7 ", 1))

    def write_nothing(self):
        del self.entries[self.staged(0):self.staged(6) + 1]

    def remove_last_level(self):
        self.set_view(0, 6)
        self.set_image_levels(CHECKER, 6)

    def release_before_wait(self, transfer):
        _, copy, released = self.staging(transfer)
        self.move(released, self.index(self.WAIT, copy))

    def halve_readback(self):
        self.write(self.staging("readback")[0], self.SIZE, self.HALF_SIZE)

    def rename_failed(self, kind):
        start = self.index(UPLOAD)
        release, count, handles = self.failed(kind, start)
        for index in range(start, release + count):
            for handle in handles:
                self.entries[index] = self.entries[index].replace(handle, f"failed-{handle}")
        return release, count

    def keep_failed(self, kind):
        release, count = self.rename_failed(kind)
        self.move(release, self.index(self.SUBMIT, release) + 1, count)

    def leak_failed(self, kind):
        release, count = self.rename_failed(kind)
        del self.entries[release:release + count]


class D3d12(Log):
    BIND, TEXTURE = "TRACE table ", r"^TRACE table \S+ "
    SELECT, PIPELINE = "TRACE select ", r"^TRACE select \S+ "
    DRAWS, WAIT, SUBMIT = ("TRACE vertices ", "TRACE indexed "), "TRACE complete ", "TRACE execute "
    SIZE, HALF_SIZE = " BUFFER ", f"{STAGED // 2}x1"

    def created(self, extent, levels):
        return next(index for index, line in enumerate(self.entries) if re.match(rf"TRACE create \S+ TEXTURE2D {extent} ", line)
                    and re.match(rf"TRACE image \S+ {levels} ", self.entries[index + 1]))

    def resize_image(self, image, extent):
        self.write(self.created(*image), " TEXTURE2D ", extent)

    def set_image_levels(self, image, levels):
        self.write(self.created(*image) + 1, r"^TRACE image \S+ ", levels)

    def image(self):
        return self.created(*CHECKER) + 1

    def set_view(self, first, levels):
        view = self.index("TRACE view ", self.image())
        while not self.entries[view].endswith(" 0 7\n"):
            view = self.index("TRACE view ", view + 1)
        self.entries[view] = self.entries[view].replace(" 0 7\n", f" {first} {levels}\n")

    def set_image_bytes(self, size):
        self.write(self.image(), r"^TRACE image \S+ 7 ", size)

    def copied(self, level, image=CHECKER):
        handle = self.entries[self.created(*image)].split()[2]
        return next(index for index, line in enumerate(self.entries) if re.match(rf"TRACE region \S+ {handle} \S+ {level} ", line))

    def copy_level(self, level, key, value, image=CHECKER):
        self.write(self.copied(level, image), rf"^TRACE region(?: \S+){{{WRITTEN[key] + 2}}} ", value)

    def drop_last_copy(self):
        del self.entries[self.copied(6)]

    def repeat_upload(self):
        first, end = self.copied(0), self.copied(6) + 1
        self.entries[end:end] = self.entries[first:end]

    def staging(self, transfer):
        copy = self.index(f"TRACE {transfer} ")
        buffer = self.entries[copy].split()[4]
        return self.last(f"TRACE create {buffer} ", copy), copy, self.index(f"TRACE release {buffer} ", copy)

    def failed(self, kind, start):
        created = next(index for index in range(start, len(self.entries)) if re.match(rf"TRACE create \S+ {kind} ", self.entries[index]))
        handle = self.entries[created].split()[2]
        return self.index(f"TRACE release {handle} ", created), 1, [handle]

    def rename_failed(self, kind):
        release, count = super().rename_failed(kind)
        self.write(self.index("TRACE create failed-"), rf" {kind} \S+ ", 0)
        return release, count

    def hint(self):
        return self.index(CLEAR_HINT)

    def print_hint(self, *lines):
        index = self.hint()
        self.entries[index:index + 1] = [f"{line}\n" for line in lines]

    def print_hint_later(self):
        self.entries.append(self.entries.pop(self.hint()))


class Allocation:
    def __init__(self, log, kind, created):
        key, handle = kind.lower(), field(log.entries[created], f"p{kind}")
        self.bound = log.call(f"vkBind{kind}Memory", created, **{key: handle})
        self.memory = field(log.entries[self.bound], "memory")
        self.allocated = log.call_before("vkAllocateMemory", self.bound, pMemory=self.memory)
        self.queries = [index for index in range(created, self.bound) if log.entries[index].startswith(f"vkGet{kind}MemoryRequirements")]
        self.size, self.alignment = (int(field(log.entries[self.queries[0]], name)) for name in ("size", "alignment"))
        self.destroyed = log.call(f"vkDestroy{kind}", self.bound, **{key: handle})
        self.freed = log.call("vkFreeMemory", self.bound, memory=self.memory)


class Vulkan(Log):
    BIND, TEXTURE = "vkCmdBindDescriptorSets(", r"pDescriptorSets\[0\]:.* = "
    SELECT, PIPELINE = "vkCmdBindPipeline(", r"^\s+pipeline:.* = "
    DRAWS, WAIT, SUBMIT = ("vkCmdDraw(", "vkCmdDrawIndexed("), "vkWaitForFences(", "vkQueueSubmit("
    SIZE, HALF_SIZE = r"^\s+size:.* = ", STAGED // 2
    SAMPLER = r"pDescriptorSets\[1\]:.* = "

    def matches(self, index, name, fields):
        return self.entries[index].startswith(f"{name}(") and all(field(self.entries[index], key) == str(value) for key, value in fields.items())

    def call(self, name, after=0, **fields):
        return next(index for index in range(after, len(self.entries)) if self.matches(index, name, fields))

    def call_before(self, name, before, **fields):
        return next(index for index in reversed(range(before)) if self.matches(index, name, fields))

    def set(self, index, **fields):
        for key, value in fields.items():
            self.write(index, rf"^\s+{key}:.* = ", value)

    def set_region(self, command, regions, region, fields):
        copy = self.call(command, regionCount=regions)
        for key, value in fields.items():
            self.write(copy, rf"^\s+pRegions\[{region}\]:(?s:.*?)^\s+{key}:.* = ", value)

    def set_level(self, level, levels=7, **fields):
        self.set_region("vkCmdCopyBufferToImage", levels, level, fields)

    def set_readback(self, **fields):
        self.set_region("vkCmdCopyImageToBuffer", 1, 0, fields)

    def copy_level(self, level, key, value, image=CHECKER):
        name, unit = {"offset": ("bufferOffset", 1), "height": ("height", 1), "pitch": ("bufferRowLength", 4)}[key]
        self.set_level(level, image[1], **{name: value // unit})

    def drop_last_copy(self):
        copy = self.call("vkCmdCopyBufferToImage", regionCount=7)
        self.set(copy, regionCount=6)
        self.entries[copy] = re.sub(r"^\s+pRegions\[6\]:(?s:.*)", "", self.entries[copy], flags=re.MULTILINE)

    def repeat_upload(self):
        copy = self.call("vkCmdCopyBufferToImage", regionCount=7)
        self.entries.insert(copy, self.entries[copy])

    def set_region_count(self, count):
        self.set(self.call("vkCmdCopyBufferToImage", regionCount=7), regionCount=count)

    def created(self, extent, levels):
        width, height = extent.split("x")
        return self.call("vkCreateImage", width=width, height=height, mipLevels=levels)

    def set_image(self, image, **fields):
        self.set(self.created(*image), **fields)

    def resize_image(self, image, extent):
        width, height = extent.split("x")
        self.set_image(image, width=width, height=height)

    def set_image_levels(self, image, levels):
        self.set_image(image, mipLevels=levels)

    def set_view(self, first, levels):
        created = self.created(*CHECKER)
        view = self.call("vkCreateImageView", created, image=field(self.entries[created], "pImage"))
        self.set(view, baseMipLevel=first, levelCount=levels)

    def staging(self, transfer):
        command, key = {"upload": ("vkCmdCopyBufferToImage", "srcBuffer"), "readback": ("vkCmdCopyImageToBuffer", "dstBuffer")}[transfer]
        copy = self.call(command)
        buffer = field(self.entries[copy], key)
        return self.call_before("vkCreateBuffer", copy, pBuffer=buffer), copy, self.call("vkDestroyBuffer", copy, buffer=buffer)

    def failed(self, kind, start):
        name = {"BUFFER": "Buffer", "TEXTURE2D": "Image"}[kind]
        allocation = Allocation(self, name, self.call(f"vkCreate{name}", start))
        handle = field(self.entries[allocation.destroyed], name.lower())
        return allocation.destroyed, allocation.freed + 1 - allocation.destroyed, [handle, allocation.memory]

    def allocation(self, owner):
        if owner == "image":
            return Allocation(self, "Image", self.created(*CHECKER))
        return Allocation(self, "Buffer", self.staging(owner)[0])

    def allocate(self, owner, size=0, extra=0):
        found = self.allocation(owner)
        self.set(found.allocated, allocationSize=size or found.size + extra)

    def demand(self, owner, size, queries=slice(None)):
        for index in self.allocation(owner).queries[queries]:
            self.set(index, size=size)

    def demand_and_allocate(self, owner, size):
        self.demand(owner, size)
        self.allocate(owner, size)

    def bind_image_at(self, steps, extra):
        found = self.allocation("image")
        offset = int(found.alignment * steps)
        self.set(found.allocated, allocationSize=found.size + offset + extra)
        self.set(found.bound, memoryOffset=offset)

    def share_allocation(self, overlap):
        image, buffer = self.allocation("image"), self.allocation("readback")
        start = (-(-image.size // buffer.alignment) - overlap) * buffer.alignment
        self.set(image.allocated, allocationSize=start + buffer.size)
        self.set(buffer.bound, memory=image.memory, memoryOffset=start)

    def bind_to_unknown(self, owner):
        self.set(self.allocation(owner).bound, memory="unknown")

    def free_before_destroy(self, owner):
        found = self.allocation(owner)
        self.move(found.freed, found.destroyed)

    def free_before_wait(self, transfer):
        self.move(self.allocation(transfer).freed, self.index(self.WAIT, self.staging(transfer)[1]))

    def free_later(self):
        freed = self.allocation("image").freed
        self.move(freed, self.call("vkFreeMemory", freed + 1) + 1)

    def reset_fence_after_cleanup(self):
        reset = self.call("vkResetFences", self.staging("readback")[1])
        self.move(reset, self.allocation("readback").freed + 1)

    def last_wait(self):
        return self.call("vkWaitForFences", self.index("BEGIN restarted"), fenceCount=3)

    def wait_for_any(self):
        self.set(self.last_wait(), waitAll=0)

    def wait_for_any_first(self):
        wait = self.last_wait()
        self.entries.insert(wait, self.entries[wait])
        self.set(wait, waitAll=0)

    def set_sampler(self, mode, **state):
        self.set(self.call("vkCreateSampler", mipmapMode=mode), **state)

    def swap_sampler(self):
        linear, trilinear = (self.binding(FIRST, position) for position in (LINEAR_DRAWS[0], TRILINEAR_DRAW))
        self.write(trilinear, self.SAMPLER, self.value(linear, self.SAMPLER))

    def bind_without_sampler(self):
        index = self.binding(FIRST, LINEAR_DRAWS[0])
        self.entries[index] = re.sub(r"\n\s+pDescriptorSets\[1\]:.*", "", self.entries[index])
        self.set(index, descriptorSetCount=1)

    def transfer(self, name):
        copy = self.call("vkCmdCopyBufferToImage")
        self.entries.insert(copy, self.entries[copy].replace("vkCmdCopyBufferToImage", name, 1))


def presented(marker):
    history = EVIDENCE["frames"]
    step = next(step for step in range(history.index(marker), len(history)) if history[step][0] == "frame")
    return step + 1, history[step][1]


def misread(marker, changes):
    step, draws = presented(marker)
    found = [changes.get(position, draw) for position, draw in enumerate(draws)]
    return re.escape(f"step {step} expected {frame(*draws)}, found {frame(*found)}")


def with_levels(levels, positions=()):
    _, draws = presented(FIRST)
    positions = positions or [position for position, draw in enumerate(draws) if draw[:2] == FULL]
    return misread(FIRST, {position: (draws[position][0], levels, draws[position][2]) for position in positions})


def pending(details):
    return f"released {details} before its last use completed"


def freed_first(details):
    return rf"the renderer freed memory before it destroyed \['{details}'\]"


def miscopied(image, level, *placed):
    return re.escape(f"level {level} of {image} was copied from {placed}, but ") + r"\[.*\] was written"


def misfit(image, level, extent):
    return re.escape(f"level {level} of {image} received {extent} texels, but its levels measure [(") + r".*\)\]"


def misplaced(name):
    return rf"{name} was staged in BUFFER \d+x1 at \[.*\], expected \d+ bytes at \[.*\]"


def misread_back(*placed):
    return re.escape(f"a readback of {IMAGE} was copied to {placed}, expected (0, 64, 64, 256)")


def cleanup(step, wanted, found):
    return re.escape(f"step {step} expected {('unused', wanted)}, found {found}")


VALID = [
    ("untouched log", None),
    ("view that shows all remaining levels", lambda log: log.set_view(0, ALL_REMAINING)),
    ("unused binding before the sprite binding", lambda log: log.bind_first(SPRITE_DRAW, "target")),
    ("unused binding before the plain marker", lambda log: log.bind_before_marker()),
    ("longer rows for a level of one row", lambda log: log.write_and_copy_level(6, "pitch", 512)),
    ("longer rows written for a level of one row", lambda log: log.write_level(6, "pitch", 512)),
    ("longer rows for a level of two texels", lambda log: log.write_and_copy_level(1, "pitch", 512, ODD)),
]
BROKEN = [
    ("trilinear view of one level", lambda log: log.set_view(0, 1), with_levels(1)),
    ("trilinear view of three levels", lambda log: log.set_view(0, 3), with_levels(3)),
    ("trilinear view without the last level", lambda log: log.set_view(0, 6), with_levels(6)),
    ("trilinear view that starts at level 1", lambda log: log.set_view(1, 6), "a texture view starts at level 1"),
    ("trilinear view past the last level", lambda log: log.set_view(0, 8), "a texture view shows 8 levels of an image with 7"),
    ("mesh that reads the target", lambda log: log.read_instead(1, "target"), misread(FIRST, {1: ("target", 1, 1)})),
    ("checker sprite that reads the target", lambda log: log.read_instead(SPRITE_DRAW, "target"), misread(FIRST, {SPRITE_DRAW: TARGET_SPRITE})),
    ("checker sprite that reads the font", lambda log: log.read_instead(SPRITE_DRAW, "font"), misread(FIRST, {SPRITE_DRAW: TEXT})),
    ("target sprite that reads the checker", lambda log: log.read_instead(TARGET_DRAW, "checker"), misread(FIRST, {TARGET_DRAW: SPRITE})),
    ("text that reads the checker", lambda log: log.read_instead(TEXT_DRAW, "checker"), misread(FIRST, {TEXT_DRAW: SPRITE})),
    ("reduced sprite that reads the white texture", lambda log: log.read_instead(REDUCED_SPRITE_DRAW, "white", VARIANTS),
     misread(VARIANTS, {REDUCED_SPRITE_DRAW: (6, "white x1", 1)})),
    ("checker sprite that keeps the trilinear binding", lambda log: log.keep_binding(SPRITE_DRAW), misread(FIRST, {SPRITE_DRAW: (6, *FULL)})),
    ("target sprite that keeps the checker binding", lambda log: log.keep_binding(TARGET_DRAW), misread(FIRST, {TARGET_DRAW: SPRITE})),
    ("sprites drawn by the untextured pipeline", lambda log: log.draw_sprites_without_texture(),
     misread(FIRST, dict.fromkeys((SPRITE_DRAW, TARGET_DRAW, TEXT_DRAW), PLAIN))),
    ("upload buffer released before the wait", lambda log: log.release_before_wait("upload"), pending(READBACK)),
    ("readback buffer released before the wait", lambda log: log.release_before_wait("readback"), pending(READBACK)),
    ("readback buffer of half the size", lambda log: log.halve_readback(),
     f"a readback of {IMAGE} needs {STAGED} bytes, not BUFFER {STAGED // 2}x1"),
    *((f"{image[0]} image created as {extent}", lambda log, image=image, extent=extent: log.resize_image(image, extent),
       misfit(f"TEXTURE2D {extent}", 0, image[0]))
      for image, extent in ((ONE, "2x1"), (ONE, "1x2"), (ODD, "3x5"), (ODD, "5x4"), (STATIC, "64x32"), (CHECKER, "65x64"))),
    ("level 1 written and copied without its last row", lambda log: log.write_and_copy_level(1, "height", 31), misfit(IMAGE, 1, "32x31")),
    ("image and view without the last level", lambda log: log.remove_last_level(), rf"{IMAGE} received \[.*\], but \[.*\] was written"),
    ("last level never copied", lambda log: log.drop_last_copy(), r"an execution fills 6 of the 7 levels \[.*\]"),
    ("every level copied twice", lambda log: log.repeat_upload(), miscopied(IMAGE, 0, 0, 64, 64, 256)),
    ("level written but never copied", lambda log: log.write_extra_level(), rf"{IMAGE} received \[.*\], but \[.*\] was written"),
    ("levels copied before any was written", lambda log: log.write_nothing(), miscopied(IMAGE, 0, 0, 64, 64, 256)),
    ("level 1 written and copied with longer rows", lambda log: log.write_and_copy_level(1, "pitch", 512), misplaced("checker x7")),
    ("one row written and copied with rows below its width", lambda log: log.write_and_copy_level(1, "pitch", 4, ODD), misplaced("odd x3")),
]
FAILED_UPLOAD = [
    ("untouched log", None, None),
    ("failed buffer released after the retry", lambda log: log.keep_failed("BUFFER"), cleanup(2, "BUFFER", ("unused", "TEXTURE2D"))),
    ("failed image released after the retry", lambda log: log.keep_failed("TEXTURE2D"), cleanup(3, "TEXTURE2D", ("copy", BASE[0]))),
    ("failed buffer never released", lambda log: log.leak_failed("BUFFER"), r"shutdown left \['BUFFER \d+x1'(?:, 'MEMORY \d+')?\]"),
    ("failed image never released", lambda log: log.leak_failed("TEXTURE2D"), rf"shutdown left \['{IMAGE}'(?:, 'MEMORY \d+')?\]"),
]


def hints(expected, *found):
    return re.escape(f"expected warning 820 {expected} times in full, found {list(found)}")


VALID_D3D12 = [
    ("image without padding", lambda log: log.set_image_bytes(TEXELS)),
    ("image with more padding", lambda log: log.set_image_bytes(8 * TEXELS)),
    ("performance hint printed later", lambda log: log.print_hint_later()),
    ("longer row pitch for a level of one row", lambda log: log.copy_level(6, "pitch", 512)),
]
BROKEN_D3D12 = [
    ("image one byte smaller than its texels", lambda log: log.set_image_bytes(TEXELS - 1),
     f"{IMAGE} holds {TEXELS} texel bytes in an image of {TEXELS - 1} bytes"),
    ("level 1 copied with twice its row pitch", lambda log: log.copy_level(1, "pitch", 512), miscopied(IMAGE, 1, 16384, 32, 32, 512)),
    ("level 1 copied from its second row", lambda log: log.copy_level(1, "offset", 16640), miscopied(IMAGE, 1, 16640, 32, 32, 256)),
    ("image with a level that no copy fills", lambda log: log.set_image_levels(STATIC, 2),
     re.escape("an execution fills 1 of the 2 levels [(64, 64), (32, 32)]")),
    ("one row copied with a pitch between two alignments", lambda log: log.copy_level(6, "pitch", 260), miscopied(IMAGE, 6, 32256, 1, 1, 260)),
    ("one row written and copied between two alignments", lambda log: log.write_and_copy_level(6, "pitch", 260), misplaced("checker x7")),
    ("sprite that reads every level", lambda log: log.read_instead(SPRITE_DRAW, "every level"), misread(FIRST, {SPRITE_DRAW: (6, *FULL)})),
    ("missing performance hint", lambda log: log.print_hint(), hints(1)),
    ("performance hint printed twice", lambda log: log.print_hint(CLEAR_HINT, CLEAR_HINT), hints(1, CLEAR_HINT, CLEAR_HINT)),
    ("performance hint with more text", lambda log: log.print_hint(f"{CLEAR_HINT} Again."), hints(1, f"{CLEAR_HINT} Again.")),
    ("performance hint cut short", lambda log: log.print_hint(CLEAR_HINT[:-10]), re.escape(CLEAR_HINT[:-10])),
    ("another warning", lambda log: log.print_hint(CLEAR_HINT, "Direct3D 12 WARNING 821 other"), "Direct3D 12 WARNING 821 other"),
]
VALID_VULKAN = [
    ("allocation one byte larger than required", lambda log: log.allocate("image", extra=1)),
    ("driver that pads images more", lambda log: log.demand_and_allocate("image", 8 * TEXELS)),
    ("driver that pads no image", lambda log: log.demand_and_allocate("image", TEXELS)),
    ("image bound at its alignment", lambda log: log.bind_image_at(1, 0)),
    ("image and buffer side by side in one allocation", lambda log: log.share_allocation(0)),
    ("memory freed later than its image", lambda log: log.free_later()),
    ("fence reset after the readback cleanup", lambda log: log.reset_fence_after_cleanup()),
    ("wait for any of three fences before a wait for all", lambda log: log.wait_for_any_first()),
    ("trilinear sampler that stops at the last level", lambda log: log.set_sampler(LINEAR_MODE, maxLod=6)),
    ("bilinear sampler that still rounds to level 0", lambda log: log.set_sampler(NEAREST_MODE, maxLod=0.25)),
    ("bilinear sampler that blends level 0 alone", lambda log: log.set_sampler(NEAREST_MODE, mipmapMode=LINEAR_MODE)),
    ("level 1 copied with its width as row length", lambda log: log.set_level(1, bufferRowLength=32)),
    ("longer row length for a level of one row", lambda log: log.set_level(6, bufferRowLength=8)),
    ("larger image height for a level of one slice", lambda log: log.set_level(1, bufferImageHeight=40)),
    ("readback with its width as row length", lambda log: log.set_readback(bufferRowLength=64)),
]
BROKEN_VULKAN = [
    ("image allocation of 1024 bytes", lambda log: log.allocate("image", 1024),
     rf"{IMAGE} needs \d+ bytes at byte 0 of a memory allocation of 1024"),
    ("image allocation one byte too small", lambda log: log.allocate("image", extra=-1),
     rf"{IMAGE} needs \d+ bytes at byte 0 of a memory allocation of \d+"),
    ("image requirement one byte smaller than its texels", lambda log: log.demand("image", TEXELS - 1),
     f"{IMAGE} holds {TEXELS} texel bytes in an image of {TEXELS - 1} bytes"),
    ("image requirement and allocation of 1024 bytes", lambda log: log.demand_and_allocate("image", 1024),
     f"{IMAGE} holds {TEXELS} texel bytes in an image of 1024 bytes"),
    ("requirement that changes between two queries", lambda log: log.demand("image", TEXELS, slice(1)),
     r"the memory requirements of one image changed from \(\d+, \d+\) to \(\d+, \d+\)"),
    ("requirement smaller than the readback buffer", lambda log: log.demand("readback", STAGED - 1),
     f"{READBACK} requires only {STAGED - 1} bytes of memory"),
    ("readback allocation of 1024 bytes", lambda log: log.allocate("readback", 1024),
     rf"{READBACK} needs \d+ bytes at byte 0 of a memory allocation of 1024"),
    ("image bound between two alignments", lambda log: log.bind_image_at(0.5, 0),
     rf"{IMAGE} starts at byte \d+ of its memory, not at a multiple of \d+"),
    ("image bound one byte past the end of its memory", lambda log: log.bind_image_at(1, -1),
     rf"{IMAGE} needs \d+ bytes at byte \d+ of a memory allocation of \d+"),
    ("image and buffer over each other in one allocation", lambda log: log.share_allocation(1),
     rf"{READBACK} overlaps the memory of \['{IMAGE}'\]"),
    ("buffer bound to unknown memory", lambda log: log.bind_to_unknown("readback"),
     f"{READBACK} was bound to memory unknown outside its lifetime"),
    ("memory freed before its image is destroyed", lambda log: log.free_before_destroy("image"), freed_first(IMAGE)),
    ("memory freed before its readback buffer is destroyed", lambda log: log.free_before_destroy("readback"), freed_first(READBACK)),
    ("upload memory freed before the wait", lambda log: log.free_before_wait("upload"), pending(r"MEMORY \d+")),
    ("readback memory freed before the wait", lambda log: log.free_before_wait("readback"), pending(r"MEMORY \d+")),
    ("wait for any of three fences", lambda log: log.wait_for_any(), "commands reset before earlier work completed"),
    ("trilinear sampler that stops at level 2", lambda log: log.set_sampler(LINEAR_MODE, maxLod=2), with_levels(3)),
    ("trilinear sampler that stops between levels 2 and 3", lambda log: log.set_sampler(LINEAR_MODE, maxLod=2.25), with_levels(4)),
    ("trilinear sampler that stops halfway to the last level", lambda log: log.set_sampler(LINEAR_MODE, maxLod=5.5),
     re.escape("a sampler stops at level 5.5 and never reads level 6 alone")),
    ("trilinear sampler that reads only level 0", lambda log: log.set_sampler(LINEAR_MODE, maxLod=0), with_levels(1)),
    ("trilinear sampler that reads the nearest level", lambda log: log.set_sampler(LINEAR_MODE, mipmapMode=NEAREST_MODE),
     "a sampler reads 7 levels without blending them"),
    ("bilinear sampler that rounds to level 1", lambda log: log.set_sampler(NEAREST_MODE, maxLod=0.5),
     "a sampler reads 2 levels without blending them"),
    ("trilinear draw with the bilinear sampler", lambda log: log.swap_sampler(), misread(FIRST, {TRILINEAR_DRAW: (*BASE, 1)})),
    ("linear draw without its sampler", lambda log: log.bind_without_sampler(),
     "a draw binds 1 texture and sampler sets from set 0, but its layout has 2"),
    *((f"trilinear sampler with another {key}", lambda log, key=key, value=value: log.set_sampler(LINEAR_MODE, **{key: value}),
       re.escape(f"a sampler has {({key: value})}")) for key, value in {
           "magFilter": "VK_FILTER_NEAREST", "minFilter": "VK_FILTER_NEAREST", "mipLodBias": "1", "minLod": "1", "anisotropyEnable": "1",
           "addressModeU": "VK_SAMPLER_ADDRESS_MODE_REPEAT", "addressModeV": "VK_SAMPLER_ADDRESS_MODE_REPEAT"}.items()),
    ("level 1 copied with four extra texels in each row", lambda log: log.set_level(1, bufferRowLength=36), miscopied(IMAGE, 1, 16384, 32, 32, 144)),
    ("level 1 copied from its second row", lambda log: log.set_level(1, bufferOffset=16512), miscopied(IMAGE, 1, 16512, 32, 32, 128)),
    ("one row copied with a row length below its width", lambda log: log.set_level(1, levels=3, bufferRowLength=1),
     miscopied("TEXTURE2D 5x3", 1, 60, 2, 1, 4)),
    *((f"level 1 copied with another {key}", lambda log, key=key, value=value: log.set_level(1, **{key: value}),
       re.escape(f"a copy of level 1 has {({key: value})}")) for key, value in {
           "x": "1", "y": "1", "z": "1", "depth": "2", "baseArrayLayer": "1", "layerCount": "2"}.items()),
    *((f"image created with another {key}", lambda log, key=key: log.set_image(CHECKER, **{key: 2}), re.escape(f"an image has {({key: '2'})}"))
      for key in ("depth", "arrayLayers")),
    ("call that copies fewer regions than it lists", lambda log: log.set_region_count(6), "a call copies 6 regions but lists 7"),
    ("readback with four extra texels in each row", lambda log: log.set_readback(bufferRowLength=68), misread_back(0, 64, 64, 272)),
    ("readback written past the start of its buffer", lambda log: log.set_readback(bufferOffset=4), misread_back(4, 64, 64, 256)),
    ("readback of half the rows", lambda log: log.set_readback(height=32), misread_back(0, 64, 32, 256)),
    ("readback of two layers", lambda log: log.set_readback(layerCount=2), re.escape("a copy of level 0 has {'layerCount': '2'}")),
    *((f"level written by {name}", lambda log, name=name: log.transfer(name), "a blit replaced the CPU mip reduction")
      for name in ("vkCmdBlitImage", "vkCmdBlitImage2")),
    *((f"extra transfer by {name}", lambda log, name=name: log.transfer(name), f"the trace check cannot read {name}")
      for name in ("vkCmdCopyBufferToImage2", "vkCmdCopyImage", "vkCmdClearColorImage", "vkCmdUpdateBuffer")),
]
RENDERERS = {"vulkan": (Vulkan, VALID_VULKAN, BROKEN_VULKAN), "d3d12": (D3d12, VALID_D3D12, BROKEN_D3D12)}
SWAPPED = {
    "base": (with_levels(1), r"first trilinear strip at 312, 154 gave red values \[.*\]"),
    "chain": (with_levels(7, LINEAR_DRAWS), r"first linear strip at 192, 154 gave red values \[(?:(?:119|120|121)(?:, )?)+\]"),
}
RECOVERY_FRAMES = [
    ("untouched frames", None, None),
    *((f"{name} frame missing", lambda folder, name=name: (folder / f"{name}.bmp").unlink(), f"missing frame {name}")
      for name in ("nearest-only", "nearest-again", "recovered")),
    *((f"smooth frame in place of {name}", lambda folder, name=name: shutil.copy(folder / "recovered.bmp", folder / f"{name}.bmp"),
       rf"{name} \(8[48], 55\) \(.*\), expected \(.*\) \+/- 0") for name in ("nearest-only", "nearest-again")),
    ("nearest frame in place of recovered", lambda folder: shutil.copy(folder / "nearest-again.bmp", folder / "recovered.bmp"),
     r"recovered \(88, 55\) \(240, 16, 40\), expected \(120, 16, 40\) \+/- 1"),
]


def judge_trace(backend, probe, log, folder):
    path = folder / "fixture.log"
    path.write_text("".join(log.entries), encoding="utf-8", newline="\n")
    try:
        with contextlib.redirect_stdout(io.StringIO()):
            check(backend, probe, path)
    except SystemExit as error:
        return str(error)
    return "PASS"


def judge_pixels(folder, *options):
    result = subprocess.run([sys.executable, "-B", PIXELS, folder, *options], capture_output=True, text=True)
    if not result.returncode:
        return "PASS"
    return result.stderr.strip().splitlines()[-1].replace("ValueError: ", "FAIL ", 1)


def edited_traces(run, backend, folder):
    renderer, valid, broken = RENDERERS[backend]
    frames = [*((name, edit, None) for name, edit in [*VALID, *valid]), *BROKEN, *broken]
    hinted = [("performance hint without a target", lambda log: log.entries.append(f"{CLEAR_HINT}\n"), hints(0, CLEAR_HINT))]
    for probe, source, cases in (("frames", "trace", frames), ("upload", "upload", FAILED_UPLOAD + hinted * (backend == "d3d12"))):
        path = run / f"{source}-{backend}/fixture.log"
        original = renderer(path).entries
        for name, edit, reason in cases:
            log = renderer(path)
            if edit:
                edit(log)
                if log.entries == original:
                    raise SystemExit(f"FAIL {name} changed nothing on {backend}")
            yield f"{source}: {name}", reason, judge_trace(backend, probe, log, folder)


def swapped_runs(run, backend, folder):
    renderer, _, _ = RENDERERS[backend]
    for probe, (levels, pixels) in SWAPPED.items():
        captured = run / f"{probe}-{backend}"
        yield f"{probe}: live trace", levels, judge_trace(backend, "frames", renderer(captured / "fixture.log"), folder)
        yield f"{probe}: live pixels", pixels, judge_pixels(captured)


def edited_frames(run, backend, folder):
    for name, edit, reason in RECOVERY_FRAMES:
        for frame_name in ("nearest-only", "nearest-again", "recovered"):
            shutil.copy(run / f"mesh-missing-{backend}/{frame_name}.bmp", folder)
        if edit:
            edit(folder)
        yield f"package pixels: {name}", reason, judge_pixels(folder, "--recovery", "package")
    captured = run / f"upload-{backend}"
    yield "upload pixels: untouched frame", None, judge_pixels(captured, "--recovery", "upload")
    yield "upload pixels: judged as a package run", "missing frame nearest-only", judge_pixels(captured, "--recovery", "package")


def main(run):
    judged = wrong = 0
    with tempfile.TemporaryDirectory() as folder:
        for backend in RENDERERS:
            for judge in edited_traces, swapped_runs, edited_frames:
                for name, reason, found in judge(run, backend, Path(folder)):
                    correct = found == "PASS" if reason is None else re.fullmatch(f"FAIL (?:{reason})", found)
                    judged += 1
                    wrong += not correct
                    print(f"{'ok   ' if correct else 'WRONG'} {backend:6} {name:68} {found}")
    if wrong:
        raise SystemExit(f"FAIL the checks misjudged {wrong} of {judged} inputs")
    print(f"PASS the checks judged {judged} inputs correctly")


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description="Edit real mesh filtering traces and frames and verify the verdicts of both checks.")
    parser.add_argument("run", type=Path, help="folder with the PROBE-BACKEND runs of the filtering scenario")
    main(parser.parse_args().run)
