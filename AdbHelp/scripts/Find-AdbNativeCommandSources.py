"""Verify captured shell commands against locally cached pinned AOSP archives."""

import argparse
from collections import defaultdict
from concurrent.futures import ThreadPoolExecutor
import json
from pathlib import Path
from AdbHelpMetadata import api_commands
import re
import tarfile
import tempfile
from urllib.request import urlopen
from zipfile import ZipFile


ROOT = Path(__file__).resolve().parents[1]
PREFIX = "https://android.googlesource.com/platform/"
PINNED = re.compile(r"(?:refs/tags/[^/]+|[a-f0-9]{40})")
ARCHIVES = {"frameworks-native": "frameworks/native", "frameworks-base": "frameworks/base",
            "frameworks-av": "frameworks/av", "system-core": "system/core",
            "system-logging": "system/logging", "development": "development"}
MAIN = re.compile(r"^\s*(?:public\s+static\s+void|int(?:\s+SQLITE_CDECL)?|auto|IntNative|fn)\s+main\s*\(")
APP_PROCESS = re.compile(r"^\s*exec\s+app_process(?:32|64)?\s+\S+\s+((?:\w+\.)+\w+)\s+")
SOURCE_ARCHIVES = (
    ("external/iproute2", "ip"), ("frameworks/native", "cmds"), ("frameworks/base", "cmds"),
    ("frameworks/av", "cmds"), ("system/core", "toolbox"), ("system/core", "logcat"),
    ("system/logging", "logcat"), ("system/core", "debuggerd"), ("system/core", "run-as"),
    ("system/core", "logwrapper"), ("development", "cmds/monkey"),
)


def read_files(path):
    with tarfile.open(path) as archive:
        return {entry.name: archive.extractfile(entry).read().decode("utf-8", errors="replace").splitlines()
                for entry in archive if entry.isfile() and
                (entry.name.endswith((".c", ".cpp", ".cc", ".h", ".java", ".mk", ".bp", ".sh", ".rs"))
                 or entry.name == "monkey"
                 or (entry.mode & 0o111 and "." not in Path(entry.name).name)
                 or ("/" in entry.name and entry.name.split("/")[-1] == entry.name.split("/")[-2]))}


def pinned(path):
    revision = path.read_text().strip()
    if not PINNED.fullmatch(revision):
        raise ValueError(f"Expected a pinned revision in {path}")
    return revision


def fetch_archives(work, commands):
    pattern = re.compile(r"/\+/(refs/tags/[^/]+|[a-f0-9]{40})/")

    def download(job):
        api, release, repo, subtree = job
        directory = work / api
        label = "ip" if repo == "external/iproute2" else f"{repo.replace('/', '-')}-{subtree.replace('/', '_')}"
        archive = directory / (label + ".tar.gz")
        ref_path = directory / "ip-revision" if label == "ip" else archive.with_suffix(".revision")
        if archive.is_file() and ref_path.is_file():
            return
        base = PREFIX + repo + "/"
        try:
            if release.startswith("refs/tags/") or repo == "frameworks/base":
                revision = release
            else:
                dispatcher = commands.get("shell dumpsys", {}).get(api, "")
                if repo == "frameworks/native" and pattern.search(dispatcher):
                    revision = pattern.search(dispatcher)[1]
                elif api == "36.1":
                    with urlopen(base + "+/refs/heads/android16-qpr2-release?format=JSON", timeout=10) as response:
                        revision = json.loads(response.read()[4:])["commit"]
                else:
                    return
            if not PINNED.fullmatch(revision):
                raise ValueError("AOSP did not return a pinned revision")
            with urlopen(base + f"+archive/{revision}/{subtree}.tar.gz", timeout=15) as response:
                payload = response.read()
            directory.mkdir(parents=True, exist_ok=True)
            archive.write_bytes(payload)
            ref_path.write_text(revision, encoding="utf-8")
        except (OSError, ValueError) as error:
            print(f"API {api} {repo}/{subtree}: {error}")

    jobs = []
    for api, reference in commands["shell am"].items():
        match = pattern.search(reference)
        if match:
            jobs.extend((api, match[1], repo, subtree) for repo, subtree in SOURCE_ARCHIVES)
    with ThreadPoolExecutor(max_workers=5) as pool:
        list(pool.map(download, jobs))


