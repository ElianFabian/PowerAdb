"""Verify native dumpsys handlers from pinned AOSP Binder service archives."""

import argparse
from collections import Counter, defaultdict
import json
from pathlib import Path
from AdbHelpMetadata import api_commands
import re
import tarfile
import tempfile


ROOT = Path(__file__).resolve().parents[1]
BASE = "https://android.googlesource.com/platform/"
PINNED = re.compile(r"(?:refs/tags/[^/]+|[a-f0-9]{40})")
LEXICAL = re.compile(r'"(?:\\.|[^"\\])*"|\'(?:\\.|[^\'\\])*\'|//[^\n]*|/\*.*?\*/', re.S)
NAMED_SERVICE = re.compile(r'\bgetServiceName\(\s*\)\s*(?:[A-Z_]+\s*)?\{\s*return\s+u?"([\w.-]+)"\s*;')
CLASSES = re.compile(r"\b(?:class|struct)\s+(?:\w+::)*(\w+)\s*(?:final\s*)?:(?!:)([^;{}]+)\{")
DUMP = re.compile(
    r"\b(?:status_t|binder_status_t)\s+(\w+)::dump\s*\(\s*int\s+\w+\s*,"
    r"[^;{}]*(?:Vector<\s*String16\s*>|const\s+char\s*\*\s*(?:\*|\w*\s*\[\s*\]))[^;{}]*\)\s*\{",
    re.S,
)
SHELL = re.compile(r"\b(?:status_t|binder_status_t)\s+(\w+)::(shellCommand|handleShellCommand|command)\s*\([^;{}]*\)\s*\{")
TRANSACTION = re.compile(r"\bstatus_t\s+(\w+)::onTransact\s*\([^;{}]*\)\s*\{")
INLINE_DUMP = re.compile(r"\bstatus_t\s+dump\s*\(\s*int\s+\w+\s*,[^;{}]*Vector<\s*String16\s*>[^;{}]*\)\s*override\s*\{")
DIRECT = re.compile(
    r'\baddService\s*\(\s*(?:(?:String16|String8)\s*\(\s*)?'
    r'("[\w.-]+"|\w+::\w+|\w+)\s*\)?\s*,\s*'
)
CONSTANT = re.compile(r'\b(\w+::\w+)\s*=\s*"([\w.-]+)"\s*;')
INLINE_CONSTANT = re.compile(r'\bstatic\s+(?:constexpr\s+)?(?:const\s+)?char\s*(?:const\s*)?\*\s*(?:const\s+)?(\w+)\s*=\s*"([\w.-]+)"\s*;')
ARRAY_CONSTANT = re.compile(r'\bstatic\s+constexpr\s+char\s+(\w+)\s*\[\s*\]\s*=\s*"([\w.-]+)"\s*;')
NAMED_REGISTRATION = re.compile(r"\baddService\(\s*String16\s*[{(]\s*getServiceName\(\s*\)\s*[})],\s*(\w+)\s*[,)]")
NDK_REGISTRATION = re.compile(
    r'\bAServiceManager_addService(?:WithFlags)?\s*\(\s*(\w+)(->asBinder\(\))?\.get\(\),'
    r'\s*("[\w.-]+"|(?:\w+::)?getServiceName\(\))'
)
CONSTRUCTION = re.compile(r"(?:new\s+([\w:]+)\s*\(|sp<\s*([\w:]+)\s*>\s*::make\s*\(|(?:::)?(?:\w+::)*SharedRefBase::make<\s*([\w:]+)\s*>\s*\()")
STATES = {"VALID", "VALID_WITH_DIAGNOSTICS", "VALID_NO_HELP", "REGISTERED_NO_OUTPUT"}


def mask(text, comments_only=False):
    def sub(match):
        if comments_only and not match[0].startswith("/"):
            return match[0]
        return re.sub(r"[^\n]", " ", match[0])
    return LEXICAL.sub(sub, text)


def braces(code):
    pairs, stack = {}, []
    for match in re.finditer(r"[{}]", code):
        if match[0] == "{":
            stack.append(match.start())
        elif stack:
            pairs[stack.pop()] = match.start()
    return pairs


def at(path, text, offset):
    return f"{path}#{text.count(chr(10), 0, offset) + 1}"


