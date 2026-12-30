import argparse
import contextlib
import io
import re
import shutil
import subprocess
import sys
import tempfile
from pathlib import Path

from filtering_trace import (ALL_REMAINING, BASE, CLEANUP, CLEAR_HINT, EVIDENCE, FAILED_UPLOAD, FIRST_LEVEL, FULL, KINDS, SPRITE, TARGET_SPRITE, TEXT,
                             UPLOADED, check)
from solid_mesh import frame, read_log

ROOT = Path(__file__).parents[2]
PIXELS = Path(__file__).parents[1] / "filtering.py"
FIRST, VARIANTS, LINEAR, RESTARTED = "BEGIN first", "BEGIN variants", "BEGIN linear", "BEGIN restarted"
SPRITE_DRAW, TARGET_DRAW, TEXT_DRAW, MARKER_DRAW = range(16, 20)
NEAREST_DRAW, REPEATED_DRAW, LATER_NEAREST_DRAW, LATER_LINEAR_DRAW = 1, 2, 13, 14
LINEAR_DRAW, TRILINEAR_DRAW, LIT_DRAW, LIT_TRILINEAR_DRAW = range(3, 7)
LIT_NEAREST_DRAW, WHITE_DRAW, REDUCED_SPRITE_DRAW = 18, 31, 33
SOURCES = {"checker": (FIRST, 1), "target": (FIRST, 7), "font": (FIRST, TEXT_DRAW), "white": (VARIANTS, WHITE_DRAW)}
IMAGE, STAGED, STAGING = "TEXTURE2D 64x64", 16384, r"BUFFER \d+x1"
TEXELS = 4 * sum(4 ** level for level in range(7))
NEAREST_MODE, LINEAR_MODE = "VK_SAMPLER_MIPMAP_MODE_NEAREST", "VK_SAMPLER_MIPMAP_MODE_LINEAR"
STATIC, CHECKER, ODD, ONE, FONT = ("64x64", 1), ("64x64", 7), ("5x3", 3), ("1x1", 1), ("128x128", 1)
WRITTEN = {"offset": 2, "height": 4, "pitch": 5, "digest": 6}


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
        return self.entries[self.last(self.BIND, self.draw(marker, position))]

    def redraw(self, start, marker, position, state, restored):
        draw = self.draw(marker, position)
        previous = self.draw(marker, position - 1) if position else self.index(f"{marker}\n")
        kept = [entry for entry in self.entries[previous + 1:draw] if not entry.startswith(start)]
        self.entries[previous + 1:draw + 1] = [*kept, *state, self.entries[draw], restored]

    def rebind(self, position, *binds, marker=FIRST):
        self.redraw(self.BIND, marker, position, binds, self.binding(marker, position))

    def draw_like(self, position, other):
        selected, wanted = (self.entries[self.last(self.SELECT, self.draw(FIRST, number))] for number in (position, other))
        self.redraw(self.SELECT, FIRST, position, [wanted], selected)

    def read_instead(self, position, name, marker=FIRST):
        self.rebind(position, self.binding(*SOURCES[name]), marker=marker)

    def bind_first(self, position, name):
        self.rebind(position, self.binding(*SOURCES[name]), self.binding(FIRST, position))

    def draw_sprites_without_texture(self):
        for position in SPRITE_DRAW, TARGET_DRAW, TEXT_DRAW:
            self.draw_like(position, 0)

    def destroy_early(self, kind):
        self.move(self.destroyed(kind), self.last(self.SUBMIT, len(self.entries)) + 1)

    def destroy_before_frame(self, kind):
        self.move(self.destroyed(kind), self.last(self.BEGUN, self.last(self.SUBMIT, len(self.entries))))

    def leak(self, kind):
        del self.entries[self.destroyed(kind)]

    def repeat(self, index):
        self.entries.insert(index, self.entries[index])

    def keep_lit_texture(self):
        self.rebind(LIT_TRILINEAR_DRAW, self.binding(FIRST, LIT_DRAW))

    def drop_draw(self):
        del self.entries[self.draw(FIRST, MARKER_DRAW)]

    def mesh_copy(self):
        return self.index(self.MESH_COPY, self.index(RESTARTED))

    def overlap_pending_meshes(self):
        second = self.index("TRACE staged ", self.index("TRACE staged ") + 1)
        self.write(second, r"^TRACE staged(?: \S+){3} ", 100)

    def overwrite_staging(self):
        copy = self.mesh_copy()
        write = self.last("TRACE staged ", copy)
        self.entries.insert(self.index(self.WAIT, copy), self.entries[write])

    def draw_one_triangle(self):
        self.count_indices(3)
        write = self.last("TRACE staged ", self.mesh_copy())
        self.entries[write] = re.sub(r"\[.*\]", "[0, 1, 2]", self.entries[write])
        self.change_copy("size", 80 + 3 * 4)

    def create_while_rejecting(self):
        end = self.index("END rejected uploads")
        self.move(end, self.index(self.CREATED, end) + 1)

    def halve_font(self):
        self.write_and_copy_level(0, "height", 64, FONT)
        self.resize_image(FONT, "128x64")

    def drop_result(self):
        self.entries = [entry for entry in self.entries if not entry.startswith("PASS ")]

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

    def write_out_of_order(self):
        self.move(self.staged(2), self.staged(1))

    def write_submitted(self):
        submitted = self.index(self.SUBMIT, self.staging("upload")[1])
        self.entries.insert(submitted + 1, self.entries[self.index("TRACE level ")])

    def write_nothing(self):
        del self.entries[self.staged(0):self.staged(6) + 1]

    def remove_last_level(self):
        self.set_view(0, 6)
        self.set_image_levels(CHECKER, 6)

    def release_before_wait(self, transfer):
        _, copy, released = self.staging(transfer)
        self.move(released, self.index(self.WAIT, copy))

    def double_readback(self):
        self.resize("readback", 2 * int(self.value(self.staging("readback")[0], self.SIZE).removesuffix("x1")))

    def change_padding(self):
        self.set_image_bytes(2 * TEXELS if self.image_bytes() == TEXELS else TEXELS)

    def relabel(self, kind, start, label):
        release, count, handles = self.failed(kind, start)
        for index in range(start, release + count):
            for number, handle in enumerate(handles):
                self.entries[index] = self.entries[index].replace(handle, f"{label}-{number}")
        return release, count

    def rename_failed(self, kind):
        return self.relabel(kind, self.index(FAILED_UPLOAD), "failed")

    def keep_failed(self, kind, until):
        release, count = self.rename_failed(kind)
        self.move(release, self.index(until, release) + 1, count)

    def leak_failed(self, kind):
        release, count = self.rename_failed(kind)
        del self.entries[release:release + count]

    def swap_failed(self):
        start = self.index(FAILED_UPLOAD)
        (first, count, _), (second, length, _) = sorted(self.failed(kind, start) for kind in UPLOADED)
        self.move(first, second + length, count)

    def write_failed(self):
        release, _, handles = self.failed("BUFFER", self.index(FAILED_UPLOAD))
        self.entries.insert(release, self.entries[self.index("TRACE level ", release)])
        self.write(release, "^TRACE level ", self.mapped(*handles))

    def copy_failed(self):
        start = self.index("TRACE level ")
        upload = "".join(self.entries[start:self.index(self.SUBMIT, start) + 1])
        released = [self.relabel(kind, self.index(FAILED_UPLOAD), kind)[0] for kind in UPLOADED]
        for kind, release in zip(UPLOADED, released):
            for number, retried in enumerate(self.failed(kind, release)[2]):
                upload = upload.replace(retried, f"{kind}-{number}")
        self.entries[min(released):min(released)] = re.split(r"^(?=\S)", upload, flags=re.MULTILINE)


