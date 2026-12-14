#!/usr/bin/env python3
"""Zip addon folders into dist/, one zip per addon.

    python3 tools/package.py                          # every addon
    python3 tools/package.py Esky GuildNigerianPrinceScamLotto
    python3 tools/package.py "Esky, GuildNigerianPrinceScamLotto"
    python3 tools/package.py --from-tag v2026.12.15   # v + date: every addon
    python3 tools/package.py --from-tag esky-1.1.1    # just Esky, and it must be 1.1.1

An addon is any top-level folder holding a <Folder>.toc or <Folder>_Forever.toc.
Names are matched without caring about case. Each zip is named
<Folder>-<Version>.zip (version from the TOC) and holds the folder itself at
the root, so players can unzip it straight into Interface/AddOns. It stops
with an error if an addon's TOCs disagree on the version, because that
release would be a lie.

It also writes dist/NOTES.md (a list of what was packed, for the release
text) and dist/TAG (a suggested tag name).
"""
import argparse
import datetime as dt
import re
import sys
import zipfile
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
DIST = ROOT / "dist"
SKIP = {".git", ".github", "dist", "tools"}


def toc_field(toc, field):
    for line in toc.read_text(encoding="utf-8-sig").splitlines():
        m = re.match(rf"##\s*{field}:\s*(.*)$", line)
        if m:
            return m.group(1).strip()
    return None


def all_addons():
    out = {}
    for folder in sorted(p for p in ROOT.iterdir() if p.is_dir() and p.name not in SKIP):
        tocs = [t for t in (folder / f"{folder.name}.toc", folder / f"{folder.name}_Forever.toc") if t.exists()]
        if tocs:
            out[folder.name] = (folder, tocs)
    return out


def version_of(name, tocs):
    versions = {toc_field(t, "Version") for t in tocs}
    if len(versions) != 1 or None in versions:
        sys.exit(f"{name}: TOC versions don't match or are missing: {versions}")
    return versions.pop()


def pick(addons, wanted):
    """Turn names (any case, comma or space separated) into folder names."""
    by_lower = {n.lower(): n for n in addons}
    names = [w for item in wanted for w in re.split(r"[,\s]+", item) if w]
    if not names:
        return list(addons)
    out, bad = [], []
    for n in names:
        real = by_lower.get(n.lower())
        (out if real else bad).append(real or n)
    if bad:
        sys.exit(f"Unknown addon(s): {', '.join(bad)}\nKnown: {', '.join(addons)}")
    return list(dict.fromkeys(out))


def from_tag(addons, tag):
    """v<anything> = all addons. <Addon>-<version> = that addon, version checked."""
    if re.match(r"^v\d", tag):
        return list(addons), None
    m = re.match(r"^(.+)-v?(\d[\w.]*)$", tag)
    if not m:
        sys.exit(f"Don't know what to pack for tag {tag!r}. Use v<date> for everything "
                 f"or <Addon>-<version>, e.g. esky-1.1.1.")
    names = pick(addons, [m.group(1)])
    return names, m.group(2)


def main():
    ap = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    ap.add_argument("addons", nargs="*", help="addon folder names (default: all)")
    ap.add_argument("--from-tag", metavar="TAG", help="pick addons from a release tag name")
    args = ap.parse_args()

    addons = all_addons()
    if not addons:
        sys.exit("no addons found")
    want_version = None
    if args.from_tag:
        names, want_version = from_tag(addons, args.from_tag)
    else:
        names = pick(addons, args.addons)

    DIST.mkdir(exist_ok=True)
    for old in DIST.glob("*.zip"):
        old.unlink()
    packed = []
    for name in names:
        folder, tocs = addons[name]
        version = version_of(name, tocs)
        if want_version and version != want_version:
            sys.exit(f"Tag says {name} {want_version} but its TOC says {version}. "
                     f"Bump the TOC or fix the tag.")
        out = DIST / f"{name}-{version}.zip"
        with zipfile.ZipFile(out, "w", zipfile.ZIP_DEFLATED) as z:
            for f in sorted(folder.rglob("*")):
                if f.is_file() and not f.name.startswith("."):
                    z.write(f, f.relative_to(ROOT).as_posix())
        title = re.sub(r"\|c[0-9a-fA-F]{8}|\|r", "", toc_field(tocs[0], "Title") or name)
        packed.append((name, title, version))
        print(f"packed {out.name}")

    lines = ["Addons in this release:", ""]
    lines += [f"- **{t}** {v} (`{n}-{v}.zip`)" for n, t, v in packed]
    lines += ["", "Unzip into `World of Warcraft/_retail_/Interface/AddOns` "
              "(or your WoW Forever AddOns folder) and /reload."]
    (DIST / "NOTES.md").write_text("\n".join(lines) + "\n", encoding="utf-8")

    if len(packed) == 1:
        tag = f"{packed[0][0]}-{packed[0][2]}"
    elif len(packed) == len(addons):
        tag = dt.datetime.now(dt.timezone.utc).strftime("v%Y.%m.%d")
    else:
        tag = dt.datetime.now(dt.timezone.utc).strftime("release-%Y.%m.%d-%H%M")
    (DIST / "TAG").write_text(tag + "\n", encoding="utf-8")


if __name__ == "__main__":
    main()
