#!/usr/bin/env python3
"""Upload the zips in dist/ to CurseForge.

Run by .github/workflows/release.yml on v* tags, after tools/package.py:

    python3 tools/curseforge_upload.py --tag v2026.12.15
    python3 tools/curseforge_upload.py --tag v2026.12.15 --dry-run   # print, don't upload

Needs the CF_API_KEY environment variable (a CurseForge API token from
https://legacy.curseforge.com/account/api-tokens, stored as a repo secret).

Which addons go up:
  * only those with a project id in curseforge/project-ids.json
    ({"FolderName": 123456, ...}); the rest are skipped with a note
  * never anything in NEVER_UPLOAD (the guild lotto)
  * not an addon whose TOC version is the same as at the previous v* tag
    AND which already had a project id at that tag (so that release uploaded
    it); --all uploads them anyway. An addon whose id is new since the last
    tag (e.g. the very first CurseForge release) is always uploaded.

Game versions come from each addon's TOCs: ## Interface 120107 becomes
CurseForge's "12.1.7", and the _Forever.toc's 16001 becomes "1.60.1"
(WoW Forever). Forever-only addons (one TOC at 16001, like Ultimate Mage and
Ultimate Shaman) are uploaded for Forever only.

The changelog for each file is the "## <version>" section of the addon's
CHANGELOG.md (written by the publishing script), or failing that the commit
subjects that touched the addon's folder since the previous v* tag.

Standard library only. A missing key or ids file skips the uploads with a
warning instead of failing the release; an upload CurseForge rejects fails
the job (after trying the others).
"""
import argparse
import json
import os
import re
import subprocess
import sys
import urllib.error
import urllib.request
import uuid
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
DIST = ROOT / "dist"
IDS_FILE = ROOT / "curseforge" / "project-ids.json"
API = "https://wow.curseforge.com/api"
NEVER_UPLOAD = {"GuildNigerianPrinceScamLotto"}
FOREVER_INTERFACE = re.compile(r"^16\d{3}$")


def warn(msg):
    print(f"::warning::{msg}")


def note(msg):
    print(f"::notice::{msg}")


def git(*args):
    r = subprocess.run(["git", *args], cwd=ROOT, text=True, capture_output=True)
    return r.stdout.strip() if r.returncode == 0 else ""


# ----- TOCs and versions ------------------------------------------------------

def toc_field(text, field):
    m = re.search(rf"(?m)^##\s*{field}:\s*(.*?)\s*$", text)
    return m.group(1) if m else None


def tocs_of(folder):
    return [t for t in (folder / f"{folder.name}.toc", folder / f"{folder.name}_Forever.toc") if t.exists()]


def interface_to_name(iface):
    """120107 -> 12.1.7, 16001 -> 1.60.1, 11507 -> 1.15.7."""
    n = int(iface)
    return f"{n // 10000}.{n // 100 % 100}.{n % 100}"


def wanted_versions(folder):
    """[(name, flavour)] from every TOC's ## Interface line (comma lists allowed)."""
    out = []
    for toc in tocs_of(folder):
        iface = toc_field(toc.read_text(encoding="utf-8-sig"), "Interface") or ""
        for i in re.findall(r"\d+", iface):
            flavour = "forever" if FOREVER_INTERFACE.match(i) else "retail"
            out.append((interface_to_name(i), flavour))
    return list(dict.fromkeys(out))


def prev_v_tag(tag):
    return git("describe", "--tags", "--abbrev=0", "--match", "v[0-9]*", f"{tag}^") or None


def parse_ids(data, loud=True):
    """project-ids.json -> {folder.lower(): (project_id, name_on_curseforge or None)}.

    Each entry may be a number ("Esky": 1876476), a numeric string, or an
    object ("LootCount": {"id": 1876461, "curseforge_name": "Loot Tally"}).
    Keys starting with "_" are comments. 0/null/"" mean "not on CurseForge".
    A malformed entry is reported and skipped, never a crash.
    """
    out = {}
    if not isinstance(data, dict):
        if loud:
            warn(f"{IDS_FILE.name} should be a JSON object of folder name -> project id; ignoring it.")
        return out
    for key, val in data.items():
        if key.startswith("_"):
            continue
        name = None
        if isinstance(val, dict):
            name = val.get("curseforge_name") or val.get("name")
            val = val.get("id", val.get("project_id", val.get("projectId")))
        if val in (None, "", 0, "0"):
            continue
        try:
            pid = int(val)
        except (TypeError, ValueError):
            if loud:
                warn(f"{IDS_FILE.name}: {key!r} has project id {val!r}, which isn't a number; skipped.")
            continue
        out[key.lower()] = (pid, name if isinstance(name, str) and name.strip() else None)
    return out