def line_for(lines, pattern):
    return next((i for i, line in enumerate(lines, 1) if pattern.search(line)), None)


def find_main(lines):
    for i, line in enumerate(lines, 1):
        if MAIN.match(line) or (i > 1 and re.match(r"^\s*main\s*\(", line)
                                and lines[i - 2].strip() in {"int", "auto", "IntNative"}):
            return i
    return None


def url(repository, revision, path, line):
    return f"{PREFIX}{repository}/+/{revision}/{path}#{line}"


def ip_routes(directory):
    archive = directory / "ip.tar.gz"
    if not archive.is_file():
        return {}
    files = read_files(archive)
    revision = pinned(directory / "ip-revision")
    build = "\n".join(files.get("Android.bp", []) + files.get("Android.mk", []))
    if not re.search(r'(?:name:\s*"ip"|LOCAL_MODULE\s*:?=\s*ip\b)', build):
        return {}
    dispatch = []
    for line, text in enumerate(files["ip.c"], 1):
        match = re.match(r'\s*\{\s*"([^"]+)"\s*,\s*(do_\w+)\s*\}', text)
        if match:
            dispatch.append((*match.groups(), line))
    targets = defaultdict(list)
    for path, lines in files.items():
        if path.endswith(".c"):
            for line, text in enumerate(lines, 1):
                match = re.match(r"int\s+(do_\w+)\s*\(", text)
                if match:
                    targets[match[1]].append(url("external/iproute2", revision, "ip/" + path, line))
    main = line_for(files["ip.c"], MAIN)
    return {"dispatch": dispatch, "targets": targets, "main": url("external/iproute2", revision, "ip/ip.c", main),
            "xfrm": "\n".join(files.get("ipxfrm.c", []))}


def resolve_ip(command, index):
    words = command.split()
    if len(words) == 2:
        return index["main"]
    match = next((item for item in index["dispatch"] if item[0].startswith(words[2])), None)
    if not match:
        return None
    target = match[1]
    if len(words) > 3:
        if words[2] != "xfrm" or len(words) != 4:
            return None
        child = re.escape(words[3])
        route = re.search(rf'matches\(\*argv, "{child}"\)[^;{{}}]*?return\s+(do_xfrm_\w+)\(', index["xfrm"])
        if not route:
            return None
        target = route[1]
    files = index["targets"].get(target, [])
    return files[0] if len(files) == 1 else None


