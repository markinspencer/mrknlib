# Check the parity inventory

Run this PowerShell block from the repository root with Python 3.12 or newer and access to GitHub. It reads the three pinned headers in memory. It does not build the library or write files.

It checks three things. Every function of the headers has one row, in order. The totals match the rows. Every call that a row marks `Both` or `Vulkan`, and every signature in the [2D interface](../API-2D.md), is public in the module with these parameters.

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

def public_module():
    folder = Path("modules/mrknlib")
    forms, aliases, signatures = {}, {}, set()
    for file in re.findall(r'^#load "([^"]+)"', (folder / "module.jai").read_text(encoding="utf-8"), re.M):
        text = (folder / file).read_text(encoding="utf-8")
        for part in re.split(r"^(?=#scope_)", text, flags=re.M):
            if part.startswith(("#scope_file", "#scope_module")):
                continue
            for found in re.finditer(r"^(\w+) :: (?:([\w.]+);|(?=\())", part, re.M):
                if found[2]:
                    aliases[found[1]] = found[2]
                    continue
                end = argument_end(part, found.end())
                parameters = arguments(part[found.end() + 1:end])
                forms.setdefault(found[1], []).append([p.split(":")[0].strip() for p in parameters])
                declaration = part[found.start():end + 1] + re.match(r"[^\n]*", part[end + 1:])[0].split("{")[0]
                signatures.add(re.sub(r"\s+", " ", declaration).strip())
    for name, target in aliases.items():
        if target in forms:
            forms[name] = forms[target]
    return forms, aliases, signatures

module, aliases, signatures = public_module()

def check_call(label, cell):
    for found in re.finditer(r"(?<![\w.])(\w+)\(", cell):
        name = found[1]
        if aliases.get(name, "").startswith("Math."):
            continue
        given = arguments(cell[found.end():argument_end(cell, found.end() - 1)])
        given = [part.split(" = ")[0].lstrip("*.") for part in given]
        fits = [form for form in module.get(name, []) if len(form) >= len(given)]
        plain = all(re.fullmatch(r"\w+", part) for part in given)
        require(any(not plain or form[:len(given)] == given for form in fits), f"{label} has no public form {cell}")

lib, math, config = map(source, hashes)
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
                check_call(name, call)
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

In the copy, change one parameter name in the row of `DrawCircle`, then the name of the call. The audit must name the row both times. Restore the row and rerun.

In the copy, change the first name of a [Jai comparison range](Jai.md#core) to the preceding function without changing its count. The audit must reject the overlapping range. Restore the name and rerun.

Compare the opening paragraph with the totals. Check the [source evidence](Jai-sources.md) manually before relying on a module. The script verifies range boundaries and totals. It cannot prove Jai availability. Review the [supporting contracts](Support.md) separately for states, releases, options, aliases and fixture evidence. The check above compares names, totals, type presence, enum sizes, math constant components, palette bytes and format defaults. It cannot determine whether two calls behave alike or on which renderer a call works. Follow the [evidence rules](../Parity.md#record-a-result) before linking a review in a row.
