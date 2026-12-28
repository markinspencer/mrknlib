# Check the parity inventory

Run this PowerShell block from the repository root with Python 3.12 or newer and access to GitHub. It reads the five pinned headers in memory. It does not build the library or write files.

It checks these things.

- Every function of raylib and raymath has one row, in order. The totals match the rows.
- Every call that a row marks `Both` or `Vulkan` is public in the module with these parameters. A `*` stands in front of a parameter exactly when it is a pointer.
- Every signature in the [2D interface](../API-2D.md) is public in the module.
- The page with [every call](../../../modules/mrknlib/calls.md) shows every public signature once, exactly as in the source, and nothing else. It names every other public declaration.
- Every raylib function that a row marks `Both` or `Vulkan` is named on that page beside the call of the row. The ones with `Jai` are named there too. Every name in its column for raylib exists in the headers.

Expected result is `Inventory matches the pinned sources, the module and the summary.` The figures for each page are total, both, Vulkan, Jai and later. The additional Jai totals count comparison strategies across the same declarations. A mismatch stops the check. Correct the row or summary against the pinned sources. Keep upstream upgrades separate.

```powershell
@'
from collections import Counter
from hashlib import sha256
from pathlib import Path
from urllib.request import urlopen
import re

root = Path("brain/Plans")
pin = "02566453880e06bec97f5b8160fa6fe1e98397ca"
hashes = {
    "raylib": "7cb38915fa10786af6284abb68d56f1508bf3da2e74d93b9874950981c1fbab9",
    "raymath": "553b0709a3256c33fe3508035b8e9dac77546bea6a2afdca1ec3dc0fd68f4a79",
    "config": "a62309ef60de0d2756c7f224fda49f7315988d3f22a8395d1d923741b091ddf0",
    "rcamera": "d5b02c7d2a523f88c7f4248047be5292a085c9e47a71b460c43575e218f96293",
    "rlgl": "424d6d7ac018d94cc137b2b489b004aa6ac20045955ebef1c9d2ccfd3ee9bc8e",
}

def source(name):
    with urlopen(f"https://raw.githubusercontent.com/raysan5/raylib/{pin}/src/{name}.h", timeout=30) as response:
        data = response.read()
    if sha256(data).hexdigest() != hashes[name]:
        raise SystemExit(f"Unexpected reference file: {name}")
    return data.decode()

def require(condition, message):
    if not condition:
        raise SystemExit(message)

def page(name):
    return (root / "Parity" / (name + ".md")).read_text(encoding="utf-8")

def table(text):
    return [[cell.strip() for cell in line[1:-1].split("|")]
            for line in text.splitlines() if line.startswith("| ") and line.endswith(" |")]

reuse = page("Jai")
strategies = ["Compare", "Adapt", "Own"]
reuse_counts = Counter()
overview = table(reuse.split("## First decisions")[0])

def check_totals(label, found):
    expected = [sum(found.values())] + [found[key] for key in strategies]
    require([r[1:] for r in overview if r[0] == label] == [list(map(str, expected))], label + " reuse totals")

def check_reuse(area, expected):
    heading = "\n## " + area + "\n"
    require(reuse.count(heading) == 1, area + " reuse section")
    section = reuse.split(heading)[1].split("\n## ")[0]
    rows = table(section)
    require(rows and rows[0][:4] == ["Reference range", "Count", "Start", "Lead"], area + " reuse table")
    cursor = 0
    found = Counter()
    for label, number, strategy, lead, comparison in rows[2:]:
        amount = int(number)
        names = expected[cursor:cursor + amount]
        require(amount > 0 and len(names) == amount, label + " range length")
        ends = [names[0]] if amount == 1 else [names[0], names[-1]]
        title = " \u2192 ".join(chr(96) + name + chr(96) for name in ends)
        require(label.startswith(f"[{title}]({area}.md#"), area + " range starting at " + names[0])
        require(strategy in strategies and "](Jai-sources.md#" in lead and comparison, label + " incomplete comparison")
        cursor += amount
        found[strategy] += amount
    require(cursor == len(expected), area + " incomplete reuse audit")
    check_totals(f"[{area}](#{area.lower()})", found)
    reuse_counts.update(found)

def argument_end(text, start):
    depth = 0
    for index in range(start, len(text)):
        depth += (text[index] in "([{") - (text[index] in ")]}")
        if depth == 0:
            return index
    raise SystemExit("Unclosed parameters in " + text[:80])

def arguments(text):
    parts, depth = [""], 0
    for letter in text:
        depth += (letter in "([{") - (letter in ")]}")
        if letter == "," and depth == 0:
            parts.append("")
        else:
            parts[-1] += letter
    return [part.strip() for part in parts if part.strip()]

def public_declarations(path):
    text = re.sub(r"(?<=:: )(?:no_)?inline (?=\()", "", path.read_text(encoding="utf-8"))
    for part in re.split(r"^(?=#scope_)", text, flags=re.M):
        if part.startswith(("#scope_file", "#scope_module")):
            continue
        for found in re.finditer(r"^(\w+|operator \S+) *(?:::|:=|:(?= ))\s*", part, re.M):
            if part[found.end()] == "(":
                end = argument_end(part, found.end()) + 1
                end += len(re.match(r"[^\n{;]*", part[end:])[0])
            else:
                end = re.compile(r"[{;]").search(part, found.end()).start()
                if part[end] == "{":
                    end = argument_end(part, end) + 1
            text = re.sub(r"\s+", " ", part[found.start():end]).strip()
            yield found[1], text.removesuffix(" #modify"), part[found.end()] == "("

def public_module(folder):
    entry = folder / "module.jai"
    files = [entry] + [folder / file for file in re.findall(r'^#load "([^"]+)"', entry.read_text(encoding="utf-8"), re.M)]
    return [declaration for file in files for declaration in public_declarations(file)]

def parameters_of(signature):
    start = signature.index("(")
    parts = [part.partition(":") for part in arguments(signature[start + 1:argument_end(signature, start)])]
    return ["*" * kind.strip().startswith("*") + name.strip() for name, _, kind in parts]

def renamed(name, text):
    return name + text[text.index(" :: "):]

folder = Path("modules/mrknlib")
module, aliases, signatures, others, from_jai = {}, {}, [], {}, set()
for name, text, is_call in public_module(folder):
    target = re.fullmatch(r"\w+ :: ([A-Za-z_][\w.]*)", text)
    if is_call:
        module.setdefault(name, []).append(parameters_of(text))
        signatures.append(text)
    elif target:
        aliases[name] = target[1]
    else:
        others[name] = text
for name, target in aliases.items():
    owner, _, original = target.rpartition(".")
    source_of_target = folder / owner / "module.jai"
    if target in module:
        module[name] = module[target]
        signatures += [renamed(name, text) for text in signatures if text.startswith(target + " :: ")]
    elif owner and source_of_target.exists():
        for found, text, is_call in public_module(folder / owner):
            if found == original and is_call:
                signatures.append(text)
            elif found == original:
                others[name] = text
    elif target in others:
        others[name] = name + " :: " + target
    else:
        from_jai.add(name)
for name in ("effects", "sdl_events"):
    signatures += [text for _, text, is_call in public_module(folder / name) if is_call]

def check_call(label, cell, forms, place):
    for found in re.finditer(r"(?<![\w.])(\w+)\(", cell):
        name = found[1]
        if aliases.get(name, "").startswith("Math."):
            continue
        given = arguments(cell[found.end():argument_end(cell, found.end() - 1)])
        given = [part.lstrip(".") for part in given]
        plain = all(re.fullmatch(r"\*?\w+( = .*)?", part) for part in given)
        fits = [[wanted.lstrip("*") + part[part.index(" = "):] if " = " in part else wanted for wanted, part in zip(form, given)]
                for form in forms.get(name, []) if len(form) >= len(given)]
        require(any(not plain or form == given for form in fits), f"{label} has no {place} {cell}")

lib, math, config, rcamera, rlgl = map(source, hashes)
tick = chr(96)
calls = (folder / "calls.md").read_text(encoding="utf-8")
listed, covers = [], {}
for first, *_, last in (row for row in table(calls) if len(row) == 3):
    spans = re.findall(tick + r"((?:\w+|operator \S+) :: [^" + tick + "]+)" + tick, first)
    linked = re.fullmatch(r"\[" + tick + r"(\w+)" + tick + r"\]\([\w/.]+\)", first)
    listed += spans
    if spans or linked:
        for name in re.findall(tick + r"(\w+)" + tick, last):
            require(re.search(r"\b" + name + r"\b", lib + math + config + rcamera + rlgl), "raylib has no " + name)
            beside = covers.setdefault(name, {})
            for span in spans:
                if " :: (" in span:
                    beside.setdefault(span.split(" :: ")[0], []).append(parameters_of(span))
declared = set(signatures) | set(others.values()) | {f"{name} :: {aliases[name]}" for name in from_jai}
for text in listed:
    require(text in declared or text.split(" :: ")[0] in from_jai, "The module does not declare " + text)
require(len(listed) == len(set(listed)), f"calls.md shows twice {[text for text, count in Counter(listed).items() if count > 1]}")
for text in signatures:
    require(text in listed, "calls.md does not show " + text)
for name in [*others, *aliases]:
    require(tick + name + tick in calls or any(text.startswith(name + " :: ") for text in listed), "calls.md does not name " + name)
print("Calls", len(signatures), "signatures", len(others), "types and constants", len(from_jai), "names from Jai")

states = "Both Vulkan Jai Later".split()
releases = Counter()
total = Counter()
summary = table((root / "Parity.md").read_text(encoding="utf-8"))
for header, prefix, areas, counts in [
    (lib, "RLAPI", "Core Shapes Textures Text Models Audio", [221, 75, 125, 59, 73, 66]),
    (math, "RMAPI", "Math", [146])
]:
    names = re.findall(r"^" + prefix + r"\s+.+?\b(\w+)\s*\(", header, re.M)
    require(len(names) == len(set(names)) == sum(counts), "Check upstream declarations")
    offset = 0
    subtotal = Counter()
    for area, count in zip(areas.split(), counts):
        rows = [r for r in table(page(area)) if len(r) == 5 and r[0].startswith(chr(96))]
        actual = [r[0].strip(chr(96)) for r in rows]
        expected = names[offset:offset+count]
        require(actual == expected, f"{area} order or membership: {Counter(actual)-Counter(expected)} extra, {Counter(expected)-Counter(actual)} missing")
        check_reuse(area, expected)
        offset += count
        for name, call, status, release, note in rows:
            require(status in states and re.fullmatch("R[2-8]", release), name)
            require(note if status == "Later" else call, name + " needs a call or a note")
            if status in ("Both", "Vulkan"):
                check_call(name, call, module, "public form")
                require(name.strip(tick) in covers, "calls.md does not name " + name)
                check_call(name, call, covers[name.strip(tick)], "row in calls.md with")
            require(status == "Later" or name in calls, "calls.md does not name " + name)
            releases[release] += 1
        found = Counter(r[2] for r in rows)
        numbers = [count] + [found[s] for s in states]
        print(area, *numbers)
        require([r[1:] for r in summary if r[0].endswith(f"(Parity/{area}.md)")] == [list(map(str, numbers))], area + " totals")
        subtotal.update(found)
    total.update(subtotal)
    print(prefix, subtotal)
    label, result = ("raylib.h", subtotal) if prefix == "RLAPI" else ("Combined", total)
    values = [sum(result.values())] + [result[s] for s in states]
    require([r[1:] for r in summary if r[0] == f"**{label}**"] == [[f"**{v}**" for v in values]], label + " totals")
check_totals("**Total**", reuse_counts)
print("Jai audit", reuse_counts)
print("Targets", sorted(releases.items()))
require([(r[0].lstrip("[").split("]")[0], int(r[1])) for r in summary if len(r) == 3 and r[1].isdigit()] == sorted(releases.items()), "Release totals")

interface = (root / "API-2D.md").read_text(encoding="utf-8")
for signature in re.findall(r"^(\w+ :: \(.*);$", interface, re.M):
    require(signature in signatures, "The module does not declare " + signature)

support = page("Support")
cells = table(support)
formats = re.findall(r"#define SUPPORT_FILEFORMAT_(\w+)\s+(\d)", config)
colors = re.findall(r"^#define (\w+)\s+CLITERAL\(Color\)\{([^}]+)\}", lib, re.M)
require([(r[0].strip(chr(96)), r[1]) for r in cells if r[1] in ("On", "Off")] ==
        [(n, ["Off","On"][int(flag)]) for n,flag in formats], "Formats or defaults")
require([(r[0].strip(chr(96)), r[1]) for r in cells if len(r) == 4 and "," in r[1] and r[3] == "R2"] ==
        [(n, ", ".join(x.strip() for x in v.split(","))) for n,v in colors], "Palette")
constants = re.findall(r"^static constexpr (\w+) (\w+) = \{([^}]+)\}", math, re.M)
require([(r[0].strip(chr(96)), r[1].strip(chr(96)), r[2]) for r in cells if len(r) == 5 and "," in r[2]] ==
        [(name, kind, ", ".join(x.strip() for x in v.split(","))) for kind,name,v in constants], "Math constants")
types = re.findall(r"^(?:}|typedef (?:\w+|struct \w+) \*?)\s*(\w+);", lib, re.M)
types += re.findall(r"typedef [^\n]*?\(\*(\w+)\)", lib)
types += re.findall(r"^} (\w+);", math, re.M)
for name in set(types):
    require(chr(96) + name + chr(96) in support, "Missing type " + name)
for body, name in re.findall(r"typedef enum\s*\{(.*?)\}\s*(\w+);", lib, re.S):
    members = [v for v in re.sub(r"//[^\n]*", "", body).split(",") if v.strip()]
    require([r[1] for r in cells if r[0].startswith("[" + chr(96) + name + chr(96) + "]")] == [str(len(members))], name)
print("Inventory matches the pinned sources, the module and the summary.")
'@ | py -3 -
if ($LASTEXITCODE) { throw 'Parity inventory check failed' }
```