def command_indexes(directory):
    candidates = defaultdict(set)
    delegates = defaultdict(set)
    lshal = {}
    svc = {}
    for filename in sorted(directory.glob("*.tar.gz")):
        repo = next((key for key in ARCHIVES if filename.name.startswith(key + "-")), None)
        if not repo:
            continue
        subtree = filename.name.removesuffix(".tar.gz")[len(repo) + 1:]
        revision = pinned(filename.with_suffix(".revision"))
        files = read_files(filename)
        if repo == "development" and subtree == "cmds_monkey":
            subtree = "cmds"
            files = {"monkey/" + path: lines for path, lines in files.items()}
        if subtree == "toolbox":
            makefile = "\n".join(files.get("Android.mk", []))
            groups = re.findall(r"^(?:OUR_TOOLS|TOOLS|ALL_TOOLS)\s*[:+]?=\s*\\\s*\n((?:[^\n]*\\\s*\n)*[^\n]*)", makefile, re.M)
            sources = {name + ".c" for name in re.findall(r"\b[\w-]+\b", "\n".join(groups))}
            blueprint = "\n".join(files.get("Android.bp", []))
            defaults = re.search(r'cc_defaults\s*\{\s*name:\s*"toolbox_binary_defaults",(.*?)^}', blueprint, re.M | re.S)
            if defaults and re.search(r'cc_binary\s*\{\s*name:\s*"toolbox",\s*defaults:\s*\["toolbox_binary_defaults"\]', blueprint):
                srcs = re.search(r"\bsrcs:\s*\[(.*?)\]", defaults[1], re.S)
                links = re.search(r"\bsymlinks:\s*\[(.*?)\]", defaults[1], re.S)
                if srcs and links:
                    names = set(re.findall(r'"([\w-]+)"', links[1]))
                    sources.update(path for path in re.findall(r'"([\w-]+\.c(?:pp)?)"', srcs[1]) if Path(path).stem in names)
            sources.update(path for path in files if path.count("/") == 1 and path in makefile
                           and path == f"{Path(path).stem}/{Path(path).name}" and Path(path).name in sources)
            for path in sources:
                name = Path(path).stem
                lines = files.get(path, [])
                symbol = re.escape(name) + r"_main\s*\("
                line = line_for(lines, re.compile(rf'^(?:extern "C"\s+)?(?:int|void)\s+{symbol}'))
                if not line:
                    line = next((i for i, row in enumerate(lines, 1) if i > 1 and re.match(rf'^{symbol}', row)
                                 and lines[i - 2].strip() in {"int", "void"}), None)
                if line:
                    candidates[name].add(url(ARCHIVES[repo], revision, f"toolbox/{path}", line))
            for names, paths in binary_builds(files):
                # Toolbox symlinks dispatch to separate applet entry points.
                add_unique_main(candidates, names[:1] if names[0] == "toolbox" else names,
                                paths, files, ARCHIVES[repo], revision, "toolbox")
            bsd_tools = re.search(r"^BSD_TOOLS\s*:=\s*(.*)$", makefile.replace("\\\n", " "), re.M)
            make_linked = bsd_tools and re.search(r"LOCAL_WHOLE_STATIC_LIBRARIES.*libtoolbox_.*\$\(BSD_TOOLS\)", makefile)
            if make_linked:
                for block in make_blocks(files):
                    tool = re.search(r"^\s*LOCAL_MODULE\s*:=\s*libtoolbox_(\w+)\s*$", block, re.M)
                    sources = re.search(r"^\s*LOCAL_SRC_FILES\s*:=\s*([^\n]+)", block, re.M)
                    if tool and sources and tool[1] in bsd_tools[1].split() and f"-Dmain={tool[1]}_main" in block:
                        add_unique_main(candidates, [tool[1]], sources[1].split(), files, ARCHIVES[repo], revision, "toolbox")
            if defaults or make_linked:
                libs = re.search(r"\bwhole_static_libs:\s*\[(.*?)\]", defaults[1], re.S) if defaults else None
                links = re.search(r"\bsymlinks:\s*\[(.*?)\]", defaults[1], re.S) if defaults else None
                for block in re.findall(r"^cc_library_static\s*\{(.*?)^}", blueprint, re.S | re.M):
                    tool = re.search(r'^    name:\s*"libtoolbox_(\w+)"', block, re.M)
                    srcs = re.search(r"^    srcs:\s*\[(.*?)\]", block, re.S | re.M)
                    if not (tool and srcs and f"-Dmain={tool[1]}_main" in block):
                        continue
                    soong_linked = libs and links and f'"libtoolbox_{tool[1]}"' in libs[1] and f'"{tool[1]}"' in links[1]
                    make_symlink = make_linked and tool[1] in bsd_tools[1].split() and re.search(
                        r"\$\(foreach\s+(\w+),\$\(ALL_TOOLS\),ln\s+-sf\s+toolbox\s+\$\(TARGET_OUT\)/bin/\$\(\1\)", makefile
                    )
                    if soong_linked or make_symlink:
                        paths = re.findall(r'"([^"\n]+)"', srcs[1])
                        add_unique_main(candidates, [tool[1]], paths, files, ARCHIVES[repo], revision, "toolbox")
            continue
        if subtree != "cmds":
            for names, paths in binary_builds(files):
                if names[0] == subtree:
                    add_unique_main(candidates, names, paths, files, ARCHIVES[repo], revision, subtree)
            build = "\n".join(files.get("Android.bp", []) + files.get("Android.mk", []))
            module = re.escape(subtree)
            if not re.search(rf'(?:name:\s*"{module}"|LOCAL_MODULE\s*:?=\s*{module}\b)', build):
                continue
            for path, lines in files.items():
                if "/" in path or Path(path).stem not in {subtree, subtree + "_main", "main"}:
                    continue
                main = line_for(lines, MAIN)
                if main:
                    candidates[subtree].add(url(ARCHIVES[repo], revision, f"{subtree}/{path}", main))
            continue
        if repo == "frameworks-native" and "lshal/Lshal.cpp" in files:
            dispatch = "\n".join(files["lshal/Lshal.cpp"])
            build = "\n".join(files.get("lshal/Android.bp", []))
            if re.search(r'name:\s*"lshal"', build):
                for name, klass in (("debug", "DebugCommand"), ("list", "ListCommand"), ("wait", "WaitCommand")):
                    path = f"lshal/{klass}.cpp"
                    handler = line_for(files.get(path, []), re.compile(rf"\b{klass}::(?:main|run)\s*\("))
                    definition = "\n".join(files.get(path, []))
                    named = re.search(rf'{klass}::(?:GetName|getName)\([^)]*\)[^{{]*\{{\s*return "{name}";', definition)
                    modern = named and re.search(rf"\b(?:make_unique<{klass}>|new {klass}\s*\()", dispatch)
                    legacy = re.search(rf'\bif\s*\(mCommand == "{name}"(?:\s*\|\|\s*mCommand == "")?\)\s*\{{\s*'
                                       rf'return {klass}\{{\*this\}}\.main\(mCommand, arg\);', dispatch)
                    if handler and (modern or legacy):
                        lshal[name] = url(ARCHIVES[repo], revision, "cmds/" + path, handler)
        if repo == "frameworks-base":
            svc_dir = "svc/src/com/android/commands/svc/"
            java = "\n".join(files.get(svc_dir + "Svc.java", []))
            table = re.search(r"Command\[\]\s+COMMANDS\s*=\s*new Command\[\]\s*\{([^}]+)\}", java)
            for klass in re.findall(r"\bnew (\w+)\(", table[1]) if table else ():
                path = svc_dir + klass + ".java"
                body = "\n".join(files.get(path, []))
                name = re.search(r'\bsuper\("([\w.-]+)"\);', body)
                handler = line_for(files.get(path, []), re.compile(r"\bvoid\s+run\s*\(String\[\]\s+args"))
                if name and handler:
                    svc[name[1]] = url(ARCHIVES[repo], revision, "cmds/" + path, handler)
            for script in ("svc/svc", "svc/svc.sh"):
                lines = files.get(script, [])
                for name in ("wifi", "data", "bluetooth"):
                    branch = line_for(lines, re.compile(rf'^if \[ "?x?\$1"? == "?x?{name}"? \]; then'))
                    if branch and any(f"usage: svc {name} " in line for line in lines):
                        svc[name] = url(ARCHIVES[repo], revision, "cmds/" + script, branch)
        if repo in {"frameworks-base", "development"}:
            for script, lines in files.items():
                folder, _, filename = script.rpartition("/")
                name = filename.removesuffix(".sh")
                if not folder:
                    continue
                build = "\n".join(files.get(folder + "/Android.bp", []) + files.get(folder + "/Android.mk", []))
                if not re.search(rf'(?:name:\s*"{re.escape(name)}"|LOCAL_MODULE\s*:?=\s*{re.escape(name)}\s*(?:\n|$))', build):
                    continue
                parent = folder.rsplit("/", 1)[-1]
                if name != parent:
                    # Separate shell launchers can share the Java module in their directory.
                    declared = (rf'\bsh_binary\s*\{{\s*name:\s*"{re.escape(name)}",\s*'
                                rf'src:\s*"{re.escape(filename)}",\s*\}}')
                    if not re.search(declared, build) or f"export CLASSPATH=/system/framework/{parent}.jar" not in lines:
                        continue
                launchers = {match[1] for line in lines if (match := APP_PROCESS.match(line))}
                if len(launchers) != 1:
                    continue
                relative = next(iter(launchers)).replace(".", "/") + ".java"
                targets = [(path, line_for(source, MAIN)) for path, source in files.items()
                           if path.startswith(folder + "/") and path.endswith("/" + relative)]
                for path, line in targets:
                    if line:
                        candidates[name].add(url(ARCHIVES[repo], revision, "cmds/" + path, line))
        for path, lines in files.items():
            if "/" not in path or set(path.split("/")) & {"test", "tests", "testdata"}:
                continue
            name = path.split("/")[0]
            build = "\n".join(files.get(name + "/Android.bp", []) + files.get(name + "/Android.mk", []))
            name_pattern = re.escape(name)
            if not re.search(rf'(?:name:\s*"{name_pattern}"|LOCAL_MODULE\s*:?=\s*{name_pattern}\s*(?:\n|$))', build):
                continue
            if Path(path).stem.startswith("test") and Path(path).stem != name:
                continue
            main = find_main(lines)
            if main:
                candidates[name].add(url(ARCHIVES[repo], revision, f"cmds/{path}", main))
            if path in (f"{name}/{name}", f"{name}/{name}.sh"):
                for i, text in enumerate(lines, 1):
                    match = re.fullmatch(r'\s*(?:exec\s+)?cmd\s+([\w.-]+)\s+(?:"\$@"|\$@)\s*', text)
                    if match:
                        delegates[name].add((match[1], url(ARCHIVES[repo], revision, f"cmds/{path}", i)))
    return candidates, delegates, lshal, svc


