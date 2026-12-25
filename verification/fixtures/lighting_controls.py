import argparse
import contextlib
import io
import re
import tempfile
from pathlib import Path
from typing import NamedTuple

from lighting_trace import READERS, WINDINGS, check
from solid_mesh import read_log
from solid_mesh_controls import combine, drop, locate, move, repeat


class Calls(NamedTuple):
    reset: str
    vertex_buffer: str
    bind: str
    indexed: str
    vertices: str
    present: str


CALLS = {
    "d3d12": Calls("TRACE reset", "TRACE vertex_buffer", "TRACE index_buffer", "TRACE indexed", "TRACE vertices", "TRACE present"),
    "vulkan": Calls("vkBeginCommandBuffer", "vkCmdBindVertexBuffers", "vkCmdBindIndexBuffer", "vkCmdDrawIndexed", "vkCmdDraw(",
                    "vkQueuePresentKHR"),
}
CREATE = r"TRACE create (\S+) BUFFER {0}x1\n|vkCreateBuffer\((?:.*\n)+?\s+size:.* = {0}\n(?:.*\n)+?\s+pBuffer:.* = (\S+)\n"
RELEASE = r"TRACE release {0} |vkDestroyBuffer\((?:.*\n)+?\s+buffer:.* = {0}\n"
LIT_1, LIT_2, LIT_3 = ((848, number) for number in range(3))
PATCH_1, PATCH_2 = ((152, number) for number in range(2))


def allocation(log, mesh):
    size, number = mesh
    pattern = re.compile(CREATE.format(size))
    found = [(index, match.group(1) or match.group(2)) for index, line in enumerate(log) if (match := pattern.match(line))]
    return found[number]


def in_frame(log, name):
    return range(locate(log, (f"BEGIN {name}\n",)), locate(log, (f"END {name} ",)))


def retire(mesh, *before):
    def edit(log):
        start, handle = allocation(log, mesh)
        release = re.compile(RELEASE.format(handle))
        first = next(index for index in range(start, len(log)) if release.match(log[index]))
        last = first if log[first].startswith("TRACE") else next(
            index for index in range(first, len(log)) if log[index].startswith("vkFreeMemory"))
        for name in handle, *re.findall(r"\n\s+memory:.* = (\S+)", log[last]):
            log[start:last + 1] = [line.replace(name, f"{name}-unique") for line in log[start:last + 1]]
        lines = log[first:last + 1]
        del log[first:last + 1]
        index = locate(log, before)
        log[index:index] = lines
    return edit


def draw_instead(frame, meshes):
    def edit(log):
        handles = {allocation(log, mesh)[1]: allocation(log, other)[1] for mesh, other in meshes.items()}
        for index in in_frame(log, frame):
            log[index] = re.sub("|".join(handles), lambda match: handles[match.group()], log[index])
    return edit


def unbind(frame, mesh, call=""):
    def edit(log):
        _, handle = allocation(log, mesh)
        lines = in_frame(log, frame)
        log[lines.start:lines.stop] = [log[index] for index in lines if handle not in log[index] or not log[index].startswith(call)]
    return edit


def allocate_second_patch_first(log):
    (first, _), (second, _) = allocation(log, PATCH_1), allocation(log, PATCH_2)
    end = locate(log, ("BEGIN banked",))
    log[first:end] = log[second:end] + log[first:second]


def exchange_index_data(log):
    ordinary, reversed_order = WINDINGS
    exchanged = {ordinary: reversed_order, reversed_order: ordinary}
    for index, line in enumerate(log):
        for order, other in exchanged.items():
            if line.endswith(f" {order}\n"):
                log[index] = line.replace(order, other)
                break


def change(pattern, value, *path):
    def edit(log):
        index = locate(log, path)
        log[index] = re.sub(rf"({pattern})\d+\n", rf"\g<1>{value}\n", log[index])
    return edit


def draw_twice(*path):
    return change(r"instanceCount:.* = |TRACE vertices \d+ ", 2, *path)


def valid_histories(calls):
    split = "BEGIN split", calls.bind
    return [
        ("untouched log", combine()),
        ("released mesh retires after the next allocation", retire(LIT_1, "BEGIN defaults")),
        ("patches allocated in the other order", allocate_second_patch_first),
        ("draw reuses the mesh bound for the previous draw", drop("BEGIN scalar", *[calls.bind] * 3)),
        ("mesh bound again between split draws",
         combine(repeat(*split), move((*split, calls.bind), ("BEGIN split", *[calls.indexed] * 2)))),
    ]


