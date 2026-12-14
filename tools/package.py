#!/usr/bin/env python3
"""Zip every addon folder into dist/, one zip per addon.

Run from anywhere:  python3 tools/package.py

An addon is any top-level folder holding a <Folder>.toc or <Folder>_Forever.toc.
Each zip is named <Folder>-<Version>.zip (version from the TOC) and holds the
folder itself at the root, so players can unzip it straight into
Interface/AddOns. It stops with an error if an addon's TOCs disagree on the
version, because that release would be a lie.
"""
import re
import sys
import zipfile
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
DIST = ROOT / "dist"
SKIP = {".git", ".github", "dist", "tools"}


def toc_version(toc):
    for line in toc.read_text(encoding="utf-8-sig").splitlines():
        m = re.match(r"##\s*Version:\s*(\S+)", line)
        if m:
            return m.group(1)
    return None


def addons():
    for folder in sorted(p for p in ROOT.iterdir() if p.is_dir() and p.name not in SKIP):
        tocs = [t for t in (folder / f"{folder.name}.toc", folder / f"{folder.name}_Forever.toc") if t.exists()]
        if tocs:
            yield folder, tocs


def main():
    DIST.mkdir(exist_ok=True)
    made = []
    for folder, tocs in addons():
        versions = {toc_version(t) for t in tocs}
        if len(versions) != 1 or None in versions:
            sys.exit(f"{folder.name}: TOC versions don't match or are missing: {versions}")
        version = versions.pop()
        out = DIST / f"{folder.name}-{version}.zip"
        with zipfile.ZipFile(out, "w", zipfile.ZIP_DEFLATED) as z:
            for f in sorted(folder.rglob("*")):
                if f.is_file() and not f.name.startswith("."):
                    z.write(f, f.relative_to(ROOT).as_posix())
        made.append(out.name)
        print(f"packed {out.name}")
    if not made:
        sys.exit("no addons found")


if __name__ == "__main__":
    main()
