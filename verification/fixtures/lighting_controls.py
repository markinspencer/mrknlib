import argparse
import contextlib
import io
import re
import tempfile
from pathlib import Path
from typing import NamedTuple

from lighting_trace import READERS, WINDINGS, check
from solid_mesh import read_log
from solid_mesh_controls import combine, drop, locate, move, repeat, replace, rewrite_indices


class Calls(NamedTuple):
    begin: str
    pipeline: str
    vertex_buffer: str
    index_buffer: str
    indexed: str
    vertices: str
    close: str
    submit: str
    present: str
    pair: str


CALLS = {
    "d3d12": Calls("TRACE begin", "TRACE select", "TRACE vertex_buffers", "TRACE index_buffer", "TRACE indexed", "TRACE vertices",
                   "TRACE close", "TRACE execute", "TRACE present", "TRACE vertex_buffers {commands} 0 {mesh} {upload}\n"),
    "vulkan": Calls("vkBeginCommandBuffer", "vkCmdBindPipeline", "vkCmdBindVertexBuffers", "vkCmdBindIndexBuffer", "vkCmdDrawIndexed",
                    "vkCmdDraw(", "vkEndCommandBuffer", "vkQueueSubmit", "vkQueuePresentKHR", """\
vkCmdBindVertexBuffers(commandBuffer, firstBinding, bindingCount, pBuffers, pOffsets) returns void:
    commandBuffer: VkCommandBuffer = {commands}
    firstBinding: uint32_t = 1
    bindingCount: uint32_t = 2
        pBuffers[0]: const VkBuffer = {upload}
        pBuffers[1]: const VkBuffer = {mesh}
        pOffsets[0]: const VkDeviceSize = 0
        pOffsets[1]: const VkDeviceSize = 0
"""),
}
RESET = """\
vkResetCommandBuffer(commandBuffer, flags) returns VkResult VK_SUCCESS (0):
    commandBuffer: VkCommandBuffer = {commands}
    flags: VkCommandBufferResetFlags = 0
"""
CREATE = r"TRACE create (\S+) BUFFER {0}x1 (\d+)\n|vkCreateBuffer\((?:.*\n)+?\s+size:.* = {0}\n(?:.*\n)+?\s+pBuffer:.* = (\S+)\n"
RELEASE = r"TRACE release {0} |vkDestroyBuffer\((?:.*\n)+?\s+buffer:.* = {0}\n"
COMMANDS = r"commandBuffer:.* = |^TRACE \w+ "
SUBMITTED = r"pCommandBuffers\[0\]:.* = |^TRACE execute "
STATUS = r"returns VkResult |^TRACE (?:begin|close) \S+ "
WAIT_ALL = r"waitAll:.* = "
SLOT = r"firstBinding:.* = |^TRACE vertex_buffers \S+ "
BUFFER = r"pBuffers\[0\]:.* = |^TRACE vertex_buffers \S+ \d+ "
STARTS = {"index": r"firstIndex:.* = |^TRACE indexed(?: \S+){3} ", "vertex": r"vertexOffset:.* = |^TRACE indexed(?: \S+){4} ",
          "instance": r"firstInstance:.* = |^TRACE indexed(?: \S+){5} "}
LIT_1, LIT_2, LIT_3 = ((848, number) for number in range(3))
PATCH_1, PATCH_2 = ((152, number) for number in range(2))
ORDINARY, REVERSED = map(list, WINDINGS)
RECOVERED = "BEGIN recovered"
SURFACE_DATA = "END interleaved", "TRACE indices"
CROSSED = "a draw takes indices from resource .*, but vertices from resource"
DEGENERATE = "a triangle without three different vertices"
NO_INDICES = "an indexed draw has no index buffer in its command list"
NO_LIST = "work was recorded outside an open command list"
NO_VERTICES = r"a draw has no vertex buffer at slot \d, which its pipeline reads"
NOT_CLOSED = "has no closed recording"
RELEASED = "which no live buffer holds|before its last use completed"
RESET_EARLY = "commands reset before their execution"
WRONG_MESH = r"step \d+ expected \('frame', .*, found \('frame', "


class Allocation(NamedTuple):
    line: int
    handle: str
    addresses: range


