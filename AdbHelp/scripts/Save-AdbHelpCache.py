"""Export or restore a portable, verified snapshot of ADB help generation."""

import argparse
import hashlib
import json
import re
import shutil
import tempfile
import time
from collections import defaultdict
from pathlib import Path, PurePosixPath
from zipfile import ZIP_DEFLATED, BadZipFile, ZipFile

from AdbHelpMetadata import api_commands


API_FILE = re.compile(r"api-(\d+(?:\.\d+)?)\.json")
SHA256 = re.compile(r"[a-f0-9]{64}")
OPAQUE_CAPTURE = re.compile(r"^(privileged/)?(captures/[a-f0-9]{16}/[a-f0-9]{32})/(.+)$")
REUSABLE_STATES = {
    "VALID", "VALID_WITH_DIAGNOSTICS", "VALID_NO_HELP", "REGISTERED_NO_OUTPUT",
    "NOT_FOUND", "LISTED_NOT_FOUND", "MISSING_IMPLEMENTATION",
}


def is_emulator(serial, fingerprint):
    return bool(
        re.fullmatch(r"emulator-\d+", serial or "") or
        (re.fullmatch(r"127\.0\.0\.1:\d+", serial or "") and "/emu" in fingerprint)
    )


def relative_path(value):
    if not isinstance(value, str):
        raise ValueError("Expected a relative artifact path")
    normalized = value.replace("\\", "/")
    parts = normalized.split("/")
    if any(
        part in {"", ".", ".."} or part.endswith((" ", ".")) or
        re.search(r'[<>:"|?*\x00-\x1f]', part) or
        re.match(r"^(?:CON|PRN|AUX|NUL|COM[1-9]|LPT[1-9])(?:\.|$)", part, re.I)
        for part in parts
    ):
        raise ValueError(f"Unsafe artifact path: {value}")
    return PurePosixPath(*parts)


def references(entry):
    captures = {item["path"]: item["hash"] for item in entry.get("captures", ())}
    yield from captures.items()
    for key in ("listingEvidence", "noOutputEvidence"):
        item = entry.get(key)
        if item:
            yield item["capturePath"], item["captureHash"]
    for item in entry.get("candidates", ()):
        if item.get("observedInCurrentCapture") and item.get("capturePath"):
            path = item["capturePath"]
            yield path, item.get("captureHash") or captures[path]
    root = entry.get("rootHelp")
    if root:
        for key in ("capture", "deniedCapture"):
            yield root[key]["path"], root[key]["hash"]
    for item in (entry, root):
        if item and item.get("document"):
            yield item["document"], item["documentHash"]


def encode_metadata(metadata, *, compact=False):
    metadata = {**metadata, "commands": api_commands(metadata["commands"], compact=compact)}
    return (json.dumps(metadata, ensure_ascii=False, indent=2) + "\n").encode("utf-8")


def cache_files(metadata_files, read, *, reusable_only=False):
    files = {}
    for path in sorted(metadata_files):
        api = API_FILE.fullmatch(path.name).group(1)
        contents = read(path)
        metadata = json.loads(contents.decode("utf-8-sig"))
        if metadata.get("schemaVersion") != 2 or metadata.get("apiLevel") != api:
            raise ValueError(f"Invalid generation metadata: {path}")
        if reusable_only:
            metadata["commands"] = {
                name: entry for name, entry in metadata["commands"].items()
                if entry["status"] in REUSABLE_STATES or
                (entry.get("requiresRoot") is True and entry.get("rootHelp"))
            }
            if not metadata["commands"]:
                continue
        files[path] = encode_metadata(metadata)
        hashes = {}
        for command, entry in metadata["commands"].items():
            serial = entry.get("serialNumber")
            if serial == "replay":
                serial = None
            fingerprint = entry.get("buildFingerprint") or ""
            directory = PurePosixPath(".raw-adb-help", api)
            if serial and not is_emulator(serial, fingerprint):
                raise ValueError(f"Expected an emulator capture for {command} in {path}")
            for filename, expected in references(entry):
                artifact = directory / relative_path(filename)
                if not isinstance(expected, str) or not SHA256.fullmatch(expected):
                    raise ValueError(f"Missing artifact hash: {artifact}")
                if artifact in hashes:
                    if hashes[artifact] != expected:
                        raise ValueError(f"Conflicting artifact hashes: {artifact}")
                    continue
                payload = read(artifact)
                digest = hashlib.sha256(payload.decode("utf-8-sig").encode("utf-8")).hexdigest()
                if digest != expected:
                    raise ValueError(f"Artifact hash mismatch: {artifact}")
                hashes[artifact] = expected
                files[artifact] = payload
            if not serial:
                serials = []
                for item in entry.get("captures", ()):
                    attempt = json.loads(files[directory / relative_path(item["path"])].decode("utf-8-sig"))
                    serials.append(attempt.get("capture", {}).get("serialNumber"))
                if not serials or any(not is_emulator(value, fingerprint) for value in serials):
                    raise ValueError(f"Expected an emulator capture for {command} in {path}")
    if not files:
        raise ValueError("No generation metadata found")
    if len({path.as_posix().casefold() for path in files}) != len(files):
        raise ValueError("Generation cache contains paths that collide on Windows")
    return files


