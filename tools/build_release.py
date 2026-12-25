#!/usr/bin/env python3
"""Build the installable mod from an explicit allowlist. No game data required."""
from __future__ import annotations
import argparse
import hashlib
import json
import re
import stat
import zipfile
from pathlib import Path, PurePosixPath

ROOT = Path(__file__).resolve().parents[1]
SRC = ROOT / "src"
PREFIX = PurePosixPath("mods/Taes Enhanced Roster")
CONFIG = (PREFIX / "resources/update-config.json").as_posix()
VERSION = (PREFIX / "resources/mod-version.txt").as_posix()
REPO_RE = re.compile(r"[A-Za-z0-9][A-Za-z0-9-]{0,38}/[A-Za-z0-9_][A-Za-z0-9_.-]{0,99}\Z")
VERSION_RE = re.compile(r"(0|[1-9][0-9]*)\.(0|[1-9][0-9]*)\.(0|[1-9][0-9]*)\Z")

def safe_sources() -> list[str]:
    paths = json.loads((ROOT / "tools/release-files.json").read_text(encoding="utf-8"))
    if not isinstance(paths, list) or len(paths) != len(set(paths)):
        raise ValueError("Invalid release file manifest.")
    for name in paths:
        p = PurePosixPath(name)
        if str(p) != name or not p.is_relative_to(PREFIX) or ".." in p.parts:
            raise ValueError(f"Unsafe archive path: {name}")
        rel = p.relative_to(PREFIX)
        if len(rel.parts) < 1 or rel.parts[0].lower() in {"backups", "logs"}:
            raise ValueError(f"Private or invalid release path: {name}")
        if rel.parts[0] == "CustomBoxers" and rel.as_posix() != "CustomBoxers/How to add boxers.txt":
            raise ValueError(f"Live boxer profile not allowed: {name}")
        if p.suffix.lower() not in {".ps1", ".psm1", ".bat", ".json", ".txt", ".cs", ".png", ".ico"}:
            raise ValueError(f"Unexpected release file type: {name}")
        local = SRC.joinpath(*p.parts)
        if any(ancestor.is_symlink() for ancestor in [local, *local.parents] if ancestor.is_relative_to(SRC)) or not local.is_file():
            raise ValueError(f"Missing or linked manifest file: {name}")
    return sorted(paths)

def build(out: Path, repository: str = "", tag: str | None = None) -> tuple[Path, Path]:
    if repository and not REPO_RE.fullmatch(repository):
        raise ValueError("Repository must be a public GitHub owner/name, not a URL.")
    version = (SRC / VERSION).read_text(encoding="utf-8-sig").strip()
    if not VERSION_RE.fullmatch(version) or any(int(x)>2147483647 for x in version.split(".")):
        raise ValueError("Expected a stable X.Y.Z version.")
    if tag is not None and tag != f"v{version}":
        raise ValueError(f"Tag {tag!r} does not match source version v{version}.")
    paths = safe_sources()
    if VERSION not in paths or CONFIG not in paths:
        raise ValueError("Version or updater configuration missing from release manifest.")
    auto_check = json.loads((SRC / CONFIG).read_text(encoding="utf-8-sig"))["autoCheck"]
    if type(auto_check) is not bool:
        raise ValueError("Invalid autoCheck configuration.")
    out.mkdir(parents=True, exist_ok=True)
    archive = out / f"Bruiser_Enhanced_Roster_v{version}.zip"
    sha_file = out / (archive.name + ".sha256")
    with zipfile.ZipFile(archive, "w", zipfile.ZIP_DEFLATED, compresslevel=9) as z:
        for name in paths:
            data = (SRC / name).read_bytes()
            if name == CONFIG:
                # Build-time injection; a source archive contains no guessed repo address.
                data = b"\xef\xbb\xbf" + (json.dumps({"repository": repository, "autoCheck": auto_check}, indent=2)+"\n").replace("\n","\r\n").encode()
            info = zipfile.ZipInfo(name, date_time=(2020, 1, 1, 0, 0, 0))
            info.compress_type = zipfile.ZIP_DEFLATED
            info.external_attr = (stat.S_IFREG | 0o644) << 16
            z.writestr(info, data, compress_type=zipfile.ZIP_DEFLATED, compresslevel=9)
    with zipfile.ZipFile(archive) as z:
        if z.testzip() is not None or z.namelist() != paths:
            raise ValueError("Built ZIP failed validation.")
        installed_config = json.loads(z.read(CONFIG).decode("utf-8-sig"))
        if installed_config["repository"] != repository:
            raise ValueError("Repository did not match build configuration.")
    checksum = hashlib.sha256(archive.read_bytes()).hexdigest()
    sha_file.write_text(f"{checksum}  {archive.name}\n", encoding="ascii")
    return archive, sha_file

if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--out", type=Path, default=ROOT / "dist")
    parser.add_argument("--repository", default="", help="Public GitHub owner/repo. Blank leaves update checks unconfigured.")
    parser.add_argument("--tag", help="Optional exact git release tag, vX.Y.Z.")
    args = parser.parse_args()
    archive, checksum = build(args.out, args.repository, args.tag)
    print(archive)
    print(checksum)