def allocation(log, mesh):
    size, number = mesh
    pattern = re.compile(CREATE.format(size))
    created = [(index, *match.groups("")) for index, line in enumerate(log) if (match := pattern.match(line))]
    index, resource, address, buffer = created[number]
    return Allocation(index, resource or buffer, range(int(address), int(address) + size) if address else range(0))


def relocated(old):
    distance = 1 << 40
    return old._replace(handle=f"{old.handle}-unique", addresses=range(old.addresses.start + distance, old.addresses.stop + distance))


def redirect(line, targets):
    def target(match):
        word = match.group()
        for old, new in targets:
            if word == old.handle:
                return new.handle
            if word.isdigit() and int(word) in old.addresses:
                return str(int(word) - old.addresses.start + new.addresses.start)
        return word
    return re.sub(r"[\w-]+", target, line)


def value(pattern, line):
    return re.search(rf"(?:{pattern})(\S+)", line).group(1)


def in_frame(log, name):
    return range(locate(log, (f"BEGIN {name}\n",)), locate(log, (f"END {name} ",)))


def retire(mesh, *before):
    def edit(log):
        buffer = allocation(log, mesh)
        release = re.compile(RELEASE.format(buffer.handle))
        first = next(index for index in range(buffer.line, len(log)) if release.match(log[index]))
        last = first if log[first].startswith("TRACE") else next(
            index for index in range(first, len(log)) if log[index].startswith("vkFreeMemory"))
        memory = [buffer._replace(handle=handle) for handle in re.findall(r"\n\s+memory:.* = (\S+)", log[last])]
        targets = [(old, relocated(old)) for old in (buffer, *memory)]
        lifetime = slice(buffer.line, last + 1)
        log[lifetime] = [redirect(line, targets) for line in log[lifetime]]
        lines = log[first:last + 1]
        del log[first:last + 1]
        index = locate(log, before)
        log[index:index] = lines
    return edit


def draw_instead(frame, meshes):
    def edit(log):
        targets = [(allocation(log, mesh), allocation(log, other)) for mesh, other in meshes.items()]
        for index in in_frame(log, frame):
            log[index] = redirect(log[index], targets)
    return edit


def unbind(frame, mesh, call=""):
    def edit(log):
        buffer = allocation(log, mesh)
        targets = [(buffer, relocated(buffer))]
        lines = in_frame(log, frame)
        log[lines.start:lines.stop] = [log[index] for index in lines
                                       if redirect(log[index], targets) == log[index] or not log[index].startswith(call)]
    return edit


def bind_pair(calls, source, *before):
    def edit(log):
        mesh_bind = before[0], calls.pipeline, calls.vertex_buffer
        mesh, upload = (log[locate(log, path)] for path in (mesh_bind, (*mesh_bind, calls.vertex_buffer)))
        buffers = {"mesh": value(BUFFER, mesh), "upload": value(BUFFER, upload)}
        line = calls.pair.format(commands=value(COMMANDS, mesh), mesh=buffers[source], upload=buffers["upload"])
        log.insert(locate(log, before), line)
    return edit


def bind_indices_at_vertices(calls):
    def edit(log):
        start = allocation(log, LIT_3).addresses.start
        replace(r"\n\s+offset:.* = |^TRACE index_buffer \S+ ", start, RECOVERED, calls.index_buffer)(log)
    return edit


def rename_commands(calls, frame):
    def edit(log):
        commands = value(COMMANDS, log[locate(log, (f"BEGIN {frame}\n", calls.begin))])
        for index in in_frame(log, frame):
            log[index] = log[index].replace(commands, "renamed")
    return edit


def submit_nothing(calls):
    def edit(log):
        index = locate(log, (RECOVERED, calls.submit))
        line = re.sub(r"\n\s+pCommandBuffers\[0\]:.*|(?<=^TRACE execute) .*", "", log[index])
        log[index] = re.sub(r"(commandBufferCount:.* = )1", r"\g<1>0", line)
    return edit


def reset_commands(calls):
    def edit(log):
        index = locate(log, (RECOVERED, calls.submit))
        log.insert(index, RESET.format(commands=value(COMMANDS, log[locate(log, (RECOVERED, calls.begin))])))
    return edit