def make_blocks(files):
    make = "\n".join(files.get("Android.mk", [])).replace("\\\n", " ")
    return re.split(r"^\s*include\s+\$\(CLEAR_VARS\)", make, flags=re.M)


def make_terms(value, make):
    result = []
    for term in value.split():
        symbol = re.fullmatch(r"\$\((\w+)\)", term)
        if not symbol:
            result.append(term)
            continue
        bindings = re.findall(rf"^{re.escape(symbol[1])}\s*:=\s*([^\n]+)", make, re.M)
        if len(bindings) == 1:
            result.extend(bindings[0].split())
    return result


def binary_builds(files):
    blueprint = "\n".join(files.get("Android.bp", []))
    defaults = {}
    for block in re.findall(r"^(?:cc|rust)_defaults\s*\{(.*?)^}", blueprint, re.S | re.M):
        name = re.search(r'^    name:\s*"([\w.-]+)"', block, re.M)
        if name:
            defaults[name[1]] = block
    for block in re.findall(r"^(?:(?:art_)?cc_binary|rust_binary)\s*\{(.*?)^}", blueprint, re.S | re.M):
        name = re.search(r'^\s{4}name:\s*"([\w.-]+)"', block, re.M)
        sources = re.search(r"^\s{4}srcs:\s*\[(.*?)\]", block, re.S | re.M)
        android = re.search(r"^        android:\s*\{(?P<body>.*?)^        },", block, re.S | re.M)
        android_sources = re.search(r"^            srcs:\s*\[(.*?)\]", android[1], re.S | re.M) if android else None
        links = re.search(r"^\s{4}symlinks:\s*\[(.*?)\]", block, re.S | re.M)
        stem = re.search(r'^\s{4}stem:\s*"([\w.-]+)"', block, re.M)
        if not name or re.search(r"^    (?:installable|device_supported):\s*false\b", block, re.M):
            continue
        source_sets = [match[1] for match in (sources, android_sources) if match]
        link_sets = [links[1]] if links else []
        references = re.search(r"^    defaults:\s*\[(.*?)\]", block, re.S | re.M)
        if references:
            for key in re.findall(r'"([\w.-]+)"', references[1]):
                source_sets.extend(re.findall(r"^    srcs:\s*\[(.*?)\]", defaults.get(key, ""), re.S | re.M))
                link_sets.extend(re.findall(r"^    symlinks:\s*\[(.*?)\]", defaults.get(key, ""), re.S | re.M))
        if source_sets:
            aliases = re.findall(r'"([\w.-]+)"', "\n".join(link_sets))
            installed = stem[1] if stem else name[1]
            suffixes = re.findall(r'^        lib(?:32|64):\s*\{\s*suffix:\s*"(32|64)"', block, re.M)
            if suffixes and re.search(r'^    compile_multilib:\s*"both"', block, re.M):
                aliases.extend(installed + suffix for suffix in suffixes)
            yield [installed, *aliases], re.findall(r'"([^"\n]+)"', "\n".join(source_sets))
    make = "\n".join(files.get("Android.mk", [])).replace("\\\n", " ")
    for block in make_blocks(files):
        if not re.search(r"^\s*include\s+\$\(BUILD_EXECUTABLE\)", block, re.M):
            continue
        name = re.search(r"^\s*LOCAL_MODULE\s*:?=\s*([^\s\n]+)\s*$", block, re.M)
        sources = re.findall(r"^\s*LOCAL_SRC_FILES\s*[:+]?=\s*([^\n]+)", block, re.M)
        expanded = make_terms(name[1], make) if name else []
        if len(expanded) == 1 and sources and re.fullmatch(r"[\w.-]+", expanded[0]):
            installed = expanded[0]
            symlinks = re.search(rf"\$\(foreach\s+(\w+),([\w.\s-]+),ln\s+-sf\s+{re.escape(installed)}\s+\$\(TARGET_OUT\)/bin/\$\(\1\)", block)
            stems = [stem.replace("$(LOCAL_MODULE)", installed) for stem in
                     re.findall(r"^\s*LOCAL_MODULE_STEM_(?:32|64)\s*:?=\s*((?:\$\(LOCAL_MODULE\))?[\w.-]+)\s*$", block, re.M)]
            yield [installed, *stems, *(symlinks[2].split() if symlinks else [])], make_terms(" ".join(sources), make)
    art = set(re.findall(r"\$\(call build-art-executable,([\w.-]+),\$\((\w+)\),[^\n]*?,target,ndebug[,)]", make))
    if "include art/build/Android.executable.mk" in make:
        art.update(re.findall(r"\$\(call build-art-multi-executable,([\w.-]+),\$\((\w+)\),", make))
    for name, symbol in art:
        sources = re.search(rf"^{re.escape(symbol)}\s*:=\s*([^\n]+)", make, re.M)
        if sources:
            yield [name], sources[1].split()


