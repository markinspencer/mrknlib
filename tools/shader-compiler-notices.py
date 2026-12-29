import json
import re
import subprocess
import sys
from collections import defaultdict
from pathlib import Path

HEADING = "Copyright notices in the source files"
PARTS = ("glslang", "spirv-tools", "spirv-headers")
BINARIES = (".obj", ".lib", ".dll")
COPYRIGHT = re.compile(r"copyright\b.*\d{4}|SPDX-FileCopyrightText", re.IGNORECASE)
UNFINISHED = re.compile(r"(,|All|All rights)$")
LICENSE_START = re.compile(r"All rights reserved|Redistribution and use|Permission is hereby|NVIDIA Corporation\(|License: |SPDX-License")
SHORT_NAMES = {
    "Apache License, Version 2.0": re.compile(r"Apache License, Version 2\.0|License-Identifier: Apache-2\.0"),
    "MIT License": re.compile(r"License(-Identifier)?: MIT\b"),
    "GNU General Public License, version 3 or later, with the Bison exception 2.2": re.compile(r"Bison (implementation|interface) for Yacc"),
}


def compiled_files(build, target):
    ninja = ["ninja", "-C", build, "-t"]
    inputs = subprocess.check_output([*ninja, "inputs", target], text=True).splitlines()
    includes = [line.strip() for line in subprocess.check_output([*ninja, "deps"], text=True).splitlines() if line.startswith("    ")]
    files = {(build / name).resolve() for name in (*inputs, *includes)}
    return sorted(path for path in files if path.is_relative_to(build) and path.is_file() and path.suffix not in BINARIES)


def comments(path):
    text = path.read_text(encoding="utf-8", errors="replace")
    if path.suffix == ".json":
        return ["\n".join(json.loads(text).get("copyright", []))]
    return re.findall(r"/\*.*?\*/|<!--.*?-->|(?:^[ \t]*//[^\n]*\n)+", text, re.DOTALL | re.MULTILINE)


def notice(comment):
    lines = [re.sub(r"^\s*([/\\]?\*+/?|//+|<!--)?\s?|\s*(\*/|-->|\\)?\s*$", "", line) for line in comment.splitlines()]
    holders, terms = [], []
    for line in lines:
        if holders and not terms and UNFINISHED.search(holders[-1]):
            holders[-1] += " " + line.strip()
        elif COPYRIGHT.search(line):
            holders.append(" ".join(line.split()))
        elif terms or LICENSE_START.search(line):
            terms.append(line)
    text = "\n".join(terms).strip()
    short = next((name for name, pattern in SHORT_NAMES.items() if pattern.search(comment)), None)
    return holders, short or text


def notices(build, target):
    projects = defaultdict(lambda: defaultdict(set))
    texts = {}
    for path in compiled_files(build, target):
        project = next((name for name in path.relative_to(build).parts if name in PARTS), build.name)
        for holders, terms in map(notice, comments(path)):
            words = " ".join(terms.split())
            texts.setdefault(words, terms)
            projects[project][words].update(holders)
    for project, licenses in projects.items():
        for words, holders in licenses.items():
            if holders:
                yield "\n".join([project, "", *sorted(holders), "", texts[words]])


if __name__ == "__main__":
    build, target, license_file = Path(sys.argv[1]).resolve(), sys.argv[2], Path(sys.argv[3])
    kept = license_file.read_text(encoding="utf-8").partition(HEADING)[0]
    rule = "\n\n" + "-" * 80 + "\n"
    license_file.write_text(kept + HEADING + "\n" + "=" * 80 + "\n\n" + rule.join(notices(build, target)) + "\n", encoding="utf-8")