def ids_at(ref):
    text = git("show", f"{ref}:curseforge/project-ids.json")
    try:
        return parse_ids(json.loads(text), loud=False) if text else {}
    except json.JSONDecodeError:
        return {}


def ids_broken_at(ref):
    """True if the tag had a project-ids.json that wasn't valid JSON (so nothing went up then)."""
    text = git("show", f"{ref}:curseforge/project-ids.json")
    if not text:
        return False
    try:
        json.loads(text)
        return False
    except json.JSONDecodeError:
        return True


def version_at(ref, folder):
    toc = tocs_of(folder)[0]
    text = git("show", f"{ref}:{folder.name}/{toc.name}")
    return toc_field(text, "Version") if text else None


def changelog_section(folder, version):
    """The '## <version>' section of <Addon>/CHANGELOG.md, if there is one."""
    f = folder / "CHANGELOG.md"
    if not f.exists():
        return None
    text = f.read_text(encoding="utf-8")
    m = re.search(rf"(?ms)^##\s*v?{re.escape(version)}\b.*?(?=^##\s|\Z)", text)
    return m.group(0).strip() if m else None


def changelog(folder, version, tag, prev, first=False):
    own = changelog_section(folder, version)
    if own:
        return own
    if first:
        return f"## {version}\n\n- First release on CurseForge."
    rng = f"{prev}..{tag}" if prev else tag
    subjects = git("log", "--no-merges", "--format=%s", rng, "--", folder.name).splitlines()
    lines = [f"## {version}", ""]
    if subjects:
        lines += [f"- {s}" for s in subjects[:30]]
    else:
        lines.append("- Maintenance release.")
    if prev:
        lines += ["", f"_Changes since {prev}._"]
    return "\n".join(lines)


# ----- CurseForge API -------------------------------------------------------------

def request(method, path, key, body=None, headers=None):
    req = urllib.request.Request(API + path, data=body, method=method)
    req.add_header("X-Api-Token", key)
    req.add_header("User-Agent", "wow-addons-release/1.0")
    for k, v in (headers or {}).items():
        req.add_header(k, v)
    with urllib.request.urlopen(req, timeout=120) as r:
        return json.loads(r.read().decode("utf-8") or "null")


def version_table(key):
    versions = request("GET", "/game/versions", key)
    try:
        types = {t["id"]: (t.get("slug") or t.get("name") or "").lower()
                 for t in request("GET", "/game/version-types", key)}
    except Exception:  # not essential, only used to break ties
        types = {}
    return versions, types


def resolve_ids(wanted, versions, types):
    ids, missing = [], []
    for name, flavour in wanted:
        hits = [v for v in versions if v.get("name") == name]
        if len(hits) > 1 and types:
            def fits(v):
                slug = types.get(v.get("gameVersionTypeID"), "")
                if flavour == "forever":
                    return "forever" in slug
                return not any(w in slug for w in ("classic", "forever", "tbc", "wrath", "cata", "mop", "bcc"))
            hits = [v for v in hits if fits(v)] or hits
        if hits:
            ids.append(hits[0]["id"])
        else:
            missing.append(name)
    return list(dict.fromkeys(ids)), missing


def upload(key, project, zip_path, metadata):
    boundary = uuid.uuid4().hex
    parts = [
        f"--{boundary}\r\nContent-Disposition: form-data; name=\"metadata\"\r\n"
        f"Content-Type: application/json\r\n\r\n".encode() + json.dumps(metadata).encode() + b"\r\n",
        f"--{boundary}\r\nContent-Disposition: form-data; name=\"file\"; filename=\"{zip_path.name}\"\r\n"
        f"Content-Type: application/zip\r\n\r\n".encode() + zip_path.read_bytes() + b"\r\n",
        f"--{boundary}--\r\n".encode(),
    ]
    return request("POST", f"/projects/{project}/upload-file", key, b"".join(parts),
                   {"Content-Type": f"multipart/form-data; boundary={boundary}"})


# ----- main -----------------------------------------------------------------------