def add_unique_main(candidates, names, paths, files, project, reference, subtree):
    entries = set()
    for path in paths:
        if path.endswith((".c", ".cpp", ".cc", ".rs")) and (entry := find_main(files.get(path, []))):
            entries.add(url(project, reference, "/".join(part for part in (subtree, path) if part), entry))
    if len(entries) == 1:
        for name in names:
            candidates[name].update(entries)


def java_launchers(files):
    blueprint = "\n".join(files.get("Android.bp", []))
    for kind, block in re.findall(r"^(java_binary|sh_binary)\s*\{(.*?)^}", blueprint, re.S | re.M):
        name = re.search(r'^    name:\s*"([\w.-]+)"', block, re.M)
        field = "wrapper" if kind == "java_binary" else "src"
        script = re.search(rf'^    {field}:\s*"([\w.-]+)"', block, re.M)
        if name and script:
            yield name[1], script[1]
    for block in make_blocks(files):
        if not (re.search(r"^\s*include\s+\$\(BUILD_PREBUILT\)", block, re.M)
                and re.search(r"^\s*LOCAL_MODULE_CLASS\s*:?=\s*EXECUTABLES\s*$", block, re.M)):
            continue
        name = re.search(r"^\s*LOCAL_MODULE\s*:?=\s*([\w.-]+)\s*$", block, re.M)
        script = re.search(r"^\s*LOCAL_SRC_FILES\s*:?=\s*([\w.-]+|\$\(LOCAL_MODULE\))\s*$", block, re.M)
        if name and script:
            yield name[1], script[1].replace("$(LOCAL_MODULE)", name[1])