def allocate_second_patch_first(log):
    first, second = allocation(log, PATCH_1).line, allocation(log, PATCH_2).line
    end = locate(log, ("BEGIN banked",))
    log[first:end] = log[second:end] + log[first:second]


def written(log, order):
    return next(index for index, line in enumerate(log) if line.endswith(f" {order}\n"))


def exchange_index_data(log):
    ordinary, reversed_order = written(log, ORDINARY), written(log, REVERSED)
    for index, order in ((ordinary, REVERSED), (reversed_order, ORDINARY)):
        log[index] = re.sub(r"\[.*\]", str(order), log[index])


def overwrite(order, data):
    def edit(log):
        index = written(log, order)
        log.insert(index + 1, log[index].replace(str(order), str(data)))
    return edit


def bind_without_offset(calls):
    def edit(log):
        index = locate(log, (RECOVERED, calls.index_buffer))
        log[index] = re.sub(r"\n\s+offset:.*|(?<=^TRACE index_buffer) .*", "", log[index])
    return edit


def draw_twice(*path):
    return replace(r"instanceCount:.* = |^TRACE vertices \S+ \d+ ", 2, *path)


untouched = combine()


def valid_histories(calls):
    split = "BEGIN split", calls.index_buffer
    camera = "BEGIN camera", calls.pipeline, calls.vertex_buffer
    unlit_instances = "BEGIN unlit", calls.pipeline, calls.vertex_buffer, calls.vertex_buffer
    shadow = "BEGIN shadow", calls.pipeline, calls.vertex_buffer
    return [
        ("untouched log", untouched),
        ("released mesh retires after the next allocation", retire(LIT_1, "BEGIN defaults")),
        ("patches allocated in the other order", allocate_second_patch_first),
        ("draw reuses the mesh bound for the previous draw", drop("BEGIN scalar", *[calls.index_buffer] * 3)),
        ("mesh bound again between split draws",
         combine(repeat(*split), move((*split, calls.index_buffer), ("BEGIN split", *[calls.indexed] * 2)))),
        ("mesh and another buffer bound by one call",
         combine(bind_pair(calls, "mesh", "BEGIN camera", calls.index_buffer), drop(*camera))),
        ("another buffer bound before the mesh", bind_pair(calls, "upload", "BEGIN reflected", calls.pipeline, calls.vertex_buffer)),
        ("another buffer bound at an ignored slot", combine(repeat(*unlit_instances), replace(SLOT, 7, *unlit_instances))),
        ("index buffer bound before the vertices", move(("BEGIN shadow", calls.index_buffer), shadow)),
        ("frame recorded on another command list", rename_commands(calls, "culled")),
        ("index data written twice before its first use", repeat("TRACE indices")),
    ]


def valid_on_one_renderer(backend):
    if backend == "d3d12":
        return []
    several = "END camera", "vkWaitForFences"
    return [
        ("wait for any fence that lists one", replace(WAIT_ALL, 0, "BEGIN scalar", "vkWaitForFences")),
        ("wait for any of three fences before a wait for all", combine(repeat(*several), replace(WAIT_ALL, 0, *several))),
    ]


def broken_on_one_renderer(backend, calls):
    if backend == "d3d12":
        triangles = "BEGIN grouped", calls.pipeline, calls.pipeline, calls.vertex_buffer
        return [
            ("mesh vertices replaced by the triangles", drop("BEGIN grouped", calls.vertices, calls.vertex_buffer), CROSSED),
            ("triangles replaced by the mesh vertices", drop(*triangles), "a draw without indices reads the mesh"),
        ]
    return [
        ("command buffer reset before its submission", reset_commands(calls), RESET_EARLY),
        ("wait for any of three fences", replace(WAIT_ALL, 0, "END shadow", "vkWaitForFences"),
         "commands reset before earlier work completed"),
        ("fewer fences listed than counted", replace(r"fenceCount:.* = ", 4, "END shadow", "vkWaitForFences"),
         "a wait for 4 fences lists 3"),
        ("submission count of zero", replace(r"submitCount:.* = ", 0, RECOVERED, calls.submit), "0 submissions with"),
        ("more vertex buffers bound than listed", replace(r"bindingCount:.* = ", 2, RECOVERED, calls.vertex_buffer),
         "binds 2 vertex buffers but lists 1"),
    ]


