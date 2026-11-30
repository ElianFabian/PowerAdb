"""Add source facts to a saved diff bundle from explicitly scoped AOSP files."""

import argparse
import hashlib
import json
import re
from pathlib import Path


OPTION_START = re.compile(r"^([+ ])([ \t]*)(--?[A-Za-z][\w-]*)(?=[\s:,|=]|$)")


def added_options(hunks):
    result = set()
    for hunk in re.split(r"(?m)^@@ .*\n", hunks):
        entries = [m for line in hunk.splitlines() if (m := OPTION_START.match(line))]
        if entries:
            indent = min(len(m[2].expandtabs()) for m in entries)
            result.update(m[3] for m in entries if m[1] == "+" and len(m[2].expandtabs()) == indent)
    return sorted(result)


def read_json(path):
    return json.loads(path.read_text(encoding="utf-8-sig"))


def parser_match(scope, base, option):
    if not scope:
        return None
    path = base / scope["file"]
    if not path.is_file():
        return None
    content = path.read_bytes()
    lines = content.decode("utf-8-sig").splitlines()
    first, last = scope["lines"]
    if not 1 <= first <= last <= len(lines):
        raise ValueError(f"Invalid parser line range in {path}")
    literal = re.escape('"' + option + '"')
    arg = scope["argumentPattern"]
    match = re.compile(
        rf'\bcase\s+{literal}\s*:|{literal}\s*\.equals\(\s*(?:{arg})\s*\)'
        rf'|(?:{arg})\s*\.equals\(\s*{literal}\s*\)'
    )
    negated = re.compile(rf'!\s*(?:\(\s*)?(?:{literal}|(?:{arg}))\s*\.equals\(')
    for number in range(first, last + 1):
        line = lines[number - 1].strip()
        if (line.startswith(("if ", "if(", "} else if", "else if", "case "))
                and match.search(line) and not negated.search(line)):
            return {
                "url": scope["url"] + f"#L{number}",
                "sourceHash": hashlib.sha256(content).hexdigest(),
                "line": number,
            }
    return None


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    for name in ("bundle", "scopes", "output", "report"):
        parser.add_argument("--" + name, required=True, type=Path)
    args = parser.parse_args()
    bundle = read_json(args.bundle)
    if bundle["schemaVersion"] != 2:
        raise ValueError("Expected a schema-2 diff bundle.")
    scopes = read_json(args.scopes)
    observations = {row["id"]: row for row in bundle["reviewObservations"]}
    rows = []
    for diff in bundle["diffs"]:
        options = added_options(diff["hunks"])
        service_scopes = scopes.get(diff["command"], {})
        for pair in diff["comparisons"]:
            for option in options:
                older, newer = (
                    parser_match(service_scopes.get(pair[side]), args.scopes.parent, option)
                    for side in ("fromApi", "toApi")
                )
                rows.append(dict(diffId=diff["id"], command=diff["command"],
                                 fromApi=pair["fromApi"], toApi=pair["toApi"],
                                 olderScopeAvailable=pair["fromApi"] in service_scopes,
                                 newerScopeAvailable=pair["toApi"] in service_scopes,
                                 option=option, older=older, newer=newer))
                for side, fact in (("fromApi", older), ("toApi", newer)):
                    if fact is None:
                        continue
                    api = pair[side]
                    explanation = (f"The scoped AOSP parser for API {api} has an explicit argument "
                                   f"branch for {option}. Source: {fact['url']}")
                    identity = hashlib.sha256(f"{diff['id']}\n{api}\n{option}\n{fact['sourceHash']}".encode()).hexdigest()
                    if identity not in pair["observationIds"]:
                        pair["observationIds"].append(identity)
                    observations[identity] = dict(
                        id=identity, kind="VERIFIED_SOURCE",
                        affected=[dict(command=diff["command"], access=diff["access"],
                                       apiLevel=api, excerpt=option, explanation=explanation)],
                    )
    bundle["reviewObservations"] = list(observations.values())
    for path, value in ((args.output, bundle), (args.report, rows)):
        path.parent.mkdir(parents=True, exist_ok=True)
        path.write_text(json.dumps(value, ensure_ascii=False, indent=2) + "\n", encoding="utf-8")


if __name__ == "__main__":
    main()