def archived_launcher(archive, path):
    with tarfile.open(archive) as tar:
        try:
            member = tar.getmember(path)
        except KeyError:
            return []
        if not member.isfile() or member.size > 65536:
            return []
        return tar.extractfile(member).read().decode("utf-8", errors="replace").splitlines()


def utility_indexes(directory):
    candidates = defaultdict(set)
    for descriptor in sorted(directory.glob("*.tar.json")):
        details = json.loads(descriptor.read_bytes())
        repository, revision, subtree = (details[key] for key in ("repository", "reference", "path"))
        if (not PINNED.fullmatch(revision) or not re.fullmatch(r"[\w-]+(?:/[\w-]+)*", repository)
                or (subtree and (not re.fullmatch(r"[\w.-]+(?:/[\w.-]+)*", subtree)
                                 or {"..", "."} & set(subtree.split("/"))))):
            raise ValueError(f"Invalid source revision in {descriptor}")
        archive = descriptor.with_suffix(".gz")
        files = read_files(archive)
        if repository == "bionic" and subtree == "linker":
            build = "\n".join(files.get("Android.bp", []))
            linker = re.search(r'\bname:\s*"linker",(.*?)^}', build, re.S | re.M)
            combined = linker[1] if linker else ""
            defaults = re.search(r'^cc_defaults\s*\{\s*name:\s*"linker_binary_defaults",(.*?)^}', build, re.S | re.M)
            if defaults and '"linker_binary_defaults"' in combined:
                combined += defaults[1]
            if linker and re.search(r'\blib64:\s*\{[^{}]*\bsuffix:\s*"64"', combined) and "linker_main.cpp" in build:
                source = files.get("linker_main.cpp", [])
                main = line_for(source, re.compile(r'^extern "C".*\b__linker_init\('))
                if main:
                    link = url(repository, revision, "linker/linker_main.cpp", main)
                    candidates["linker64"].add(link)
                    both = 'compile_multilib: "both"' in combined
                    help_text = any('"Usage: %s ' in line for line in source)
                    if both and help_text:
                        candidates["linker"].add(link)
                    if (re.search(r'\bsymlinks:\s*\["linker_asan"\]', combined)
                            and ("linker[_asan][64]" in build or (both and help_text))):
                        candidates["linker_asan64"].add(link)
        if repository == "external/mksh" and not subtree:
            build = "\n".join(files.get("Android.bp", []) + files.get("Android.mk", []))
            dispatch = "\n".join(files.get("src/funcs.c", []))
            if re.search(r'(?:name:\s*"sh"|LOCAL_MODULE\s*:?=\s*sh\b)', build):
                for name, function in (("echo", "print"), ("false", "false"), ("test", "test"), ("true", "true")):
                    if re.search(rf'\{{(?:"[+=*]*{name}"|T{name}),\s*c_{function}\}}', dispatch):
                        entry = line_for(files["src/funcs.c"], re.compile(rf"^c_{function}\("))
                        if entry:
                            candidates[name].add(url(repository, revision, "src/funcs.c", entry))
                if re.search(r'\{"ulimit",\s*c_ulimit\}', dispatch):
                    for path in ("src/funcs.c", "src/ulimit.c"):
                        lines = files.get(path, [])
                        entry = line_for(lines, re.compile(r"^c_ulimit\(const char \*\*wp\)"))
                        if entry and any('"usage: ulimit [-%s] [value]"' in line for line in lines[entry:entry + 40]):
                            candidates["ulimit"].add(url(repository, revision, path, entry))
        nested = {path.rsplit("/", 1)[0] for path in files if path.endswith(("/Android.bp", "/Android.mk"))
                  and not set(path.split("/")) & {"test", "tests", "testdata"}}
        for folder in ["", *sorted(nested)]:
            prefix = folder + "/" if folder else ""
            scoped = {path.removeprefix(prefix): text for path, text in files.items() if path.startswith(prefix)} if folder else files
            scope = "/".join(part for part in (subtree, folder) if part)
            for names, paths in binary_builds(scoped):
                add_unique_main(candidates, names, paths, scoped, repository, revision, scope)
            for name, script in java_launchers(scoped):
                lines = scoped.get(script) or archived_launcher(archive, prefix + script)
                targets = {match[1] for line in lines if (match := APP_PROCESS.match(line))}
                if len(targets) != 1:
                    continue
                relative = next(iter(targets)).replace(".", "/") + ".java"
                for path, source in scoped.items():
                    if path.endswith("/" + relative) and (entry := find_main(source)):
                        candidates[name].add(url(repository, revision, "/".join(p for p in (scope, path) if p), entry))
    return candidates