def broken_histories(calls):
    rotated = "BEGIN rotated-scaled"
    keep_first = retire(LIT_1, "BEGIN banked")
    first_data = "END defaults", "TRACE indices"
    vertex_bind, index_bind = (RECOVERED, calls.pipeline, calls.vertex_buffer), (RECOVERED, calls.index_buffer)
    draw, begin, close, submit = ((RECOVERED, call) for call in (calls.indexed, calls.begin, calls.close, calls.submit))
    third_patch = "BEGIN banked", calls.indexed, calls.indexed, calls.vertex_buffer
    return [
        ("no index buffer after another frame bound the same mesh", drop(rotated, calls.index_buffer), NO_INDICES),
        ("index buffer bound before its command list opens", move((rotated, calls.index_buffer), (rotated, calls.begin)), NO_LIST),
        ("index buffer bound after its draw", move((rotated, calls.index_buffer), (rotated, calls.vertices)), NO_INDICES),
        ("no index buffer in the recovered frame", drop(*index_bind), NO_INDICES),
        ("no vertex buffer in the recovered frame", unbind("recovered", LIT_3, calls.vertex_buffer), NO_VERTICES),
        ("index buffer bound at the vertex data", bind_indices_at_vertices(calls), "starts at byte 0, its data at 704"),
        ("unbound mesh released before its presentation",
         combine(unbind("recovered", LIT_3), retire(LIT_3, RECOVERED, calls.present)), NO_VERTICES),
        ("mesh released between its binding and its draw", retire(LIT_3, *draw), RELEASED),
        ("mesh released before its submission completes", retire(LIT_3, "END recovered"), RELEASED),
        ("released mesh drawn by its old handle",
         combine(retire(LIT_1, "BEGIN defaults"), draw_instead("defaults", {LIT_2: LIT_1})),
         "which no live buffer holds|was used outside its lifetime"),
        ("earlier live mesh drawn in place of its replacement",
         combine(keep_first, draw_instead("defaults", {LIT_2: LIT_1})), WRONG_MESH),
        ("first patch drawn in place of the second", draw_instead("banked", {PATCH_2: PATCH_1}), WRONG_MESH),
        ("second patch drawn in place of the first", draw_instead("banked", {PATCH_1: PATCH_2}), WRONG_MESH),
        ("patches drawn in place of each other", draw_instead("banked", {PATCH_1: PATCH_2, PATCH_2: PATCH_1}), WRONG_MESH),
        ("patches uploaded with each other's index data", exchange_index_data, WRONG_MESH),
        ("first patch without index data", drop(*first_data), "which holds none"),
        ("second patch without index data", drop(*first_data, "TRACE indices"), "which holds none"),
        ("index data written again after its binding",
         combine(repeat(*first_data), move((*first_data, "TRACE indices"), ("BEGIN banked", calls.present))),
         "changed after its first use"),
        ("depth triangle drawn twice", draw_twice("BEGIN scalar", calls.vertices), "a draw of 6 vertices has 2 instances"),
        ("overlay rectangles drawn twice", draw_twice("BEGIN scalar", calls.vertices, calls.vertices),
         "a draw of 12 vertices has 2 instances"),
        ("mesh bound only at an ignored slot", replace(SLOT, 7, *vertex_bind), NO_VERTICES),
        ("third patch bound at an ignored slot", replace(SLOT, 4, *third_patch), CROSSED),
        ("another buffer bound over the mesh", bind_pair(calls, "upload", *draw), CROSSED),
        *((f"indexed draw that starts at {start} 3", replace(pattern, 3, "BEGIN banked", calls.indexed),
           "starts past its first index, vertex or instance") for start, pattern in STARTS.items()),
        ("vertices bound on another command list", replace(COMMANDS, "other", *vertex_bind), NO_LIST),
        ("index buffer bound on another command list", replace(COMMANDS, "other", *index_bind), NO_LIST),
        ("draw recorded on another command list", replace(COMMANDS, "other", *draw), NO_LIST),
        ("command list closed before its draw", move(close, draw), NO_LIST),
        ("command list never closed", drop(*close), NOT_CLOSED),
        ("command list that fails to open", replace(STATUS, -1, *begin), "returned -1"),
        ("command list that fails to close", replace(STATUS, -1, *close), "returned -1"),
        ("command list opened again before its submission", combine(repeat(*begin), move(begin, submit)), RESET_EARLY),
        ("another command list submitted", replace(SUBMITTED, "other", *submit), NOT_CLOSED),
        ("submission of no command list", submit_nothing(calls), "an execution has no command list"),
        ("ordinary patch overwritten with zeros", overwrite(ORDINARY, [0] * 6), DEGENERATE),
        ("reversed patch overwritten with zeros", overwrite(REVERSED, [0] * 6), DEGENERATE),
        ("ordinary patch overwritten with reversed indices", overwrite(ORDINARY, REVERSED), WRONG_MESH),
        ("recovered surface overwritten with zeros", rewrite_indices(str([0] * 36), *SURFACE_DATA), DEGENERATE),
        ("index data shorter than its draw", rewrite_indices(str([0, 1, 2]), *SURFACE_DATA),
         "a draw of 36 indices reads a mesh that holds 3"),
        ("index data that is not a number", rewrite_indices("[0, 1, two]", *SURFACE_DATA), "cannot read 'TRACE indices"),
        ("index data written to an unknown address", replace("TRACE indices ", 1, *SURFACE_DATA), "mesh data was written to 1"),
        ("index buffer bound without an offset", bind_without_offset(calls),
         "cannot read 'TRACE index_buffer'|vkCmdBindIndexBuffer has no offset"),
    ]