def export_cache(root, archive):
    files = read_generation(root)
    archive.parent.mkdir(parents=True, exist_ok=True)
    with tempfile.TemporaryDirectory(dir=archive.parent) as temporary:
        snapshot = Path(temporary) / "cache.zip"
        write_zip(snapshot, {
            path: encode_metadata(json.loads(data), compact=True) if path.parts[0] == "metadata" else data
            for path, data in files.items()
        })
        destination = archive.open("xb")
        try:
            with destination, snapshot.open("rb") as source:
                shutil.copyfileobj(source, destination)
        except BaseException:
            archive.unlink()
            raise
    return len(files)


def read_generation(root):
    root = root.resolve(strict=True)

    def read(path):
        source = (root / path).resolve(strict=True)
        if not source.is_relative_to(root):
            raise ValueError(f"File outside the generation root: {source}")
        return source.read_bytes()

    metadata_files = [
        PurePosixPath("metadata", file.name)
        for file in (root / "metadata").iterdir()
        if API_FILE.fullmatch(file.name)
    ]
    return cache_files(metadata_files, read, reusable_only=True)


def write_zip(archive, files):
    with ZipFile(archive, mode="x", compression=ZIP_DEFLATED, compresslevel=9) as zip_file:
        for file, payload in sorted(files.items()):
            zip_file.writestr(file.as_posix(), payload)


def read_bundle(archive, metadata_file=None):
    with ZipFile(archive) as zip_file:
        names = [relative_path(item.filename) for item in zip_file.infolist()]
        if len({name.as_posix().casefold() for name in names}) != len(names):
            raise ValueError("Archive contains duplicate paths")
        metadata_files = [name for name in names if name.parent == PurePosixPath("metadata")
                          and API_FILE.fullmatch(name.name)]
        metadata_path = None
        if metadata_file:
            metadata_path = PurePosixPath("metadata", metadata_file.name)
            if metadata_path in names or not API_FILE.fullmatch(metadata_file.name):
                raise ValueError(f"Invalid snapshot metadata: {metadata_file}")
            metadata_files.append(metadata_path)

        def read(path):
            if path == metadata_path:
                return metadata_file.read_bytes()
            return zip_file.read(path.as_posix())

        files = cache_files(metadata_files, read)
        if set(names) != set(files) - {metadata_path}:
            raise ValueError("Archive contains files outside the verified snapshot")
    return files


def read_profile(profile):
    metadata_file, = profile.glob("api-*.json")
    return read_bundle(profile / "captures.zip", metadata_file)


def rename_directory(source, destination):
    retry_delays = (0.15, 0.3, 0.6, 1.2, 2.4)
    for attempt in range(len(retry_delays) + 1):
        try:
            source.rename(destination)
            return
        except PermissionError as error:
            if getattr(error, "winerror", None) not in (5, 32) or attempt == len(retry_delays):
                raise
            time.sleep(retry_delays[attempt])


def profile_name(avd, fingerprint):
    build = fingerprint.split(":")[1].split("/")[-1] if fingerprint.count(":") >= 2 else fingerprint
    name = f"{avd}--{build}"
    if len(relative_path(name).parts) != 1:
        raise ValueError(f"Invalid cache profile: {name}")
    return name


def observation_time(row):
    return row.get("generatedAt") or "", (row.get("revalidation") or {}).get("verifiedAt") or ""


def capture_directory_name(command):
    name = command.removeprefix("shell ").replace("/", "~2F~")
    if re.match(r"^(?:CON|PRN|AUX|NUL|COM[1-9]|LPT[1-9])(?:\.|$)", name, re.I) or name.endswith("."):
        trimmed = name.rstrip(".")
        name = "command " + trimmed + "~2E~" * (len(name) - len(trimmed))
    if len(relative_path(name).parts) != 1:
        raise ValueError(f"Invalid command capture directory: {command}")
    return name