def archive_files(directory):
    seen = set()
    for descriptor in sorted(directory.glob("*.json")):
        data = json.loads(descriptor.read_bytes())
        repo, rev, root, name = (data[key] for key in ("repository", "reference", "path", "archive"))
        if (not PINNED.fullmatch(rev) or Path(name).name != name
                or not re.fullmatch(r"[\w-]+(?:/[\w-]+)*", repo)
                or (root and not re.fullmatch(r"[\w.-]+(?:/[\w.-]+)*", root))):
            raise ValueError(f"Invalid descriptor: {descriptor}")
        prefix = f"{BASE}{repo}/+/{rev}" + (f"/{root}" if root else "")
        with tarfile.open(directory / name) as archive:
            for entry in archive:
                file = entry.name.split("/")
                if (not entry.isfile() or not entry.name.endswith((".cpp", ".h", ".cc"))
                        or any(part in {"fuzzer", "fuzzers", "test", "tests"} for part in file)):
                    continue
                path = prefix + "/" + entry.name
                if path in seen:
                    continue
                seen.add(path)
                text = archive.extractfile(entry).read().decode("utf-8", errors="replace")
                if any(marker in text for marker in ("::dump", "addService", "getServiceName", "::instantiate", "::publish",
                                                     "::shellCommand", "SERVICE_NAME", "kServiceName",
                                                     "SHELL_COMMAND_TRANSACTION", "dump(")):
                    yield path, text


def allocation(code, variable):
    assignments = [match for match in re.finditer(rf"\b{re.escape(variable)}\s*=\s*(?![=])", code)
                   if not re.match(r"\s*nullptr\s*;", code[match.end():])]
    return CONSTRUCTION.match(code[assignments[0].end():]) if len(assignments) == 1 else None


def local_before(code, position):
    enclosing = [start for start, end in braces(code).items() if start < position < end]
    return code[max(enclosing, default=-1) + 1:position]


def resource_manager_factory(code, receiver, registration):
    name = "ResourceManagerService"
    if not re.search(rf"\bstd::shared_ptr<{name}>\s+{re.escape(receiver)}\s*=\s*Create\(\);", code[:registration]):
        return set()
    pairs = braces(code)
    options = set()
    for factory in re.finditer(rf"\b{name}::Create\s*\([^;{{}}]*\)\s*\{{", code):
        end = pairs.get(factory.end() - 1)
        if end is None:
            return set()
        body = code[factory.end():end]
        returns = re.findall(r"\breturn\s+([^;]+);", body)
        if len(returns) != 1:
            return set()
        immediate = CONSTRUCTION.match(returns[0])
        if immediate:
            options.add(next(value for value in immediate.groups() if value).split("::")[-1])
            continue
        if re.match(r"Create\s*\(", returns[0]):
            continue
        if not re.fullmatch(r"\w+", returns[0]):
            return set()
        result = re.escape(returns[0])
        for statement in re.findall(rf"\b{result}\s*=\s*(?![=])([^;]+);", body):
            if statement.strip() == "nullptr":
                continue
            constructor = CONSTRUCTION.match(statement.strip())
            if not constructor:
                return set()
            options.add(next(value for value in constructor.groups() if value).split("::")[-1])
    return options