LIVE = [
    ("live run with extra, repeated and joined bindings", "rebound", untouched, None),
    ("live run that draws each patch with the other's vertices", "crossed", untouched, CROSSED),
    ("live run that overwrites the recovered surface with zeros", "zeroed", untouched, DEGENERATE),
]


def verdict(backend, path):
    try:
        with contextlib.redirect_stdout(io.StringIO()):
            check(backend, "frames", path)
    except SystemExit as error:
        return str(error)
    return "PASS"


def main(run):
    judged = wrong = 0
    with tempfile.TemporaryDirectory() as folder:
        path = Path(folder) / "fixture.log"
        for backend, calls in CALLS.items():
            logs = {probe: re.split(r"^(?=\S)", read_log(run / f"{probe}-{backend}/fixture.log"), flags=re.MULTILINE)
                    for probe in ("trace", *(probe for _, probe, _, _ in LIVE))}
            valid = [*valid_histories(calls), *valid_on_one_renderer(backend)]
            every_change = combine(*(edit for _, edit in valid))
            cases = [*LIVE, *((name, "trace", edit, None) for name, edit in [*valid, ("every valid change together", every_change)])]
            cases += [(f"{name} ({history})", "trace", combine(prepare, edit), reason)
                      for name, edit, reason in [*broken_histories(calls), *broken_on_one_renderer(backend, calls)]
                      for history, prepare in (("untouched log", untouched), ("every valid change", every_change))]
            for name, probe, edit, reason in cases:
                log = logs[probe].copy()
                edit(log)
                if log == logs[probe] and edit is not untouched:
                    raise SystemExit(f"FAIL {name} changed nothing on {READERS[backend][0]}")
                path.write_text("".join(log), encoding="utf-8", newline="\n")
                found = verdict(backend, path)
                correct = found == "PASS" if reason is None else re.match(f"FAIL .*(?:{reason})", found)
                judged += 1
                wrong += not correct
                print(f"{'ok   ' if correct else 'WRONG'} {backend:6} {name:78} {found}")
    if wrong:
        raise SystemExit(f"FAIL the checker misjudged {wrong} of {judged} logs")
    print(f"PASS the checker judged {judged} logs correctly")


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description="Edit real lighting traces and verify the checker's verdicts.")
    parser.add_argument("run", type=Path, help="folder with a PROBE-BACKEND/fixture.log for each probe and renderer")
    main(parser.parse_args().run)