class D3d12(Log):
    MESH_COPY = "TRACE mesh_copy "

    def change_copy(self, key, value):
        index = self.mesh_copy()
        fields = self.entries[index].split()
        field = ("commands", "srcBuffer", "dstBuffer", "srcOffset", "dstOffset", "size").index(key)
        fields[2 + field] = str(value) if value is not None else fields[4]
        self.entries[index] = " ".join(fields) + "\n"

    def drop_sampler(self):
        del self.entries[self.last("TRACE sampling ", self.draw(FIRST, LINEAR_DRAW))]

    def swap_sampler(self):
        source = self.last("TRACE sampling ", self.draw(FIRST, LINEAR_DRAW))
        self.entries[self.last("TRACE sampling ", self.draw(FIRST, TRILINEAR_DRAW))] = self.entries[source]

    def filter_nearest_shading(self):
        slot = self.entries[self.last("TRACE sampling ", self.draw(VARIANTS, LIT_NEAREST_DRAW))].split()[-1]
        self.write(self.index(f"TRACE sampler {slot} "), r"^TRACE sampler \S+ ", "MIN_MAG_LINEAR_MIP_POINT")

    def repeat_vertices(self, slot):
        draw = self.draw(FIRST, LIT_DRAW)
        self.entries.insert(draw, f"TRACE repeated {self.entries[draw].split()[2]} {slot}\n")

    def advance_constants(self):
        del self.entries[self.last("TRACE repeated ", self.draw(FIRST, LIT_DRAW))]

    BIND, SELECT = "TRACE table ", "TRACE select "
    DRAWS, WAIT, SUBMIT = ("TRACE vertices ", "TRACE indexed "), "TRACE complete ", "TRACE execute "
    BEGUN, CREATED = "TRACE begin ", "TRACE create "
    SIZE = " BUFFER "

    def created(self, extent, levels):
        return next(index for index, line in enumerate(self.entries) if re.match(rf"TRACE create \S+ TEXTURE2D {extent} ", line)
                    and re.match(rf"TRACE image \S+ {levels} ", self.entries[index + 1]))

    def resize_image(self, image, extent):
        self.set_image_bytes(8 * TEXELS, image)
        self.write(self.created(*image), " TEXTURE2D ", extent)

    def set_image_levels(self, image, levels):
        self.set_image_bytes(8 * TEXELS, image)
        self.write(self.created(*image) + 1, r"^TRACE image \S+ ", levels)

    def set_image_format(self, image, texel_format):
        self.write(self.created(*image) + 1, r"^TRACE image(?: \S+){3} ", texel_format)

    def image(self):
        return self.created(*CHECKER) + 1

    def set_view(self, first, levels):
        view = self.index("TRACE view ", self.image())
        while not self.entries[view].endswith(" 0 7\n"):
            view = self.index("TRACE view ", view + 1)
        self.entries[view] = self.entries[view].replace(" 0 7\n", f" {first} {levels}\n")

    def image_bytes(self):
        return int(self.value(self.image(), r"^TRACE image \S+ 7 "))

    def set_image_bytes(self, size, image=CHECKER):
        self.write(self.created(*image) + 1, r"^TRACE image \S+ \d+ ", size)

    def resize(self, transfer, size):
        self.write(self.staging(transfer)[0], self.SIZE, f"{size}x1")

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

    def copy_backwards(self):
        first, end = self.copied(0), self.copied(6) + 1
        self.entries[first:end] = self.entries[first:end][::-1]

    def reuse_staging(self):
        later = self.index(f"{FIRST}\n")
        self.relabel("BUFFER", later, "kept")
        released, _ = self.relabel("BUFFER", self.created(*ONE), "kept")
        del self.entries[self.index("TRACE create kept", later)], self.entries[released]

    def staging(self, transfer):
        copy = self.index(f"TRACE {transfer} ")
        buffer = self.entries[copy].split()[4]
        return self.last(f"TRACE create {buffer} ", copy), copy, self.index(f"TRACE release {buffer} ", copy)

    def destroyed(self, kind):
        slot = self.binding(RESTARTED, 0).split()[-1]
        named = {"pipeline": r"TRACE pipeline (\S+)", "heap": r"TRACE create (\S+) HEAP ", "texture": rf"TRACE view {slot} (\S+)"}[kind]
        index, handle = [(index, found[1]) for index, line in enumerate(self.entries) if (found := re.match(named, line))][-1]
        return self.index(f"TRACE release {handle} ", index)

    def count_indices(self, count):
        self.write(self.draw(RESTARTED, 0), r"^TRACE indexed \S+ ", count)

    def read_back_level(self):
        self.write(self.index("TRACE readback "), r"^TRACE readback(?: \S+){3} ", 1)

    def described(self, marker, position, used=True):
        submitted, slot = self.index(self.SUBMIT, self.draw(marker, position)), self.binding(marker, position).split()[-1]
        view = next(index for index in reversed(range(submitted)) if self.entries[index].startswith("TRACE view ")
                    and (self.entries[index].split()[2] == slot) == used)
        return submitted, view

    def describe_late(self):
        _, view = self.described(FIRST, TRILINEAR_DRAW)
        self.move(view, self.draw(FIRST, TRILINEAR_DRAW) + 1)

    def describe_never(self):
        del self.entries[self.described(FIRST, TRILINEAR_DRAW)[1]]

    def describe_again(self, used):
        submitted, view = self.described(LINEAR, 0, used)
        self.entries.insert(submitted + 1, self.entries[view])

    def describe_before_heap(self):
        heap = next(index for index, line in enumerate(self.entries) if re.match(r"TRACE create \S+ HEAP ", line))
        self.move(self.index("TRACE view ", heap), heap)

    def fill_heap(self, room):
        heap = next(index for index, line in enumerate(self.entries) if re.match(r"TRACE create \S+ HEAP ", line))
        *created, count = self.entries[heap].split()
        _, _, _, *view = self.entries[self.index("TRACE view ", heap)].split()
        self.entries[heap] = " ".join([*created, str(int(count) * 2 + 1) if room else count]) + "\n"
        self.entries[heap + 1:heap + 1] = [" ".join(["TRACE view", str(slot), *view]) + "\n" for slot in range(1, int(count) + 2)]

    def keep_old_heap(self):
        (created, old), (grown, _), *_ = [(index, found[1]) for index, line in enumerate(self.entries)
                                          if (found := re.match(r"TRACE create (\S+) HEAP ", line))]
        released = self.index(f"TRACE release {old} ", created)
        self.entries[created:released + 1] = [entry.replace(old, "kept") for entry in self.entries[created:released + 1]]
        self.move(released, self.index("TRACE begin ", grown))

    def set_heap_late(self):
        draw = self.draw(FIRST, NEAREST_DRAW)
        heap = [found[1] for entry in self.entries[:draw] if (found := re.match(r"TRACE create (\S+) HEAP ", entry))][-1]
        used = next(index for index in reversed(range(draw)) if re.match(rf"TRACE use \S+ {heap}\n", self.entries[index]))
        self.move(used, draw)

    def failed(self, kind, start):
        created = next(index for index in range(start, len(self.entries)) if re.match(rf"TRACE create \S+ {kind} ", self.entries[index]))
        handle = self.entries[created].split()[2]
        return self.index(f"TRACE release {handle} ", created), 1, [handle]

    def mapped(self, buffer):
        return buffer

    def relabel(self, kind, start, label):
        release, count = super().relabel(kind, start, label)
        self.write(self.index(f"TRACE create {label}-", start), rf" {kind} \S+ ", 0)
        return release, count

    def print_hints(self, *lines):
        silent = [entry for entry in self.entries if not entry.startswith(CLEAR_HINT)]
        start = silent.index(f"{FIRST}\n")
        self.entries = [*silent[:start], *(f"{line}\n" for line in lines), *silent[start:]]

    def change_hint(self):
        self.print_hints(*([] if f"{CLEAR_HINT}\n" in self.entries else [CLEAR_HINT]))

    def print_hint_last(self):
        self.print_hints()
        self.entries.append(f"{CLEAR_HINT}\n")

    def disable_layer(self):
        self.print_hints()
        self.entries.remove("Direct3D 12 debug layer enabled.\n")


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
    MESH_COPY = "vkCmdCopyBuffer("

    def change_copy(self, key, value):
        index = self.mesh_copy()
        self.set(index, **{key: field(self.entries[index], "dstBuffer") if value is None else value})

    BIND, SELECT = "vkCmdBindDescriptorSets(", "vkCmdBindPipeline("
    DRAWS, WAIT, SUBMIT = ("vkCmdDraw(", "vkCmdDrawIndexed("), "vkWaitForFences(", "vkQueueSubmit("
    BEGUN, CREATED = "vkBeginCommandBuffer(", ("vkCreateImage(", "vkCreateBuffer(")
    SIZE = r"^\s+size:.* = "

    def matches(self, index, name, fields):
        return self.entries[index].startswith(f"{name}(") and all(field(self.entries[index], key) == str(value) for key, value in fields.items())

    def call(self, name, after=0, **fields):
        return next(index for index in range(after, len(self.entries)) if self.matches(index, name, fields))

    def call_before(self, name, before, **fields):
        return next(index for index in reversed(range(before)) if self.matches(index, name, fields))

    def set(self, index, **fields):
        for key, value in fields.items():
            self.write(index, rf"^\s+{key}:.* = ", value)

    def listing(self, entry, key, kind, handles, **fields):
        listed = "".join(f"        {key}[{index}]: const {kind} = {handle}\n" for index, handle in enumerate(handles))
        entry = re.sub(rf"(?:^\s+{key}\[\d+\]:.*\n)+", listed, entry, flags=re.MULTILINE)
        for name, value in fields.items():
            entry = re.sub(rf"(^\s+{name}:.* = )\S+", rf"\g<1>{value}", entry, flags=re.MULTILINE)
        return entry

    def sets(self, marker, position):
        found = {}
        for entry in reversed(self.entries[self.index(f"{marker}\n"):self.draw(marker, position)]):
            if entry.startswith(self.BIND):
                for index, handle in enumerate(re.findall(r"pDescriptorSets\[\d+\]:.* = (\S+)", entry), int(field(entry, "firstSet"))):
                    found.setdefault(index, (handle, field(entry, "layout")))
        return [handle for _, (handle, _) in sorted(found.items())], found[max(found)][1]

    def bind(self, first, *handles, layout=None, point="GRAPHICS"):
        entry = self.entries[self.index(self.BIND)]
        return self.listing(entry, "pDescriptorSets", "VkDescriptorSet", handles, descriptorSetCount=len(handles), firstSet=first,
                            layout=layout or self.smooth_layout(), pipelineBindPoint=f"VK_PIPELINE_BIND_POINT_{point}")

    def smooth_layout_call(self):
        return self.call("vkCreatePipelineLayout", setLayoutCount=2, pushConstantRangeCount=2)

    def smooth_layout(self):
        return field(self.entries[self.smooth_layout_call()], "pPipelineLayout")

    def binding(self, marker, position):
        handles, layout = self.sets(marker, position)
        return self.bind(0, *handles, layout=layout)

    def read_instead(self, position, name, marker=FIRST):
        (texture, *_), _ = self.sets(*SOURCES[name])
        (_, *sampler), layout = self.sets(marker, position)
        self.rebind(position, self.bind(0, texture, *sampler, layout=layout), marker=marker)

    def swap_sampler(self):
        (texture, _), _ = self.sets(FIRST, TRILINEAR_DRAW)
        (_, sampler), _ = self.sets(FIRST, LINEAR_DRAW)
        self.rebind(TRILINEAR_DRAW, self.bind(0, texture, sampler))

    def filter_nearest_shading(self):
        self.set(self.call("vkCreateSampler", magFilter="VK_FILTER_NEAREST"), magFilter="VK_FILTER_LINEAR", minFilter="VK_FILTER_LINEAR")

    def write_no_shaded_texture(self):
        draw = self.draw(FIRST, LIT_DRAW)
        (_, textures), _ = self.sets(FIRST, LIT_DRAW)
        del self.entries[next(index for index in reversed(range(draw))
                              if self.entries[index].startswith("vkUpdateDescriptorSets(") and textures in self.entries[index])]

    def bind_apart(self, position, *order):
        handles, _ = self.sets(FIRST, position)
        self.rebind(position, *(self.bind(index, handles[index]) for index in order))

    def bind_for_compute(self, position, own):
        handles, _ = self.sets(FIRST, position)
        others, _ = self.sets(*SOURCES["target"])
        self.rebind(position, *([self.bind(0, *handles)] if own else []), self.bind(0, *(others if own else handles), point="COMPUTE"))

    def bind_without_sampler(self):
        handles, _ = self.sets(LINEAR, 0)
        self.rebind(0, self.bind(0, handles[0]), marker=LINEAR)

    def bind_sampler_as_texture(self):
        handles, _ = self.sets(FIRST, TRILINEAR_DRAW)
        self.rebind(TRILINEAR_DRAW, self.bind(0, *reversed(handles)))

    def bind_through_another_layout(self, changes, binds):
        created, known = self.smooth_layout_call(), self.smooth_layout()
        destroyed = self.call("vkDestroyPipelineLayout", created, pipelineLayout=known)
        for index in destroyed, created:
            self.entries.insert(index + 1, self.entries[index].replace(known, "other"))
        for key, changed in changes.items():
            self.set(created + 1, **{key: changed(self.entries[created])})
        handles, _ = self.sets(FIRST, TRILINEAR_DRAW)
        self.rebind(TRILINEAR_DRAW, *(self.bind(first, *map(handles.__getitem__, chosen), layout=layout) for first, chosen, layout in binds))

    def share_layout(self):
        shared, layout = self.smooth_layout_call(), self.smooth_layout()
        shading = field(self.entries[self.call("vkCreatePipelineLayout", pushConstantRangeCount=0)], "pPipelineLayout")
        for index in range(shared, self.call("vkDestroyPipelineLayout", shared, pipelineLayout=layout)):
            entry = self.entries[index]
            if entry.startswith("vkCreateGraphicsPipelines(") and field(entry, "layout") not in (layout, shading):
                self.set(index, layout=layout)

    def written(self, index, key):
        mesh = self.last("vkCmdDrawIndexed(", len(self.entries))
        handles, _ = self.sets(self.entries[self.last("BEGIN ", mesh)].strip(), 0)
        update = next(at for at in reversed(range(mesh))
                      if self.entries[at].startswith("vkUpdateDescriptorSets(") and handles[index] in self.entries[at])
        write = re.search(rf"dstSet:.* = {handles[index]}\n(?s:.*?)^\s+{key}:.* = (\S+)", self.entries[update], re.MULTILINE)
        return update, handles[index], write[1]

    def destroyed(self, kind):
        end = len(self.entries)
        if kind in ("pipeline", "framebuffer"):
            command = {"pipeline": self.SELECT, "framebuffer": "vkCmdBeginRenderPass("}[kind]
            key, handle = kind, field(self.entries[self.last(command, self.last("vkCmdDrawIndexed(", end))], kind)
        elif kind == "depth view":
            framebuffer = field(self.entries[self.destroyed("framebuffer")], "framebuffer")
            created = self.entries[self.call_before("vkCreateFramebuffer", end, pFramebuffer=framebuffer)]
            key, handle = "imageView", field(created, r"pAttachments\[1\]")
        elif kind in ("texture", "depth image"):
            view = field(self.entries[self.destroyed({"texture": "view", "depth image": "depth view"}[kind])], "imageView")
            key, handle = "image", field(self.entries[self.call_before("vkCreateImageView", end, pView=view)], "image")
        elif kind in ("view", "sampler"):
            key = {"view": "imageView", "sampler": "sampler"}[kind]
            handle = self.written(kind == "sampler", key)[2]
        else:
            _, held, _ = self.written(kind == "sampler pool", "dstBinding")
            allocated = next(index for index in reversed(range(end)) if self.matches_set(index, held))
            key, handle = "descriptorPool", field(self.entries[allocated], "descriptorPool")
        name = f"vkDestroy{key[0].upper()}{key[1:]}"
        return self.call(name, self.last(self.SUBMIT, end), **{key: handle})

    def matches_set(self, index, handle):
        return self.entries[index].startswith("vkAllocateDescriptorSets(") and f" = {handle}\n" in self.entries[index]

    def destroy_before_draw(self, kind):
        self.move(self.destroyed(kind), self.last("vkCmdDrawIndexed(", len(self.entries)))

    def destroy_last(self):
        end = self.last("vkDestroyDevice(", len(self.entries))
        for name in "DescriptorSetLayout", "Sampler", "ImageView", "Pipeline":
            for index in [at for at in range(self.last(self.SUBMIT, end), end) if self.entries[at].startswith(f"vkDestroy{name}(")][::-1]:
                self.move(index, end)

    def destroy_layout_while_recording(self):
        layout = self.sets(*SOURCES["font"])[1]
        self.move(self.call("vkDestroyPipelineLayout", pipelineLayout=layout), self.draw(FIRST, MARKER_DRAW))

    def push_through_destroyed_layout(self):
        draw = self.draw(RESTARTED, 1)
        push = self.entries[self.last("vkCmdPushConstants(", draw)]
        destroyed = self.call("vkDestroyPipelineLayout", draw, pipelineLayout=field(push, "layout"))
        layout = field(self.entries[destroyed], "pipelineLayout")
        self.move(destroyed, draw)
        self.entries.insert(draw, push)
        self.set(draw, layout=layout)

    def destroy_set_layout_before_write(self):
        update, held, _ = self.written(True, "sampler")
        allocated = next(index for index in reversed(range(update)) if self.matches_set(index, held))
        layout = field(self.entries[allocated], r"pSetLayouts\[0\]")
        self.move(self.call("vkDestroyDescriptorSetLayout", update, descriptorSetLayout=layout), allocated + 1)

    def write_again(self):
        update, _, _ = self.written(False, "imageView")
        self.entries.insert(self.last(self.SUBMIT, len(self.entries)) + 1, self.entries[update])

    def write_as(self, kind):
        self.set(self.written(True, "sampler")[0], descriptorType=kind)

    def set_write(self, **fields):
        self.set(self.written(False, "imageView")[0], **fields)

    def make_sampler_immutable(self):
        created = next(index for index, entry in enumerate(self.entries) if entry.startswith("vkCreateDescriptorSetLayout(")
                       and "= VK_DESCRIPTOR_TYPE_SAMPLER " in entry)
        self.entries[created] = self.entries[created].replace("\n", "\n    pImmutableSamplers[0]: const VkSampler = 1\n", 1)

    def batch_writes(self, order):
        first, second = [index for index, entry in enumerate(self.entries) if entry.startswith("vkUpdateDescriptorSets(")][:2]
        chunk = r"^ +pDescriptorWrites\[0\]:(?s:.*?)^ +pTexelBufferView:.*\n"
        writes = [re.search(chunk, self.entries[index], re.MULTILINE)[0] for index in (first, second)][::order]
        both = "".join(write.replace("pDescriptorWrites[0]", f"pDescriptorWrites[{number}]") for number, write in enumerate(writes))
        self.entries[second] = self.entries[second].replace(writes[::order][1], both)
        self.set(second, descriptorWriteCount=2)
        del self.entries[first]

    def reset_pool(self):
        destroyed = self.destroyed("texture pool")
        self.entries.insert(destroyed, self.entries[destroyed].replace("vkDestroyDescriptorPool(", "vkResetDescriptorPool("))

    def free_set(self, early):
        destroyed, (_, held, _) = self.destroyed("texture pool"), self.written(False, "imageView")
        pool = field(self.entries[destroyed], "descriptorPool")
        self.entries.insert(self.last(self.SUBMIT, destroyed) + 1 if early else destroyed, (
            "vkFreeDescriptorSets(device, descriptorPool, descriptorSetCount, pDescriptorSets) returns VkResult VK_SUCCESS (0):\n"
            f"    descriptorPool: VkDescriptorPool = {pool}\n    descriptorSetCount: uint32_t = 1\n"
            f"        pDescriptorSets[0]: const VkDescriptorSet = {held}\n"))

    def upload_in_frame(self, before):
        self.relabel("BUFFER", self.index(f"{FIRST}\n"), "kept")
        copy = self.last("vkCmdCopyBufferToImage(", self.draw(FIRST, 0))
        begun, ended, submitted = self.last(self.BEGUN, copy), self.index("vkEndCommandBuffer(", copy), self.index(self.SUBMIT, copy)
        staging = Allocation(self, "Buffer", self.call_before("vkCreateBuffer", copy, pBuffer=field(self.entries[copy], "srcBuffer")))
        waited = self.index("vkResetFences(", self.index(self.SUBMIT, submitted + 1))
        self.move(staging.freed, waited)
        self.move(staging.destroyed, waited - 1)
        commands = self.entries[begun + 1:ended]
        del self.entries[begun:submitted + 1]
        place = self.index(before, self.index(self.BEGUN, begun))
        self.entries[place:place] = commands

    def upload_after_draw(self):
        self.read_instead(NEAREST_DRAW, "white")
        self.upload_in_frame("vkEndCommandBuffer(")

    def fail(self, name, retried):
        index = self.call(name)
        failed = self.entries[index].replace("VK_SUCCESS (0)", "VK_ERROR_OUT_OF_DEVICE_MEMORY (-2)", 1)
        self.entries[index:index + (not retried)] = [failed]

    def wait_for_idle_device(self):
        device = field(self.entries[self.last_waits()[0]], "device")
        self.replace_waits(f"vkDeviceWaitIdle(device) returns VkResult VK_SUCCESS (0):\n    device: VkDevice = {device}\n")

    def set_region(self, command, regions, region, fields, after=0):
        copy = self.call(command, after, regionCount=regions)
        for key, value in fields.items():
            self.write(copy, rf"^\s+pRegions\[{region}\]:(?s:.*?)^\s+{key}:.* = ", value)

    def set_level(self, level, levels=7, after=0, **fields):
        self.set_region("vkCmdCopyBufferToImage", levels, level, fields, after)

    def set_readback(self, **fields):
        self.set_region("vkCmdCopyImageToBuffer", 1, 0, fields)

    def copy_level(self, level, key, value, image=CHECKER):
        name, unit = {"offset": ("bufferOffset", 1), "height": ("height", 1), "pitch": ("bufferRowLength", 4)}[key]
        self.set_level(level, image[1], self.created(*image), **{name: value // unit})

    def drop_last_copy(self):
        copy = self.call("vkCmdCopyBufferToImage", regionCount=7)
        self.set(copy, regionCount=6)
        self.entries[copy] = re.sub(r"^\s+pRegions\[6\]:(?s:.*)", "", self.entries[copy], flags=re.MULTILINE)

    def repeat_upload(self):
        copy = self.call("vkCmdCopyBufferToImage", regionCount=7)
        self.entries.insert(copy, self.entries[copy])

    def copy_backwards(self):
        copy = self.call("vkCmdCopyBufferToImage", regionCount=7)
        head, *regions = re.split(r"^(?=\s+pRegions\[\d+\]:)", self.entries[copy].rstrip("\n") + "\n", flags=re.MULTILINE)
        ordered = (re.sub(r"pRegions\[\d+\]", f"pRegions[{number}]", region) for number, region in enumerate(reversed(regions)))
        self.entries[copy] = "".join([head, *ordered, "\n"])

    def reuse_staging(self):
        later = self.index(f"{FIRST}\n")
        self.relabel("BUFFER", later, "kept")
        destroyed, _ = self.relabel("BUFFER", self.created(*ONE), "kept")
        freed, created = self.call("vkFreeMemory", destroyed, memory="kept-1"), self.call("vkCreateBuffer", later)
        self.entries[freed] = self.entries[freed].replace("vkFreeMemory(", "vkUnmapMemory(")
        del self.entries[created:self.call("vkMapMemory", created)], self.entries[destroyed]

    def present_suboptimal(self):
        presented = self.last("vkQueuePresentKHR(", self.index("vkDestroySwapchainKHR("))
        self.entries[presented] = self.entries[presented].replace("VK_SUCCESS (0)", "VK_SUBOPTIMAL_KHR (1000001003)", 1)

    def swapchain_images(self, before):
        shown = next(entry for entry in reversed(self.entries[:before]) if "pSwapchainImages[0]" in entry)
        return re.findall(r"pSwapchainImages\[\d+\]:.* = (\S+)", shown)

    def restart_with_swapchain_image(self):
        ended = self.index("vkDestroyDevice(")
        texture = field(self.entries[self.call("vkCreateImage", ended)], "pImage")
        former = next(image for image in self.swapchain_images(ended) if image != texture)
        exchanged = {texture: former, former: texture}
        self.entries[ended:] = [re.sub("|".join(exchanged), lambda found: exchanged[found[0]], entry) for entry in self.entries[ended:]]

    def lose_depth_with_swapchain_image(self):
        created = self.call("vkCreateImage", self.index("vkDestroySwapchainKHR("))
        destroyed, depth = Allocation(self, "Image", created).destroyed, field(self.entries[created], "pImage")
        for index in range(created, destroyed + 1):
            self.entries[index] = self.entries[index].replace(depth, self.swapchain_images(created)[0])
        self.move(destroyed, self.index(self.SUBMIT, created) + 1)

    def view_destroyed_swapchain(self):
        created, destroyed = self.index("vkCreateImageView("), self.index("vkDestroySwapchainKHR(")
        view = self.call("vkDestroyImageView", created, imageView=field(self.entries[created], "pView"))
        self.entries[destroyed + 1:destroyed + 1] = [self.entries[created], self.entries[view]]

    def set_region_count(self, count):
        self.set(self.call("vkCmdCopyBufferToImage", regionCount=7), regionCount=count)

    def created(self, extent, levels):
        width, height = extent.split("x")
        return self.call("vkCreateImage", width=width, height=height, mipLevels=levels)

    def set_image(self, image, **fields):
        self.set(self.created(*image), **fields)

    def resize_image(self, image, extent):
        self.set_image_bytes(8 * TEXELS, image)
        width, height = extent.split("x")
        self.set_image(image, width=width, height=height)

    def set_image_levels(self, image, levels):
        self.set_image(image, mipLevels=levels)

    def set_image_format(self, image, texel_format):
        self.set_image(image, format=f"VK_FORMAT_{texel_format}")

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

    def mapped(self, _, memory):
        return field(self.entries[self.call("vkMapMemory", self.index(FAILED_UPLOAD), memory=memory)], "ppData")

    def free_failed_first(self, kind):
        destroyed, count, _ = self.failed(kind, self.index(FAILED_UPLOAD))
        self.move(destroyed + count - 1, destroyed)

    def allocation(self, owner):
        if owner in ("upload", "readback"):
            return Allocation(self, "Buffer", self.staging(owner)[0])
        return Allocation(self, "Image", self.created(*(CHECKER if owner == "image" else owner)))

    def allocate(self, owner, size=0, extra=0):
        found = self.allocation(owner)
        self.set(found.allocated, allocationSize=size or found.size + extra)

    def demand(self, owner, size):
        for index in self.allocation(owner).queries:
            self.set(index, size=size)

    def query_again(self, extra):
        found = self.allocation("image")
        query = found.queries[-1]
        self.entries.insert(query, self.entries[query])
        self.set(query + 1, size=found.size + extra)

    def demand_and_allocate(self, owner, size):
        self.demand(owner, size)
        self.allocate(owner, size)

    def image_bytes(self):
        return self.allocation("image").size

    def set_image_bytes(self, size, image=CHECKER):
        self.demand_and_allocate(image, size)

    def resize(self, transfer, size):
        self.demand_and_allocate(transfer, size)
        self.set(self.staging(transfer)[0], size=size)

    def bind_image_at(self, steps, extra):
        found = self.allocation("image")
        offset = int(found.alignment * steps)
        self.set(found.allocated, allocationSize=found.size + offset + extra)
        self.set(found.bound, memoryOffset=offset)

    def map_staging_at(self, bound, mapped):
        found = self.allocation("upload")
        self.set(found.allocated, allocationSize=found.size + found.alignment)
        self.set(found.bound, memoryOffset=found.alignment * bound)
        self.set(self.call("vkMapMemory", found.allocated, memory=found.memory), offset=found.alignment * mapped)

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

    def last_waits(self):
        submitted = self.last(self.SUBMIT, len(self.entries))
        return [index for index in range(submitted, len(self.entries)) if self.entries[index].startswith(self.WAIT)]

    def fences(self):
        session = self.entries[self.last("vkCreateDevice(", len(self.entries)):]
        return [field(entry, "pFence") for entry in session if entry.startswith("vkCreateFence(")]

    def wait_entry(self, fences, wait_all):
        entry = self.entries[self.last_waits()[0]]
        listed = "".join(f"        pFences[{index}]: const VkFence = {fence}\n" for index, fence in enumerate(fences))
        entry = re.sub(r"(?:^\s+pFences\[\d+\]:.*\n)+", listed, entry, flags=re.MULTILINE)
        for key, value in (("fenceCount", len(fences)), ("waitAll", wait_all)):
            entry = re.sub(rf"(^\s+{key}:.* = )\S+", rf"\g<1>{value}", entry, flags=re.MULTILINE)
        return entry

    def replace_waits(self, *waits):
        first, *others = self.last_waits()
        for index in reversed(others):
            del self.entries[index]
        self.entries[first:first + 1] = waits

    def regroup_waits(self):
        fences = self.fences()
        groups = [fences] if len(self.last_waits()) > 1 else [[fence] for fence in fences]
        self.replace_waits(*(self.wait_entry(group, 1) for group in groups))

    def wait_for_any(self):
        self.replace_waits(self.wait_entry(self.fences(), 0))

    def wait_for_any_first(self):
        self.entries.insert(self.last_waits()[0], self.wait_entry(self.fences(), 0))

    def wait_for_others(self):
        submitted = field(self.entries[self.last(self.SUBMIT, len(self.entries))], "fence")
        self.replace_waits(*(self.wait_entry([fence], 1) for fence in self.fences() if fence != submitted))

    def set_sampler(self, mode, **state):
        self.set(self.call("vkCreateSampler", mipmapMode=mode), **state)

    def count_indices(self, count):
        self.set(self.draw(RESTARTED, 0), indexCount=count)

    def read_back_level(self):
        self.set_readback(mipLevel=1)

    def repeat_call(self, name):
        self.repeat(self.last(f"{name}(", len(self.entries)))

    def destroy_sampler_twice(self):
        sampler = field(self.entries[self.call("vkCreateSampler")], "pSampler")
        self.repeat(self.call("vkDestroySampler", sampler=sampler))

    def drop_queries(self):
        for index in reversed(self.allocation("image").queries):
            del self.entries[index]

    def rename(self, name, other):
        index = self.index(f"{name}(")
        self.entries[index] = self.entries[index].replace(name, other, 1)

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


def borrowed(position, other):
    kinds = KINDS["frames"][0]
    return re.escape(f"draw {position} in first ({kinds[position]}) uses the pipeline of draw {other} in first ({kinds[other]})")


def left(*kinds):
    return "shutdown left " + re.escape(str(list(kinds)))


def with_levels(levels):
    _, draws = presented(FIRST)
    positions = [position for position, draw in enumerate(draws) if draw[:2] == FULL]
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


def needs(size):
    return f"a readback of {IMAGE} needs {STAGED} bytes, not BUFFER {size}x1"


def cleaned_up(*found):
    return re.escape(f"the failed upload released {list(found)} before a retry, expected {CLEANUP['upload']} in any order")


VALID = [
    ("view that shows all remaining levels", lambda log: log.set_view(0, ALL_REMAINING)),
    ("unused binding before the sprite binding", lambda log: log.bind_first(SPRITE_DRAW, "target")),
    ("unused binding before the plain marker", lambda log: log.bind_first(MARKER_DRAW, "target")),
    ("draw that keeps an equal binding", lambda log: log.rebind(REPEATED_DRAW)),
    ("longer rows for a level of one row", lambda log: log.write_and_copy_level(6, "pitch", 512)),
    ("longer rows written for a level of one row", lambda log: log.write_level(6, "pitch", 512)),
    ("longer rows for a level of two texels", lambda log: log.write_and_copy_level(1, "pitch", 512, ODD)),
    ("image with more padding", lambda log: log.set_image_bytes(8 * TEXELS)),
    ("image without padding, or with it if this run has none", lambda log: log.change_padding()),
    ("readback buffer of twice the size", lambda log: log.double_readback()),
    ("levels copied from the smallest to the largest", lambda log: log.copy_backwards()),
    ("idle staging buffer written and copied again", lambda log: log.reuse_staging()),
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
    ("target sprite that reads the checker", lambda log: log.read_instead(TARGET_DRAW, "checker"), misread(FIRST, {TARGET_DRAW: (6, *BASE)})),
    ("text that reads the checker", lambda log: log.read_instead(TEXT_DRAW, "checker"), misread(FIRST, {TEXT_DRAW: (6, *BASE)})),
    ("reduced sprite that reads the white texture", lambda log: log.read_instead(REDUCED_SPRITE_DRAW, "white", VARIANTS),
     misread(VARIANTS, {REDUCED_SPRITE_DRAW: (6, "white x1", 1)})),
    ("target sprite that keeps the checker binding", lambda log: log.rebind(TARGET_DRAW), misread(FIRST, {TARGET_DRAW: SPRITE})),
    ("sprites drawn by the untextured pipeline", lambda log: log.draw_sprites_without_texture(), borrowed(SPRITE_DRAW, 0)),
    ("marker drawn by the sprite pipeline", lambda log: log.draw_like(MARKER_DRAW, SPRITE_DRAW), borrowed(MARKER_DRAW, SPRITE_DRAW)),
    ("linear draw with the nearest pipeline", lambda log: log.draw_like(LINEAR_DRAW, NEAREST_DRAW), borrowed(LINEAR_DRAW, NEAREST_DRAW)),
    ("later nearest draw with the linear pipeline", lambda log: log.draw_like(LATER_NEAREST_DRAW, LINEAR_DRAW),
     borrowed(LATER_NEAREST_DRAW, LINEAR_DRAW)),
    ("lit draw with the unlit pipeline", lambda log: log.draw_like(LIT_DRAW, LINEAR_DRAW),
     f"(?:{borrowed(LIT_DRAW, LINEAR_DRAW)}|an indexed draw has no texture)"),
    ("lit draw with the texture of the one before", lambda log: log.keep_lit_texture(), misread(FIRST, {LIT_TRILINEAR_DRAW: (*BASE, 1)})),
    ("nearest lit draw with a linear sampler", lambda log: log.filter_nearest_shading(),
     re.escape(f"draw {LIT_NEAREST_DRAW} in variants (lit nearest) uses the wrong texture filter")),
    ("draw missing", lambda log: log.drop_draw(), "first has 19 draws, expected 20"),
    ("extra draw", lambda log: log.repeat(log.draw(FIRST, MARKER_DRAW)), "first has 21 draws, expected 20"),
    ("draw of only one triangle", lambda log: log.count_indices(3), "a draw of 3 indices reads a mesh that holds 6"),
    ("mesh of one triangle", lambda log: log.draw_one_triangle(), "expected six indices, got 3"),
    ("missing mesh copy", lambda log: log.entries.pop(log.mesh_copy()), "draw before the staged mesh was copied"),
    ("repeated mesh copy", lambda log: log.repeat(log.mesh_copy()), "repeated mesh copy"),
    ("mesh copy after its draw", lambda log: log.move(log.mesh_copy(), log.draw(RESTARTED, 0) + 1),
     "draw before the staged mesh was copied"),
    ("mesh copy from itself", lambda log: log.change_copy("srcBuffer", None), "mesh copy from the wrong source buffer"),
    ("misplaced source", lambda log: log.change_copy("srcOffset", 4), "mesh copy from the wrong staging offset"),
    ("misplaced destination", lambda log: log.change_copy("dstOffset", 4), "mesh copy to the wrong destination offset"),
    ("mesh copy without indices", lambda log: log.change_copy("size", 80), "incomplete mesh transfer"),
    ("overlapping pending meshes", lambda log: log.overlap_pending_meshes(), "mesh staging overwrote another pending mesh"),
    ("mesh staging reused during execution", lambda log: log.overwrite_staging(), "mesh staging overwritten before its copy completed"),
    ("texture destroyed before the wait", lambda log: log.destroy_early("texture"), pending("TEXTURE2D 1x1")),
    ("texture destroyed before its frame", lambda log: log.destroy_before_frame("texture"),
     r"(?:draw 0 in restarted \(smooth\) reads a view of a released texture|\w+ was used outside its lifetime)"),
    ("pipeline destroyed before the wait", lambda log: log.destroy_early("pipeline"), pending("PIPELINE")),
    ("pipeline destroyed before its submission", lambda log: log.move(log.destroyed("pipeline"), log.last(log.SUBMIT, len(log.entries))),
     pending("PIPELINE")),
    ("pipeline destroyed before its frame", lambda log: log.destroy_before_frame("pipeline"), r"\w+ was used outside its lifetime"),
    ("pipeline never destroyed", lambda log: log.leak("pipeline"), left("PIPELINE")),
    ("upload buffer released before the wait", lambda log: log.release_before_wait("upload"), pending(STAGING)),
    ("readback buffer released before the wait", lambda log: log.release_before_wait("readback"), pending(STAGING)),
    ("readback buffer of half the size", lambda log: log.resize("readback", STAGED // 2), needs(STAGED // 2)),
    ("readback buffer one byte too small", lambda log: log.resize("readback", STAGED - 1), needs(STAGED - 1)),
    ("upload buffer of twice the size", lambda log: log.resize("upload", 2 * STAGED), misplaced("checker x1")),
    *((f"{image[0]} image created as {extent}", lambda log, image=image, extent=extent: log.resize_image(image, extent),
       misfit(f"TEXTURE2D {extent}", 0, image[0]))
      for image, extent in ((ONE, "2x1"), (ONE, "1x2"), (ODD, "3x5"), (ODD, "5x4"), (STATIC, "64x32"), (CHECKER, "65x64"))),
    ("mesh texture stored with one byte per texel", lambda log: log.set_image_format(STATIC, "R8_UNORM"),
     f"(?:{miscopied(IMAGE, 0, 0, 64, 64, 64)}|{misplaced('checker x1')})"),
    ("mesh texture stored with two bytes per texel", lambda log: log.set_image_format(STATIC, "R8G8_UNORM"),
     f"{IMAGE} has the unexpected format R8G8_UNORM"),
    ("font image without its lower half", lambda log: log.halve_font(), "the 1 levels of TEXTURE2D 128x64 hold unexpected texels"),
    ("level 1 written and copied without its last row", lambda log: log.write_and_copy_level(1, "height", 31), misfit(IMAGE, 1, "32x31")),
    ("image and view without the last level", lambda log: log.remove_last_level(), rf"{IMAGE} received \[.*\], but \[.*\] was written"),
    ("last level never copied", lambda log: log.drop_last_copy(), r"an execution fills 6 of the 7 levels \[.*\]"),
    ("every level copied twice", lambda log: log.repeat_upload(), miscopied(IMAGE, 0, 0, 64, 64, 256)),
    ("level written with other texels", lambda log: log.write_level(1, "digest", 0), f"the 7 levels of {IMAGE} hold unexpected texels"),
    ("levels written in another order", lambda log: log.write_out_of_order(), "level 2 was written after 1 levels"),
    ("level written again before its copy completed", lambda log: log.write_submitted(),
     "a staging buffer changed before earlier work completed"),
    ("level written but never copied", lambda log: log.write_extra_level(), rf"{IMAGE} received \[.*\], but \[.*\] was written"),
    ("levels copied before any was written", lambda log: log.write_nothing(), miscopied(IMAGE, 0, 0, 64, 64, 256)),
    ("level 1 written and copied with longer rows", lambda log: log.write_and_copy_level(1, "pitch", 512), misplaced("checker x7")),
    ("one row written and copied with rows below its width", lambda log: log.write_and_copy_level(1, "pitch", 4, ODD), misplaced("odd x3")),
    ("readback of level 1", lambda log: log.read_back_level(), "a readback copied level 1"),
    ("resource created by a rejected upload", lambda log: log.create_while_rejecting(), r"a rejected upload reached (?:TRACE create|vkCreate).*"),
    ("fixture that never passes", lambda log: log.drop_result(), "the fixture must pass"),
]
UNUSED_BUFFER, UNUSED_IMAGE = CLEANUP["upload"]
UPLOAD = [
    ("failed image and buffer released in the other order", lambda log: log.swap_failed(), None),
    ("failed buffer released after the retry", lambda log: log.keep_failed("BUFFER", log.SUBMIT), cleaned_up(UNUSED_IMAGE)),
    ("failed image released after the retry", lambda log: log.keep_failed("TEXTURE2D", log.SUBMIT), cleaned_up(UNUSED_BUFFER)),
    ("failed buffer released while the retry writes", lambda log: log.keep_failed("BUFFER", "TRACE level "), cleaned_up(UNUSED_IMAGE)),
    ("failed image released while the retry writes", lambda log: log.keep_failed("TEXTURE2D", "TRACE level "), cleaned_up(UNUSED_BUFFER)),
    ("level written before the upload failed", lambda log: log.write_failed(), cleaned_up(UNUSED_IMAGE, ("written", "BUFFER"))),
    ("levels copied before the upload failed", lambda log: log.copy_failed(), pending(rf"(?:{STAGING}|{IMAGE})")),
    ("failed buffer never released", lambda log: log.leak_failed("BUFFER"), r"shutdown left \['BUFFER \d+x1'(?:, 'MEMORY \d+')?\]"),
    ("failed image never released", lambda log: log.leak_failed("TEXTURE2D"), rf"shutdown left \['{IMAGE}'(?:, 'MEMORY \d+')?\]"),
]


def hints(expected, *found):
    return re.escape(f"expected warning 820 at most {expected} times in full, found {list(found)}")


CONSTANTS = {"size": lambda layout: int(field(layout, "size")) + 4}
SAMPLER_FIRST = {r"pSetLayouts\[0\]": lambda layout: field(layout, r"pSetLayouts\[1\]")}
BOUND = {"view": "VIEW", "sampler": "SAMPLER", "texture pool": "DESCRIPTOR SET", "sampler pool": "DESCRIPTOR SET", "framebuffer": "FRAMEBUFFER"}
VALID_D3D12 = [
    ("checker sprite that keeps the trilinear binding", lambda log: log.rebind(SPRITE_DRAW)),
    ("performance hint missing, or printed if this run has none", lambda log: log.change_hint()),
    ("performance hint printed last", lambda log: log.print_hint_last()),
    ("longer row pitch for a level of one row", lambda log: log.copy_level(6, "pitch", 512)),
    ("descriptor written after its draw was recorded", lambda log: log.describe_late()),
    ("larger heap filled before the old one is released", lambda log: log.keep_old_heap()),
    ("unused descriptors written to a larger heap", lambda log: log.fill_heap(True)),
    ("unused descriptor written again before the wait", lambda log: log.describe_again(False)),
]
BROKEN_D3D12 = [
    ("lit mesh whose vertices never advance", lambda log: log.repeat_vertices(5), "a draw reads no vertices"),
    ("constants of a lit draw that advance with its vertices", lambda log: log.advance_constants(),
     r"a draw takes indices from resource \d+, BUFFER 104x1, but vertices from resource \d+, BUFFER \d+x1, at byte \d+"),
    ("image one byte smaller than its texels", lambda log: log.set_image_bytes(TEXELS - 1),
     f"{IMAGE} holds {TEXELS} texel bytes in an image of {TEXELS - 1} bytes"),
    ("level 1 copied with twice its row pitch", lambda log: log.copy_level(1, "pitch", 512), miscopied(IMAGE, 1, 16384, 32, 32, 512)),
    ("level 1 copied from its second row", lambda log: log.copy_level(1, "offset", 16640), miscopied(IMAGE, 1, 16640, 32, 32, 256)),
    ("image with a level that no copy fills", lambda log: log.set_image_levels(STATIC, 2),
     re.escape("an execution fills 1 of the 2 levels [(64, 64), (32, 32)]")),
    ("one row copied with a pitch between two alignments", lambda log: log.copy_level(6, "pitch", 260), miscopied(IMAGE, 6, 32256, 1, 1, 260)),
    ("one row written and copied between two alignments", lambda log: log.write_and_copy_level(6, "pitch", 260), misplaced("checker x7")),
    ("linear draw without a sampler", lambda log: log.drop_sampler(), r"draw 3 in first \(smooth\) has no sampler"),
    ("trilinear draw with the bilinear sampler", lambda log: log.swap_sampler(), misread(FIRST, {TRILINEAR_DRAW: (*FIRST_LEVEL, 1)})),
    ("descriptor never written", lambda log: log.describe_never(), re.escape("draw 4 in first (smooth) reads no live texture view")),
    ("descriptor written again before the wait", lambda log: log.describe_again(True), "a texture view changed before earlier work completed"),
    ("descriptor written before its heap exists", lambda log: log.describe_before_heap(), "a texture view was written without a descriptor heap"),
    ("more descriptors written than the heap holds", lambda log: log.fill_heap(False), r"HEAP (\d+) received texture views in (?!\1 )\d+ slots"),
    ("table set before its heap", lambda log: log.set_heap_late(), "an indexed draw has no texture"),
    ("heap released before the wait", lambda log: log.destroy_early("heap"), pending(r"HEAP \d+")),
    ("heap never released", lambda log: log.leak("heap"), r"shutdown left \['HEAP \d+'\]"),
    ("no messages because the debug layer is off", lambda log: log.disable_layer(), "the Direct3D 12 debug layer must be active"),
    ("performance hint printed twice", lambda log: log.print_hints(CLEAR_HINT, CLEAR_HINT), hints(1, CLEAR_HINT, CLEAR_HINT)),
    ("performance hint with more text", lambda log: log.print_hints(f"{CLEAR_HINT} Again."), hints(1, f"{CLEAR_HINT} Again.")),
    ("performance hint cut short", lambda log: log.print_hints(CLEAR_HINT[:-10]), re.escape(CLEAR_HINT[:-10])),
    ("another warning", lambda log: log.print_hints(CLEAR_HINT, "Direct3D 12 WARNING 821 other"), "Direct3D 12 WARNING 821 other"),
]
UPLOAD_D3D12 = [("performance hint without a target", lambda log: log.entries.append(f"{CLEAR_HINT}\n"), hints(0, CLEAR_HINT))]
VALID_VULKAN = [
    ("allocation one byte larger than required", lambda log: log.allocate("image", extra=1)),
    ("requirement queried once more", lambda log: log.query_again(0)),
    ("image bound at its alignment", lambda log: log.bind_image_at(1, 0)),
    ("staging buffer bound and mapped at its alignment", lambda log: log.map_staging_at(1, 1)),
    ("image and buffer side by side in one allocation", lambda log: log.share_allocation(0)),
    ("memory freed later than its image", lambda log: log.free_later()),
    ("fence reset after the readback cleanup", lambda log: log.reset_fence_after_cleanup()),
    ("wait for any fence before the wait for all", lambda log: log.wait_for_any_first()),
    ("separate waits for each fence, or one if this run has several", lambda log: log.regroup_waits()),
    ("trilinear sampler that stops at the last level", lambda log: log.set_sampler(LINEAR_MODE, maxLod=6)),
    ("bilinear sampler that still rounds to level 0", lambda log: log.set_sampler(NEAREST_MODE, maxLod=0.25)),
    ("bilinear sampler that blends level 0 alone", lambda log: log.set_sampler(NEAREST_MODE, mipmapMode=LINEAR_MODE)),
    ("level 1 copied with its width as row length", lambda log: log.set_level(1, bufferRowLength=32)),
    ("longer row length for a level of one row", lambda log: log.set_level(6, bufferRowLength=8)),
    ("larger image height for a level of one slice", lambda log: log.set_level(1, bufferImageHeight=40)),
    ("image height equal to the rows of a level", lambda log: log.set_level(1, bufferImageHeight=32)),
    ("readback with its width as row length", lambda log: log.set_readback(bufferRowLength=64)),
    ("readback with a larger image height", lambda log: log.set_readback(bufferImageHeight=80)),
    ("checker sprite that keeps the trilinear binding", lambda log: log.rebind(SPRITE_DRAW)),
    ("texture bound before its sampler", lambda log: log.bind_apart(TRILINEAR_DRAW, 0, 1)),
    ("sampler bound before its texture", lambda log: log.bind_apart(TRILINEAR_DRAW, 1, 0)),
    ("sampler bound beside a kept texture", lambda log: log.bind_apart(LATER_LINEAR_DRAW, 1)),
    ("compute binding after the graphics binding", lambda log: log.bind_for_compute(TRILINEAR_DRAW, True)),
    ("binding replaced through the layout of its pipeline",
     lambda log: log.bind_through_another_layout(CONSTANTS, [(0, (0, 1), "other"), (0, (0, 1), None)])),
    ("upload recorded in the frame that reads it", lambda log: log.upload_in_frame("vkCmdBeginRenderPass(")),
    ("descriptor set freed before its pool", lambda log: log.free_set(False)),
    ("one layout for every textured mesh pipeline", lambda log: log.share_layout()),
    ("two descriptors written by one call", lambda log: log.batch_writes(1)),
    ("two descriptors written by one call in the other order", lambda log: log.batch_writes(-1)),
    ("descriptor sets allocated after a failure", lambda log: log.fail("vkAllocateDescriptorSets", True)),
    ("layouts, samplers, views and pipelines destroyed last", lambda log: log.destroy_last()),
    ("descriptor pool reset before it is destroyed", lambda log: log.reset_pool()),
    ("idle device in place of the last fence", lambda log: log.wait_for_idle_device()),
    ("texture with the handle of a destroyed swapchain image", lambda log: log.restart_with_swapchain_image()),
    ("suboptimal frame before the swapchain is replaced", lambda log: log.present_suboptimal()),
    ("sampler zeros printed with a fraction", lambda log: log.set_sampler(LINEAR_MODE, mipLodBias="0.0", minLod="0.0")),
]
BROKEN_VULKAN = [
    ("lit draw whose texture was never written", lambda log: log.write_no_shaded_texture(), "an indexed draw has no texture"),
    ("image allocation of 1024 bytes", lambda log: log.allocate("image", 1024),
     rf"{IMAGE} needs \d+ bytes at byte 0 of a memory allocation of 1024"),
    ("image allocation one byte too small", lambda log: log.allocate("image", extra=-1),
     rf"{IMAGE} needs \d+ bytes at byte 0 of a memory allocation of \d+"),
    ("image requirement one byte smaller than its texels", lambda log: log.demand("image", TEXELS - 1),
     f"{IMAGE} holds {TEXELS} texel bytes in an image of {TEXELS - 1} bytes"),
    ("image requirement and allocation of 1024 bytes", lambda log: log.demand_and_allocate("image", 1024),
     f"{IMAGE} holds {TEXELS} texel bytes in an image of 1024 bytes"),
    ("requirement that changes between two queries", lambda log: log.query_again(1),
     r"the memory requirements of one image changed from \(\d+, \d+\) to \(\d+, \d+\)"),
    ("requirement smaller than the readback buffer", lambda log: log.demand("readback", STAGED - 1),
     f"{STAGING} requires only {STAGED - 1} bytes of memory"),
    ("readback allocation of 1024 bytes", lambda log: log.allocate("readback", 1024),
     rf"{STAGING} needs \d+ bytes at byte 0 of a memory allocation of 1024"),
    ("image bound between two alignments", lambda log: log.bind_image_at(0.5, 0),
     rf"{IMAGE} starts at byte \d+ of its memory, not at a multiple of \d+"),
    ("image bound one byte past the end of its memory", lambda log: log.bind_image_at(1, -1),
     rf"{IMAGE} needs \d+ bytes at byte \d+ of a memory allocation of \d+"),
    *((f"staging buffer {name}", lambda log, steps=steps: log.map_staging_at(*steps),
       r"mesh data was written to \w+, which maps the start of no live buffer")
      for name, steps in (("mapped past its start", (0, 1)), ("mapped before its start", (1, 0)))),
    ("level written through a pointer that no call filled", lambda log: log.write(log.index("TRACE level "), "^TRACE level ", "1_0000_0000"),
     "the trace check cannot read a write through 1_0000_0000, which no vkMapMemory call filled"),
    ("image and buffer over each other in one allocation", lambda log: log.share_allocation(1),
     rf"{STAGING} overlaps the memory of \['{IMAGE}'\]"),
    ("image bound to memory twice", lambda log: log.repeat_call("vkBindImageMemory"), r"TEXTURE2D \d+x\d+ was bound to memory twice"),
    ("image bound without its requirements", lambda log: log.drop_queries(), f"{IMAGE} was bound without its memory requirements"),
    ("buffer bound to unknown memory", lambda log: log.bind_to_unknown("readback"),
     f"{STAGING} was bound to memory unknown outside its lifetime"),
    ("memory freed before its image is destroyed", lambda log: log.free_before_destroy("image"), freed_first(IMAGE)),
    ("memory freed before its readback buffer is destroyed", lambda log: log.free_before_destroy("readback"), freed_first(STAGING)),
    ("upload memory freed before the wait", lambda log: log.free_before_wait("upload"), pending(r"MEMORY \d+")),
    ("readback memory freed before the wait", lambda log: log.free_before_wait("readback"), pending(r"MEMORY \d+")),
    ("wait for any fence", lambda log: log.wait_for_any(), "commands reset before earlier work completed"),
    ("separate waits for every fence but the submitted one", lambda log: log.wait_for_others(), "commands reset before earlier work completed"),
    ("trilinear sampler that stops at level 2", lambda log: log.set_sampler(LINEAR_MODE, maxLod=2), with_levels(3)),
    ("trilinear sampler that stops between levels 2 and 3", lambda log: log.set_sampler(LINEAR_MODE, maxLod=2.25), with_levels(4)),
    ("trilinear sampler that stops halfway to the last level", lambda log: log.set_sampler(LINEAR_MODE, maxLod=5.5),
     re.escape("a sampler stops at level 5.5 and never reads level 6 alone")),
    ("trilinear sampler that reads only level 0", lambda log: log.set_sampler(LINEAR_MODE, maxLod=0), with_levels(1)),
    ("trilinear sampler that reads the nearest level", lambda log: log.set_sampler(LINEAR_MODE, mipmapMode=NEAREST_MODE),
     "a sampler reads 7 levels without blending them"),
    ("trilinear sampler that rounds to level 1", lambda log: log.set_sampler(LINEAR_MODE, mipmapMode=NEAREST_MODE, maxLod=0.5),
     "a sampler reads 2 levels without blending them"),
    ("trilinear draw with the bilinear sampler", lambda log: log.swap_sampler(), misread(FIRST, {TRILINEAR_DRAW: (*FIRST_LEVEL, 1)})),
    ("trilinear draw that keeps the bilinear sampler", lambda log: log.bind_apart(TRILINEAR_DRAW, 0),
     misread(FIRST, {TRILINEAR_DRAW: (*FIRST_LEVEL, 1)})),
    ("trilinear binding for compute alone", lambda log: log.bind_for_compute(TRILINEAR_DRAW, False),
     misread(FIRST, {TRILINEAR_DRAW: (*BASE, 1)})),
    ("linear draw without its sampler", lambda log: log.bind_without_sampler(), re.escape("draw 0 in linear (smooth) has no sampler")),
    ("sampler bound in place of the texture", lambda log: log.bind_sampler_as_texture(),
     "set 0 of a layout was bound to a set with other bindings"),
    *((f"{name} bound through an incompatible layout", lambda log, binds=binds: log.bind_through_another_layout(CONSTANTS, binds),
       "an indexed draw has no texture") for name, binds in {
           "texture and sampler": [(0, (0, 1), "other")], "texture alone": [(0, (0, 1), None), (0, (0,), "other")],
           "sampler alone": [(0, (0, 1), None), (1, (1,), "other")]}.items()),
    ("sampler lost to a layout with another first set",
     lambda log: log.bind_through_another_layout(SAMPLER_FIRST, [(0, (0, 1), None), (0, (1,), "other"), (0, (0,), None)]),
     re.escape("draw 4 in first (smooth) has no sampler")),
    ("upload recorded after the draw that reads it", lambda log: log.upload_after_draw(),
     "TEXTURE2D 1x1 was read before its upload"),
    *((f"{kind} destroyed before the wait", lambda log, kind=kind: log.destroy_early(kind), pending(details)) for kind, details in BOUND.items()),
    *((f"{kind} destroyed before its draw", lambda log, kind=kind: log.destroy_before_draw(kind), pending(details))
      for kind, details in BOUND.items() if kind != "framebuffer"),
    ("view destroyed before its frame", lambda log: log.destroy_before_frame("view"), "an indexed draw has no texture"),
    ("sampler destroyed before its frame", lambda log: log.destroy_before_frame("sampler"),
     re.escape("draw 0 in restarted (smooth) has no sampler")),
    ("depth view destroyed before the wait", lambda log: log.destroy_early("depth view"), pending("VIEW")),
    ("depth image destroyed before the wait", lambda log: log.destroy_early("depth image"), pending("TEXTURE2D 384x256")),
    ("depth image with a swapchain handle destroyed before the wait", lambda log: log.lose_depth_with_swapchain_image(),
     pending("TEXTURE2D 320x192")),
    ("view of a destroyed swapchain image", lambda log: log.view_destroyed_swapchain(), r"\w+ was used outside its lifetime"),
    ("sampler destroyed twice", lambda log: log.destroy_sampler_twice(), r"vkDestroySampler destroyed unknown \w+"),
    ("descriptor set freed before the wait", lambda log: log.free_set(True), pending("DESCRIPTOR SET")),
    *((f"{kind} never destroyed", lambda log, kind=kind: log.leak(kind), left(details)) for kind, details in BOUND.items() if "pool" not in kind),
    *((f"{kind} never destroyed", lambda log, kind=kind: log.leak(kind), r"shutdown left \['POOL'(?:, 'DESCRIPTOR SET')+\]")
      for kind in BOUND if "pool" in kind),
    ("pipeline layout destroyed while it is recorded", lambda log: log.destroy_layout_while_recording(),
     "a pipeline layout was destroyed while a command list that uses it was recorded"),
    ("layout of push constants destroyed while it is recorded", lambda log: log.push_through_destroyed_layout(),
     "a pipeline layout was destroyed while a command list that uses it was recorded"),
    ("set layout destroyed before its set is written", lambda log: log.destroy_set_layout_before_write(),
     "a descriptor set changed after its layout was destroyed"),
    ("descriptor written again before the wait", lambda log: log.write_again(), "a descriptor set changed before earlier work completed"),
    ("sampler written as an image", lambda log: log.write_as("VK_DESCRIPTOR_TYPE_SAMPLED_IMAGE"),
     "a VK_DESCRIPTOR_TYPE_SAMPLED_IMAGE was written to binding 0 of a set with {'0': 'VK_DESCRIPTOR_TYPE_SAMPLER'}"),
    ("descriptors copied from another set", lambda log: log.set_write(descriptorCopyCount=1), "the trace check cannot read descriptor copies"),
    ("descriptor written past its binding", lambda log: log.set_write(dstArrayElement=1), "the trace check cannot read arrays of descriptors"),
    ("descriptor written by a template", lambda log: log.rename("vkUpdateDescriptorSets", "vkUpdateDescriptorSetWithTemplate"),
     "the trace check cannot read vkUpdateDescriptorSetWithTemplate"),
    ("sampler fixed in its set layout", lambda log: log.make_sampler_immutable(), "the trace check cannot read immutable samplers"),
    ("descriptor sets never allocated after a failure", lambda log: log.fail("vkAllocateDescriptorSets", False),
     r"\w+ was used outside its lifetime"),
    ("image never bound after a failure", lambda log: log.fail("vkBindImageMemory", False),
     r"TEXTURE2D \d+x\d+ was used before it had memory"),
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
    ("call that copies fewer regions than it lists", lambda log: log.set_region_count(6), "vkCmdCopyBufferToImage counts 6 pRegions but lists 7"),
    ("readback with four extra texels in each row", lambda log: log.set_readback(bufferRowLength=68), misread_back(0, 64, 64, 272)),
    ("readback written past the start of its buffer", lambda log: log.set_readback(bufferOffset=4), misread_back(4, 64, 64, 256)),
    ("level 1 copied with an image height below its rows", lambda log: log.set_level(1, bufferImageHeight=31),
     "a copy of level 1 moves 32 rows with an image height of 31"),
    ("readback with an image height below its rows", lambda log: log.set_readback(bufferImageHeight=63),
     "a copy of level 0 moves 64 rows with an image height of 63"),
    ("readback of half the rows", lambda log: log.set_readback(height=32), misread_back(0, 64, 32, 256)),
    ("readback of two layers", lambda log: log.set_readback(layerCount=2), re.escape("a copy of level 0 has {'layerCount': '2'}")),
    *((f"level written by {name}", lambda log, name=name: log.transfer(name), "a blit replaced the CPU mip reduction")
      for name in ("vkCmdBlitImage", "vkCmdBlitImage2")),
    *((f"memory bound by {name}2", lambda log, name=name: log.rename(name, f"{name}2"), f"the trace check cannot read {name}2")
      for name in ("vkBindImageMemory", "vkBindBufferMemory")),
    *((f"extra transfer by {name}", lambda log, name=name: log.transfer(name), f"the trace check cannot read {name}")
      for name in ("vkCmdCopyBufferToImage2", "vkCmdCopyImage", "vkCmdClearColorImage", "vkCmdUpdateBuffer")),
]
UPLOAD_VULKAN = [
    ("failed buffer destroyed after its memory", lambda log: log.free_failed_first("BUFFER"), freed_first(STAGING)),
    ("failed image destroyed after its memory", lambda log: log.free_failed_first("TEXTURE2D"), freed_first(IMAGE)),
]
RENDERERS = {"vulkan": (Vulkan, VALID_VULKAN, BROKEN_VULKAN, UPLOAD_VULKAN), "d3d12": (D3d12, VALID_D3D12, BROKEN_D3D12, UPLOAD_D3D12)}
COPIES = {"ID3D12GraphicsCommandList_CopyBufferRegion": "to, 0, from, 0, 104", "ID3D12GraphicsCommandList_CopyResource": "to, from"}
COPY_BUFFER = """
copy_buffer :: (commands: *ID3D12GraphicsCommandList, to: *ID3D12Resource, from: *ID3D12Resource) {{
    {}(commands, {});
}}
"""
SWAPPED = {
    "base": (with_levels(1), r"first trilinear strip at 312, 154 gave red values \[.*\]"),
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
    renderer, valid, broken, upload = RENDERERS[backend]
    frames = [*((name, edit, None) for name, edit in [*VALID, *valid]), *BROKEN, *broken]
    for probe, source, cases in (("frames", "trace", frames), ("upload", "upload", UPLOAD + upload)):
        path = run / f"{source}-{backend}/fixture.log"
        original = renderer(path)
        verdict = judge_trace(backend, probe, original, folder)
        if verdict != "PASS":
            raise SystemExit(f"FAIL the unedited {source} log of {backend} gives {verdict!r}")
        for name, edit, reason in cases:
            log = renderer(path)
            edit(log)
            if log.entries == original.entries:
                raise SystemExit(f"FAIL {name} changed nothing on {backend}")
            yield f"{source}: {name}", reason, judge_trace(backend, probe, log, folder)


def swapped_runs(run, backend, folder):
    renderer, *_ = RENDERERS[backend]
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


def staged_modules(run, backend, folder):
    for name, arguments in COPIES.items() if backend == "d3d12" else ():
        tree = folder / name
        for part in "modules", "verification/fixtures":
            shutil.copytree(ROOT / part, tree / part)
        with (tree / "modules/mrknlib/d3d12/module.jai").open("a", encoding="utf-8") as module:
            module.write(COPY_BUFFER.format(name, arguments))
        command = [sys.executable, "-B", tree / "verification/fixtures/filtering_trace.py", "stage", "trace", tree / "staged"]
        result = subprocess.run(command, capture_output=True, text=True)
        yield f"stage: {name}", f"the trace check cannot read {name}", result.stderr.strip() if result.returncode else "PASS"


def main(run):
    judged = wrong = 0
    with tempfile.TemporaryDirectory() as folder:
        for backend in RENDERERS:
            for judge in edited_traces, swapped_runs, edited_frames, staged_modules:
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