def route_sources(directory, wanted):
    registrations, declarative, callbacks = defaultdict(set), defaultdict(set), defaultdict(set)
    constants, uses = defaultdict(set), []
    parents, shells, transactions = defaultdict(set), defaultdict(set), defaultdict(set)
    ndk_classes, ndk_overrides, ndk_registrations = set(), set(), []
    service_names, named_registrations = defaultdict(set), []
    factories, dump_delegates = [], defaultdict(set)
    publications = set()
    for path, text in archive_files(directory):
        code = mask(text)
        comments = mask(text, comments_only=True)
        file_constants = defaultdict(set)
        for match in DUMP.finditer(code):
            callbacks[("dumpsys", match[1])].add(at(path, text, match.start()))
            if match[1].startswith("ResourceManagerService"):
                end = braces(code).get(match.end() - 1)
                if end is not None and re.fullmatch(r"\s*return ResourceManagerService::dump\([^;]+\);\s*", code[match.end():end]):
                    dump_delegates["ResourceManagerService"].add(match[1])
        for match in SHELL.finditer(code):
            shells[(match[1], match[2])].add(at(path, text, match.start()))
        publications.update(re.findall(r"\b(\w+)::(?:instantiate|publish|publishAndJoinThreadPool)\s*\([^;{}]*\)\s*;", code))
        publications.update(re.findall(r"\bBinderService\s*<\s*(\w+)\s*>::publish\s*\([^;{}]*\)\s*;", code))
        for match in CONSTANT.finditer(comments):
            if code[match.start():match.start() + 1].strip():
                constants[match[1]].add(match[2])
        if any(marker in code for marker in ("getServiceName", "SHELL_COMMAND_TRANSACTION", "dump(", "shellCommand(", "SERVICE_NAME", "kServiceName")):
            pairs = braces(code)
            classes = []
            for match in CLASSES.finditer(code):
                start = match.end() - 1
                if start in pairs:
                    is_binder = re.search(rf"\bBinderService\s*<\s*{match[1]}\s*>", match[2]) is not None
                    classes.append((match[1], start, pairs[start], is_binder))
                    parents[match[1]].update(re.findall(r"\bpublic\s+(Bn\w+)\b", match[2]))
                    if re.search(r"\bhandleShellCommand\s*\([^;{}]*\)\s*override\s*;", code[start:pairs[start]]):
                        ndk_overrides.add(match[1])
            for match in [*INLINE_CONSTANT.finditer(comments), *ARRAY_CONSTANT.finditer(comments)]:
                if not code[match.start():match.start() + 1].strip():
                    continue
                owner = max(((name, start) for name, start, end, _ in classes if start < match.start() < end),
                            key=lambda item: item[1], default=None)
                if owner:
                    constants[owner[0] + "::" + match[1]].add(match[2])
                elif not any(start < match.start() < end for start, end in pairs.items()
                             if not re.search(r"\bnamespace\s+(?:\w+\s*)?$", code[max(0, start - 80):start])):
                    file_constants[match[1]].add(match[2])
            for match in TRANSACTION.finditer(code):
                end = pairs.get(match.end() - 1)
                if end is None:
                    continue
                body = code[match.end():end]
                handler = re.search(r"\bcase\s+SHELL_COMMAND_TRANSACTION\s*:(?:(?!\bcase\s).)*?\b(shellCommand|command)\s*\(", body, re.S)
                if handler:
                    transactions[match[1]].add(handler[1])
            for match in INLINE_DUMP.finditer(code):
                owner = max(((name, start) for name, start, end, _ in classes if start < match.start() < end),
                            key=lambda item: item[1], default=None)
                if owner:
                    callbacks[("dumpsys", owner[0])].add(at(path, text, match.start()))
            for match in NAMED_SERVICE.finditer(comments):
                if match[1] not in wanted or not code[match.start():match.start() + 1].strip():
                    continue
                owner = max(((name, start, binder) for name, start, end, binder in classes if start < match.start() < end),
                            key=lambda item: item[1], default=None)
                if owner:
                    service_names[owner[0]].add(match[1])
                    if owner[2]:
                        declarative[match[1]].add((owner[0], at(path, text, match.start())))
        for match in DIRECT.finditer(comments):
            if not code[match.start():match.start() + 1].strip():
                continue
            token = match[1]
            if not token.startswith('"') and "::" not in token:
                values = file_constants.get(token, set())
                if len(values) != 1:
                    continue
                token = '"' + next(iter(values)) + '"'
            if token.startswith('"') and token.strip('"') not in wanted:
                continue
            expression = code[match.end():]
            constructor = CONSTRUCTION.match(expression)
            if constructor is None:
                variable = re.match(r"(\w+)\s*[,)]", expression)
                if variable:
                    constructor = allocation(local_before(code, match.start()), variable[1])
                    if not constructor:
                        constructor = allocation(code[:match.start()], variable[1])
            if constructor:
                name = next(x for x in constructor.groups() if x).split("::")[-1]
                uses.append((token, name, at(path, text, match.start())))
        for match in NDK_REGISTRATION.finditer(comments):
            if not code[match.start():match.start() + 1].strip():
                continue
            before = local_before(code, match.start())
            receivers = [match[1]] if match[2] else re.findall(rf"\b{match[1]}\s*=\s*(\w+)->asBinder\(\);", before)
            constructor = allocation(before, receivers[0]) if len(receivers) == 1 else None
            if constructor and constructor[3]:
                name = constructor[3].split("::")[-1]
                if not match[3].startswith('"'):
                    if "::" in match[3] and match[3].split("::")[0] != name:
                        continue
                    pairs = braces(code)
                    declarations = re.finditer(rf"\b{name}::(?:instantiate|publish)\s*\([^;{{}}]*\)\s*\{{", code[:match.start()])
                    if not any(pairs.get(item.end() - 1, 0) > match.start() for item in declarations):
                        continue
                ndk_registrations.append((match[3], name, at(path, text, match.start())))
            elif (len(receivers) == 1 and match[3] == "getServiceName()"
                  and path.endswith("/mediaresourcemanager/ResourceManagerService.cpp")):
                options = resource_manager_factory(code, receivers[0], match.start())
                if options:
                    factories.append((options, at(path, text, match.start())))
        for match in NAMED_REGISTRATION.finditer(code):
            prefix = code[:match.start()]
            names = re.findall(rf"\bsp<\s*(\w+)\s*>\s+{re.escape(match[1])}\s*\(\s*new\s+\1\s*\(", prefix)
            if len(names) == 1:
                pairs = braces(code)
                declarations = re.finditer(rf"\b{names[0]}::\w+\s*\([^;{{}}]*\)\s*\{{", prefix)
                if any(pairs.get(item.end() - 1, 0) > match.start() for item in declarations):
                    named_registrations.append((names[0], at(path, text, match.start())))
    for name, link in named_registrations:
        if len(service_names[name]) == 1:
            service = next(iter(service_names[name]))
            registrations[service].add((name, link))
    if "media.resource_manager" in wanted and "dumpsys" in wanted["media.resource_manager"]:
        name = "ResourceManagerService"
        for options, link in factories:
            if options <= ({name} | dump_delegates[name]) and service_names[name] == {"media.resource_manager"}:
                registrations["media.resource_manager"].add((name, link))
    for token, name, link in ndk_registrations:
        values = {token.strip('"')} if token.startswith('"') else service_names[name]
        if len(values) == 1:
            service = next(iter(values))
            if service in wanted:
                registrations[service].add((name, link))
                ndk_classes.add(name)
    for token, name, link in uses:
        values = {token.strip('"')} if token.startswith('"') else constants.get(token, set())
        if len(values) == 1:
            service = next(iter(values))
            if service in wanted:
                registrations[service].add((name, link))
    for name, items in declarative.items():
        registrations[name].update(item for item in items if item[0] in publications)
    for (name, method), links in shells.items():
        inherited = len(parents[name]) == 1 and method in transactions[next(iter(parents[name]))]
        ndk = method == "handleShellCommand" and name in ndk_classes and name in ndk_overrides
        if method in transactions[name] or inherited or ndk:
            callbacks[("cmd", name)].update(links)
    verified = {}
    for name, items in registrations.items():
        targets = {cls for cls, _ in items}
        if len(targets) != 1:
            continue
        for scope in wanted[name]:
            implementations = callbacks[(scope, next(iter(targets)))]
            if len(implementations) == 1:
                verified[f"shell {scope} {name}"] = (next(iter(implementations)), min(link for _, link in items))
    return verified