In a disposable copy, delete one `DrawRectangle` row and duplicate its neighbor. The count stays constant. The Shapes membership check must reject both changes. Restore the original and rerun.

In the copy, change one parameter name in the row of `DrawCircle`, then the name of the call. The audit must name the row both times. Restore the row and rerun. Drop the `*` in the row of `GenMeshTangents`. The audit must reject that too.

In the copy, test the page with every call. Remove a row, repeat one, change a default, swap the raylib names of two forms of `draw_line`, and add a public call to a source file. Do one at a time. The audit must fail and name the call or the raylib function. Restore the files and rerun.

In the copy, change the first name of a [Jai comparison range](Jai.md#core) to the preceding function without changing its count. The audit must reject the overlapping range. Restore the name and rerun.

Compare the opening paragraph with the totals. Check the [source evidence](Jai-sources.md) manually before relying on a module. The script verifies range boundaries and totals. It cannot prove Jai availability. Review the [supporting contracts](Support.md) separately for states, releases, options, aliases and fixture evidence. The check above compares names, totals, type presence, enum sizes, math constant components, palette bytes and format defaults. It cannot determine whether two calls behave alike or on which renderer a call works. It does not check what the page with every call says about errors and ownership. Read the code of a call before you change its row. Follow the [evidence rules](../Parity.md#record-a-result) before linking a review in a row.