def relabel_captures(metadata, payloads):
    """Update capture paths and every metadata reference to them."""
    api = metadata["apiLevel"]
    prefix = PurePosixPath(".raw-adb-help", api)
    groups = {}
    references_to_update = []
    for command, row in metadata["commands"].items():
        root = row.get("rootHelp") or {}
        timestamp = row.get("generatedAt") or ""
        stamp = timestamp.replace(":", "-") if re.fullmatch(
            r"\d{4}-\d\d-\d\dT\d\d:\d\d:\d\d(?:\.\d+)?Z", timestamp
        ) else ""
        entries = [(item, "path", command, stamp) for item in row.get("captures", ())]
        entries.extend((root[key], "path", command, stamp) for key in ("capture", "deniedCapture") if key in root)
        if root.get("document"):
            entries.append((root, "document", command, stamp))
        if row.get("noOutputEvidence"):
            evidence = row["noOutputEvidence"]
            entries.append((evidence, "capturePath", evidence["parentCommand"], ""))
        entries.extend(
            (item, "capturePath", command, "") for item in row.get("candidates", ()) if item.get("capturePath")
        )
        for item, field, owner, date in entries:
            path = str(relative_path(item[field]))
            match = OPAQUE_CAPTURE.fullmatch(path)
            if not match:
                continue
            previous = match[2]
            if prefix / path not in payloads:
                if field == "capturePath" and item.get("observedInCurrentCapture") is False:
                    del item[field]
                    item.pop("captureHash", None)
                    continue
                raise ValueError(f"Missing referenced capture: {path}")
            name = capture_directory_name(owner)
            if previous in groups and groups[previous][0] != name:
                raise ValueError(f"Capture directory has multiple command identities: {previous}")
            if previous not in groups or date:
                groups[previous] = name, date
            references_to_update.append((item, field, match))

    if not groups:
        return False
    # All files from a capture run move together. Case-fold names for Windows.
    reserved = set()
    for path in payloads:
        relative = path.relative_to(prefix)
        parts = relative.parts
        if parts[0] == "privileged":
            parts = parts[1:]
        if len(parts) >= 4 and parts[0] == "captures" and not OPAQUE_CAPTURE.fullmatch(str(relative)):
            reserved.add("/".join(parts[:3]).casefold())
    destinations = {}
    for previous, (name, stamp) in sorted(groups.items(), key=lambda pair: (not pair[1][1], pair[0])):
        leaf = stamp or "archive"
        path = f"captures/{name}/{leaf}"
        run = 2
        while path.casefold() in reserved:
            path = f"captures/{name}/{leaf}-{run}"
            run += 1
        reserved.add(path.casefold())
        destinations[previous] = path

    paths = {}
    for item, field, match in references_to_update:
        previous = prefix / str(relative_path(item[field]))
        current = (match[1] or "") + destinations[match[2]] + "/" + match[3]
        paths[previous] = prefix / relative_path(current)
        item[field] = current
    for previous, current in paths.items():
        if current in payloads:
            raise ValueError(f"Capture destination already exists: {current}")
        payloads[current] = payloads.pop(previous)
    return True


def write_profile(profile, metadata, payloads):
    metadata_name = f"api-{metadata['apiLevel']}.json"
    encoded = encode_metadata(metadata, compact=True)
    profile.parent.mkdir(parents=True, exist_ok=True)
    with tempfile.TemporaryDirectory(dir=profile.parent) as temporary:
        staged = Path(temporary) / "profile"
        staged.mkdir()
        (staged / metadata_name).write_bytes(encoded)
        write_zip(staged / "captures.zip", payloads)
        read_profile(staged)
        previous = Path(temporary) / "previous"
        if profile.exists():
            rename_directory(profile, previous)
        try:
            rename_directory(staged, profile)
        except BaseException:
            if previous.exists():
                rename_directory(previous, profile)
            raise


def compact_library(library):
    changes = []
    for profile in sorted(library.resolve(strict=True).glob("api-*/*")):
        if not profile.is_dir() or profile.resolve() != profile:
            continue
        metadata_file, = profile.glob("api-*.json")
        metadata = json.loads(metadata_file.read_bytes())
        if any(name.startswith("shell ") for name in metadata["commands"]):
            read_profile(profile)
            changes.append((metadata_file, encode_metadata(metadata, compact=True)))
    for path, payload in changes:
        with tempfile.TemporaryDirectory(dir=path.parent) as temporary:
            staged = Path(temporary) / path.name
            staged.write_bytes(payload)
            staged.replace(path)
    return len(changes)