def main():
    ap = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    ap.add_argument("--tag", required=True, help="the release tag or commit (for changelogs and the previous-tag check)")
    ap.add_argument("--all", action="store_true", help="upload even addons whose version didn't change")
    ap.add_argument("--dry-run", action="store_true", help="print what would be uploaded, upload nothing")
    args = ap.parse_args()

    key = os.environ.get("CF_API_KEY", "").strip()
    if not key and not args.dry_run:
        warn("CF_API_KEY secret isn't set: skipping CurseForge uploads.")
        return 0
    if not IDS_FILE.exists():
        warn(f"{IDS_FILE.relative_to(ROOT)} not found: skipping CurseForge uploads.")
        return 0
    try:
        ids = parse_ids(json.loads(IDS_FILE.read_text(encoding="utf-8-sig")))
    except json.JSONDecodeError as e:
        print(f"::error::{IDS_FILE.relative_to(ROOT)} isn't valid JSON: {e}. Nothing uploaded.")
        return 1

    zips = sorted(DIST.glob("*.zip"))
    if not zips:
        print("::error::No zips in dist/. Run tools/package.py first.")
        return 1

    prev = prev_v_tag(args.tag)
    # A v-tag whose ids file was broken uploaded nothing, so it's no yardstick
    # for "already on CurseForge": compare with the last tag that could upload.
    while prev and ids_broken_at(prev):
        note(f"{prev}: its {IDS_FILE.name} wasn't valid JSON, so nothing was uploaded then; looking further back.")
        prev = prev_v_tag(prev)
    prev_ids = ids_at(prev) if prev else {}
    print(f"Release {args.tag}, previous v-tag: {prev or 'none'}")

    jobs = []
    for z in zips:
        name, _, version = z.stem.rpartition("-")
        folder = ROOT / name
        if name in NEVER_UPLOAD:
            note(f"{name}: never uploaded to CurseForge, skipped.")
            continue
        project, cf_name = ids.get(name.lower(), (None, None))
        if not project:
            note(f"{name}: no project id in {IDS_FILE.name}, skipped.")
            continue
        if (prev and not args.all and name.lower() in prev_ids
                and version_at(prev, folder) == version):
            note(f"{name} {version}: same version as {prev}, already on CurseForge, skipped.")
            continue
        title = re.sub(r"\|c[0-9a-fA-F]{8}|\|r", "", toc_field(tocs_of(folder)[0].read_text(encoding="utf-8-sig"), "Title") or name)
        release = "alpha" if "alpha" in version else "beta" if re.search(r"beta|rc", version) else "release"
        title = cf_name or title
        jobs.append((name, project, z, wanted_versions(folder), {
            "displayName": f"{title} {version}",
            "releaseType": release,
            "changelog": changelog(folder, version, args.tag, prev, first=name.lower() not in prev_ids),
            "changelogType": "markdown",
        }))

    if not jobs:
        print("Nothing to upload.")
        return 0

    versions, types = ([], {}) if (args.dry_run and not key) else version_table(key)
    failed = 0
    for name, project, z, wanted, meta in jobs:
        if versions:
            gv, missing = resolve_ids(wanted, versions, types)
            if missing:
                warn(f"{name}: CurseForge has no game version {', '.join(missing)} yet.")
            if not gv:
                print(f"::error::{name}: none of its game versions ({wanted}) exist on CurseForge; not uploaded.")
                failed += 1
                continue
            meta["gameVersions"] = gv
        print(f"\n{name} -> project {project}: {z.name}, game versions {[w for w, _ in wanted]}, {meta['releaseType']}")
        print("  " + meta["changelog"].replace("\n", "\n  "))
        if args.dry_run:
            continue
        try:
            res = upload(key, project, z, meta)
            print(f"  uploaded, CurseForge file id {res.get('id') if isinstance(res, dict) else res}")
        except urllib.error.HTTPError as e:
            print(f"::error::{name}: CurseForge said {e.code}: {e.read().decode('utf-8', 'replace')[:500]}")
            failed += 1
        except urllib.error.URLError as e:
            print(f"::error::{name}: couldn't reach CurseForge: {e.reason}")
            failed += 1
        except Exception as e:
            print(f"::error::{name}: upload failed: {type(e).__name__}: {e}")
            failed += 1
    return 1 if failed else 0


if __name__ == "__main__":
    try:
        sys.exit(main())
    except Exception as e:  # never a bare traceback in the Actions log
        print(f"::error::CurseForge upload stopped: {type(e).__name__}: {e}")
        raise SystemExit(1)