def broken_on_one_renderer(backend, calls):
    if backend == "d3d12":
        return [("mesh vertices replaced by the triangles", drop("BEGIN grouped", *[calls.vertex_buffer] * 3))]
    return [(f"indexed draw with {field} 3", change(rf"{field}:.* = ", 3, "BEGIN banked", calls.indexed))
            for field in ("firstIndex", "vertexOffset", "firstInstance")]


def broken_histories(calls):
    rotated, recovered = ("BEGIN rotated-scaled",), ("BEGIN recovered",)
    keep_first = retire(LIT_1, "BEGIN banked")
    first_data = "END defaults", "TRACE indices"
    return [
        ("no index buffer after another frame bound the same mesh", drop(*rotated, calls.bind)),
        ("index buffer bound before its command list opens", move((*rotated, calls.bind), (*rotated, calls.reset))),
        ("index buffer bound after its draw", move((*rotated, calls.bind), (*rotated, calls.vertices))),
        ("no index buffer in the recovered frame", drop(*recovered, calls.bind)),
        ("no vertex buffer in the recovered frame", unbind("recovered", LIT_3, calls.vertex_buffer)),
        ("index buffer bound at the vertex data", change(r"\n\s+offset:.* = |TRACE index_buffer \S+ ", 0, *recovered, calls.bind)),
        ("unbound mesh released before its presentation",
         combine(unbind("recovered", LIT_3), retire(LIT_3, *recovered, calls.present))),
        ("mesh released between its binding and its draw", retire(LIT_3, *recovered, calls.indexed)),
        ("mesh released before its submission completes", retire(LIT_3, "END recovered")),
        ("released mesh drawn by its old handle",
         combine(retire(LIT_1, "BEGIN defaults"), draw_instead("defaults", {LIT_2: LIT_1}))),
        ("earlier live mesh drawn in place of its replacement",
         combine(keep_first, draw_instead("defaults", {LIT_2: LIT_1}))),
        ("first patch drawn in place of the second", draw_instead("banked", {PATCH_2: PATCH_1})),
        ("second patch drawn in place of the first", draw_instead("banked", {PATCH_1: PATCH_2})),
        ("patches drawn in place of each other", draw_instead("banked", {PATCH_1: PATCH_2, PATCH_2: PATCH_1})),
        ("patches uploaded with each other's index data", exchange_index_data),
        ("first patch without index data", drop(*first_data)),
        ("second patch without index data", drop(*first_data, "TRACE indices")),
        ("index data written again after its binding",
         combine(repeat(*first_data), move((*first_data, "TRACE indices"), ("BEGIN banked", calls.present)))),
        ("depth triangle drawn twice", draw_twice("BEGIN scalar", calls.vertices)),
        ("overlay rectangles drawn twice", draw_twice("BEGIN scalar", calls.vertices, calls.vertices)),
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
            original = re.split(r"^(?=\S)", read_log(run / f"trace-{backend}/fixture.log"), flags=re.MULTILINE)
            valid = valid_histories(calls)
            every_change = combine(*(edit for _, edit in valid))
            cases = [(name, edit, True) for name, edit in [*valid, ("every valid change together", every_change)]]
            cases += [(f"{name} ({history})", combine(prepare, edit), False)
                      for name, edit in [*broken_histories(calls), *broken_on_one_renderer(backend, calls)]
                      for history, prepare in (("untouched log", combine()), ("every valid change", every_change))]
            for name, edit, accept in cases:
                log = original.copy()
                edit(log)
                if log == original and name != "untouched log":
                    raise SystemExit(f"FAIL {name} changed nothing on {READERS[backend][0]}")
                path.write_text("".join(log), encoding="utf-8", newline="\n")
                found = verdict(backend, path)
                correct = found == "PASS" if accept else found.startswith("FAIL ")
                judged += 1
                wrong += not correct
                print(f"{'ok   ' if correct else 'WRONG'} {backend:6} {name:78} {found}")
    if wrong:
        raise SystemExit(f"FAIL the checker misjudged {wrong} of {judged} logs")
    print(f"PASS the checker judged {judged} logs correctly")


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description="Edit real lighting traces and verify the checker's verdicts.")
    parser.add_argument("run", type=Path, help="folder with a trace-BACKEND/fixture.log for each renderer")
    main(parser.parse_args().run)