def relabel_library(library):
    count = 0
    for profile in sorted(library.resolve(strict=True).glob("api-*/*")):
        if not profile.is_dir() or profile.resolve() != profile:
            continue
        payloads = read_profile(profile)
        key, = (path for path in payloads if path.parts[0] == "metadata")
        metadata = json.loads(payloads.pop(key))
        if relabel_captures(metadata, payloads):
            write_profile(profile, metadata, payloads)
            count += 1
    return count


def merge_library(library, bundles):
    library = library.resolve()
    profiles = defaultdict(list)
    for files in bundles:
        for path, data in files.items():
            if path.parts[0] != "metadata":
                continue
            metadata = json.loads(data)
            for name, row in metadata["commands"].items():
                profiles[(metadata["apiLevel"], row["avdName"], row["buildFingerprint"])].append(
                    (name, row, files)
                )
    for (api, avd, fingerprint), candidates in sorted(profiles.items()):
        profile = library / f"api-{api}" / profile_name(avd, fingerprint)
        if profile.resolve() != profile:
            raise ValueError(f"Expected a regular cache directory: {profile}")
        metadata_path = PurePosixPath("metadata", f"api-{api}.json")
        records = {}
        if profile.exists():
            current = read_profile(profile)
            for name, row in json.loads(current[metadata_path])["commands"].items():
                if (row["avdName"], row["buildFingerprint"]) != (avd, fingerprint):
                    raise ValueError(f"Different image already saved in {profile}")
                records[name] = row, current
        for name, row, files in candidates:
            if name not in records or observation_time(row) > observation_time(records[name][0]):
                records[name] = row, files

        metadata = {"schemaVersion": 2, "apiLevel": api, "commands": {}}
        payloads = {}
        for name, (row, files) in sorted(records.items()):
            metadata["commands"][name] = row
            for filename, _ in references(row):
                path = PurePosixPath(".raw-adb-help", api) / relative_path(filename)
                if path in payloads and payloads[path] != files[path]:
                    raise ValueError(f"Conflicting captures or documents for {path}")
                payloads[path] = files[path]
        relabel_captures(metadata, payloads)
        if profile.exists() and json.loads((profile / metadata_path.name).read_bytes()) == json.loads(encode_metadata(metadata, compact=True)):
            continue
        write_profile(profile, metadata, payloads)
    return len(profiles)


def restore_cache(archive, root, *, profile=None):
    if root.exists() or root.is_symlink():
        raise ValueError(f"Restore destination already exists: {root}")
    root = root.resolve()
    files = read_profile(profile) if profile else read_bundle(archive)
    root.parent.mkdir(parents=True, exist_ok=True)
    with tempfile.TemporaryDirectory(dir=root.parent) as temporary:
        staged = Path(temporary) / "snapshot"
        for path, payload in files.items():
            target = staged / path
            target.parent.mkdir(parents=True, exist_ok=True)
            if path.parts[0] == "metadata":
                payload = encode_metadata(json.loads(payload), compact=True)
            target.write_bytes(payload)
        if root.exists() or root.is_symlink():
            raise ValueError(f"Restore destination already exists: {root}")
        rename_directory(staged, root)
    return len(files)


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("action", choices=("export", "restore", "relabel", "compact"))
    parser.add_argument("--root", type=Path)
    location = parser.add_mutually_exclusive_group(required=True)
    location.add_argument("--archive", type=Path, help="Standalone ZIP snapshot")
    location.add_argument("--library", type=Path, help="Shared library to update on export")
    location.add_argument("--profile", type=Path, help="API and emulator profile to restore")
    args = parser.parse_args()
    try:
        if args.action == "compact":
            if not args.library or args.root:
                parser.error("Use --library for compact.")
            print(f"Shortened command keys in {compact_library(args.library)} profiles.")
            return
        if args.action == "relabel":
            if not args.library or args.root:
                parser.error("Use --library for relabel.")
            count = relabel_library(args.library)
            print(f"Relabeled {count} API and emulator profiles.")
            return
        if not args.root:
            parser.error("--root is required for export and restore.")
        if args.action == "export" and args.library:
            count = merge_library(args.library, [read_generation(args.root)])
            print(f"Verified {count} API and emulator profiles.")
            return
        if args.action == "export" and args.archive:
            count = export_cache(args.root, args.archive)
        elif args.action == "restore" and (args.archive or args.profile):
            count = restore_cache(args.archive, args.root, profile=args.profile)
        else:
            parser.error("Use --library or --archive on export and --profile or --archive on restore.")
    except (OSError, ValueError, KeyError, BadZipFile) as error:
        parser.exit(1, f"{error}\n")
    print(f"Verified {count} generation cache files.")


if __name__ == "__main__":
    main()
