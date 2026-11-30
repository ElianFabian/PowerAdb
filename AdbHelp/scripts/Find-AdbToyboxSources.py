"""Map captured Toybox applets to their declarations in pinned AOSP source."""

import argparse
import base64
from collections import defaultdict
from concurrent.futures import ThreadPoolExecutor
import json
from pathlib import Path
from AdbHelpMetadata import api_commands
import re
import tarfile
import tempfile
from urllib.error import HTTPError
from urllib.request import urlopen
from zipfile import ZipFile

ROOT = Path(__file__).resolve().parents[1]
BASE = "https://android.googlesource.com/platform/external/toybox/"
DECLARATION = re.compile(r"^\s*(?:USE_\w+\(\s*)*(?:NEWTOY|OLDTOY)\(\s*([\w-]+)\s*,")
BUILTINS = set("[ alias cat cd echo false getopts kill print printf pwd read test time true ulimit".split())
TOYBOX_BANNER = re.compile(rb"^Toybox [^\n]+ multicall binary[^\n]*\n+", re.I)


def write_json(path, value):
    with tempfile.NamedTemporaryFile(dir=path.parent, delete=False) as temporary:
        staged = Path(temporary.name)
    try:
        staged.write_bytes((json.dumps(value, ensure_ascii=False, indent=2) + "\n").encode())
        staged.replace(path)
    finally:
        staged.unlink(missing_ok=True)


def fetch(directory, name, url, offline, encoded=False):
    path = directory / name
    if not path.is_file() and not offline:
        with urlopen(url, timeout=15) as response:
            data = response.read()
        directory.mkdir(parents=True, exist_ok=True)
        path.write_bytes(base64.b64decode(data, validate=True) if encoded else data)
    return path


def build_symlinks(directory, revision, offline):
    for name in ("Android.bp", "Android.mk"):
        try:
            path = fetch(directory, name, BASE + f"+/{revision}/{name}?format=TEXT", offline, True)
        except HTTPError as exc:
            if exc.code != 404:
                raise
            continue
        if not path.is_file():
            continue
        text = path.read_text(encoding="utf-8")
        if name.endswith(".bp"):
            match = re.search(r"^toybox_symlinks\s*=\s*\[(.*?)\]", text, re.M | re.S)
            if not match:
                match = re.search(r"\bsymlinks\s*:\s*\[(.*?)\]", text, re.S)
            if match:
                return set(re.findall(r'"([\w.+-]+)"', re.sub(r"//[^\n]*", "", match[1])))
        else:
            match = re.search(r"^ALL_TOOLS\s*:=\s*\\\s*\n((?:[^\n]*\\\s*\n)*[^\n]*)", text, re.M)
            if match:
                return set(re.findall(r"[\w.+-]+", match[1]))
    return set()


def index_release(work, api, revision, offline):
    directory = work / "source" / api
    files = defaultdict(list)
    archive = fetch(directory, "toys.tar.gz", BASE + f"+archive/{revision}/toys.tar.gz", offline)
    with tarfile.open(archive) as tar:
        for entry in tar:
            if not entry.isfile() or not entry.name.endswith(".c") or entry.name.startswith("example/"):
                continue
            for line, text in enumerate(tar.extractfile(entry).read().decode("utf-8", errors="replace").splitlines(), 1):
                match = DECLARATION.match(text)
                if match:
                    files[match[1]].append(f"{BASE}+/{revision}/toys/{entry.name}#{line}")
    try:
        symlinks = build_symlinks(directory, revision, offline)
    except OSError:
        symlinks = set()
    return files, symlinks


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--work", type=Path, required=True)
    parser.add_argument("--offline", action="store_true")
    parser.add_argument("--apply", action="store_true")
    args = parser.parse_args()
    args.work.mkdir(parents=True, exist_ok=True)
    registry = ROOT / "references/AdbCommandSources.json"
    catalog = json.loads(registry.read_bytes())
    commands = catalog["commands"]
    revisions = {}
    for api, url in commands["shell toybox"].items():
        match = re.match(re.escape(BASE) + r"\+/(refs/tags/[^/]+|[a-f0-9]{40})/", url)
        if match:
            revisions[api] = match[1]

    def read_release(item):
        api, revision = item
        try:
            return api, index_release(args.work, api, revision, args.offline)
        except (OSError, tarfile.TarError) as exc:
            print(f"API {api}: {exc}")
            return api, ({}, set())

    with ThreadPoolExecutor(max_workers=4) as pool:
        indexes = dict(pool.map(read_release, revisions.items()))
    verified = {}
    for file in sorted((ROOT / "cache/generation").glob("api-*/*/api-*.json")):
        metadata = json.loads(file.read_bytes())
        api, entries = metadata["apiLevel"], api_commands(metadata["commands"])
        files, symlinks = indexes.get(api, ({}, set()))
        with ZipFile(file.with_name("captures.zip")) as archive:
            for command, entry in entries.items():
                if api in commands.get(command, {}) or not (entry.get("hasHelp") or entry["status"] == "VALID_NO_HELP"):
                    continue
                if command.startswith("shell toybox "):
                    name, evidence = command.removeprefix("shell toybox "), "APPLET_CAPTURE"
                elif command.startswith("shell ") and command.count(" ") == 1:
                    name, evidence = command.removeprefix("shell "), "INSTALLED_SYMLINK_AND_HELP"
                    if len(files.get(name, ())) != 1:
                        continue
                    if not entry.get("hasHelp"):
                        if name in symlinks and name not in BUILTINS:
                            verified[(command, api)] = dict(command=command, apiLevel=api, url=files[name][0],
                                                            evidence="INSTALLED_SYMLINK_WITHOUT_HELP")
                        continue
                    before = archive.read(f".raw-adb-help/{api}/" + entry["document"])
                    peer = entries.get("shell toybox " + name, {})
                    peer_help = archive.read(f".raw-adb-help/{api}/" + peer["document"]) if peer.get("hasHelp") else b""
                    identical = bool(peer_help) and before == peer_help
                    branded = TOYBOX_BANNER.match(before) is not None
                    if name in symlinks and peer_help and not identical and name not in BUILTINS:
                        diagnostic = rb"\n+" + re.escape(name.encode()) + rb": Need \d+ arguments?\s*\Z"
                        standalone = re.sub(diagnostic, b"", TOYBOX_BANNER.sub(b"", before)).strip()
                        applet = TOYBOX_BANNER.sub(b"", peer_help).strip()
                        if standalone and standalone == applet:
                            identical = True
                            evidence = "INSTALLED_SYMLINK_AND_EQUIVALENT_HELP"
                    if name not in symlinks:
                        if not (identical and branded):
                            continue
                        evidence = "APPLET_BANNER_AND_IDENTICAL_HELP"
                    elif not identical and (name in BUILTINS or not branded):
                        continue
                else:
                    continue
                if len(files.get(name, ())) == 1:
                    verified[(command, api)] = dict(command=command, apiLevel=api, url=files[name][0], evidence=evidence)
    if args.apply and verified:
        for (command, api), row in verified.items():
            commands.setdefault(command, {})[api] = row["url"]
        write_json(registry, catalog)
    write_json(args.work / "report.json", list(verified.values()))
    for kind in ("APPLET_CAPTURE", "INSTALLED_SYMLINK_AND_HELP", "INSTALLED_SYMLINK_AND_EQUIVALENT_HELP",
                 "APPLET_BANNER_AND_IDENTICAL_HELP", "INSTALLED_SYMLINK_WITHOUT_HELP"):
        print(f"{kind}: {sum(row['evidence'] == kind for row in verified.values())}")


if __name__ == "__main__":
    main()