def write_json(path, value):
    with tempfile.NamedTemporaryFile(dir=path.parent, delete=False) as temporary:
        staged = Path(temporary.name)
    try:
        staged.write_bytes((json.dumps(value, ensure_ascii=False, indent=2) + "\n").encode())
        staged.replace(path)
    finally:
        staged.unlink(missing_ok=True)


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--work", type=Path, required=True)
    parser.add_argument("--apply", action="store_true")
    args = parser.parse_args()
    path = ROOT / "references/AdbCommandSources.json"
    catalog = json.loads(path.read_bytes())
    commands = catalog["commands"]
    wanted = defaultdict(lambda: defaultdict(set))
    for profile in (ROOT / "cache/generation").glob("api-*/*/api-*.json"):
        data = json.loads(profile.read_bytes())
        api = data["apiLevel"]
        for name, entry in api_commands(data["commands"]).items():
            if name.startswith(("shell dumpsys ", "shell cmd ")) and entry["status"] in STATES and api not in commands.get(name, {}):
                _, scope, service = name.split(" ", 2)
                wanted[api][service].add(scope)
    results = []
    for api, names in sorted(wanted.items(), key=lambda item: tuple(map(int, item[0].split(".")))):
        verified = route_sources(args.work / api, names)
        results.extend(dict(command=name, apiLevel=api, handler=handler, registration=registration)
                       for name, (handler, registration) in sorted(verified.items()))
        print(f"API {api}: {len(verified)} of {sum(map(len, names.values()))} candidates verified.", flush=True)
    if args.apply and results:
        for item in results:
            command, api = item["command"], item["apiLevel"]
            commands.setdefault(command, {})[api] = item["handler"]
            if item["registration"].split("#")[0] != item["handler"].split("#")[0]:
                catalog.setdefault("additionalSources", {}).setdefault(command, {}).setdefault(api, []).append(
                    {"role": "DISPATCHER", "url": item["registration"]}
                )
        write_json(path, catalog)
    write_json(args.work / "native-binder-report.json", results)
    print(dict(Counter(row["command"] for row in results)))


if __name__ == "__main__":
    main()