def captured_mksh_usage(profile, entry):
    archive = profile.with_name("captures.zip")
    document = entry.get("document")
    if not archive.is_file() or not document:
        return False
    with ZipFile(archive) as captures:
        comparison = [name for name in captures.namelist() if name == document or name.endswith("/" + document)]
        return len(comparison) == 1 and re.fullmatch(rb"usage: ulimit \[-[A-Za-z]+\] \[value\]\s*", captures.read(comparison[0])) is not None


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
    parser.add_argument("--utility-work", type=Path, help="Read optional utility archives and their pinned descriptors")
    parser.add_argument("--fetch", action="store_true", help="Download missing pinned archives")
    parser.add_argument("--apply", action="store_true")
    args = parser.parse_args()
    catalog_path = ROOT / "references/AdbCommandSources.json"
    catalog = json.loads(catalog_path.read_bytes())
    commands = catalog["commands"]
    args.work.mkdir(parents=True, exist_ok=True)
    if args.fetch:
        fetch_archives(args.work, commands)
    indexes = {}
    rows = {}
    for file in sorted((ROOT / "cache/generation").glob("api-*/*/api-*.json")):
        data = json.loads(file.read_bytes())
        api = data["apiLevel"]
        if api not in indexes:
            directory = args.work / api
            candidates, delegates, lshal, svc = command_indexes(directory)
            if args.utility_work:
                for name, sources in utility_indexes(args.utility_work / api).items():
                    candidates[name].update(sources)
            indexes[api] = candidates, delegates, lshal, svc, ip_routes(directory)
        candidates, delegates, lshal, svc, ip = indexes[api]
        for command, entry in api_commands(data["commands"]).items():
            if not (entry.get("hasHelp") or entry["status"] == "VALID_NO_HELP") or api in commands.get(command, {}):
                continue
            source = None
            extra = []
            if ip and (command == "shell ip" or command.startswith("shell ip ")):
                source = resolve_ip(command, ip)
                if source and command != "shell ip":
                    extra = [dict(role="DISPATCHER", url=ip["main"])]
            elif command.startswith("shell lshal "):
                source = lshal.get(command.removeprefix("shell lshal "))
            elif command.startswith("shell svc "):
                source = svc.get(command.removeprefix("shell svc "))
            elif command.startswith("shell ") and command.count(" ") == 1:
                name = command.removeprefix("shell ")
                wrappers = delegates.get(name, set())
                if len(wrappers) == 1:
                    service, wrapper = next(iter(wrappers))
                    source = commands.get("shell cmd " + service, {}).get(api)
                    if source:
                        extra = [dict(role="ENTRY_POINT", url=wrapper)]
                elif len(candidates.get(name, ())) == 1:
                    source = next(iter(candidates[name]))
                    if "/external/mksh/" in source:
                        if name == "ulimit" and not captured_mksh_usage(file, entry):
                            source = None
                        elif name in {"echo", "false", "test", "true"} and entry["status"] != "VALID_NO_HELP":
                            source = None
                    elif "/bionic/" in source and name in {"linker", "linker_asan64"}:
                        with ZipFile(file.with_name("captures.zip")) as archive:
                            path = f".raw-adb-help/{api}/" + entry["document"]
                            help_text = archive.read(path) if entry.get("hasHelp") and path in archive.namelist() else b""
                        if not (help_text.startswith(f"Usage: {name} ".encode())
                                and b"PT_INTERP of a dynamic executable" in help_text):
                            source = None
            if source:
                rows[(command, api)] = dict(command=command, apiLevel=api, url=source, additional=extra)
    if args.apply and rows:
        for (command, api), row in rows.items():
            commands.setdefault(command, {})[api] = row["url"]
            if row["additional"]:
                catalog.setdefault("additionalSources", {}).setdefault(command, {}).setdefault(api, []).extend(row["additional"])
        write_json(catalog_path, catalog)
    write_json(args.work / "native-report.json", list(rows.values()))
    print(f"{len(rows)} verified mappings for {len({command for command, _ in rows})} commands.")


if __name__ == "__main__":
    main()
