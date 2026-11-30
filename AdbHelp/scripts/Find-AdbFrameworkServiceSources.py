"""Match saved cmd and dumpsys observations to registered AOSP Java Binder classes."""

import argparse
import base64
from collections import Counter, defaultdict
from concurrent.futures import ThreadPoolExecutor
from dataclasses import dataclass, field
import json
from pathlib import Path
from AdbHelpMetadata import api_commands
import re
import tarfile
import tempfile
from urllib.request import urlopen
from xml.etree import ElementTree


ROOT = Path(__file__).resolve().parents[1]
BASE = "https://android.googlesource.com/platform/frameworks/base/+/"
PINNED = re.compile(r"(?:refs/tags/[^/]+|[a-f0-9]{40})")
SOURCE_ROOTS = (
    "services/core/java/com/android/server", "services/java/com/android/server",
    "apex/jobscheduler/service/java/com/android/server", "services/autofill/java/com/android/server",
    "cmds/ime", "services/voiceinteraction/java/com/android/server/soundtrigger",
    "services/devicepolicy/java/com/android/server/devicepolicy",
    "services/backup/java/com/android/server/backup", "services/midi/java/com/android/server/midi",
)
LEXICAL = re.compile(r'"(?:\\.|[^"\\])*"|\'(?:\\.|[^\'\\])*\'|//[^\n]*|/\*.*?\*/', re.S)
CLASS = re.compile(r"\bclass\s+(\w+)(?:\s*<[^{}]*?>)?[^;{}]*?\{")
INSTANCE = re.compile(r"\b(?:\w+\s*\.\s*)?new\s+([\w.]+)\s*\(")
REGISTRATION = re.compile(
    r'\b(?:ServiceManager\s*\.\s*addService|publishBinderService)\s*\(\s*'
    r'("[\w.-]+"|[\w.]+)\s*,\s*'
)
METHOD = re.compile(
    r"\b(?:public|protected)\s+(?:(?:final|synchronized)\s+)*(void\s+(?:dump|onShellCommand)|int\s+handleShellCommand)"
    r"\s*\(([^{};]*)\)\s*(?:throws\s+[\w.,\s]+)?\s*\{"
)
KOTLIN_METHOD = re.compile(r"\boverride\s+fun\s+(dump|onShellCommand|handleShellCommand)\s*\(([^;{}]*)\)"
                           r"\s*(?::\s*(?:Int|Unit)\s*)?(?:\{|=)")
STRING_CONSTANT = re.compile(r'\b(?:static\s+final|final\s+static)\s+String\s+(\w+)\s*=\s*"([\w.-]+)"\s*;')
STRING_REFERENCE = re.compile(r"\b(?:static\s+final|final\s+static)\s+String\s+(\w+)\s*=\s*(\w+\.\w+)\s*;")
CONSTANT_FILES = (
    "core/java/android/content/Context.java", "core/java/android/content/ContentResolver.java",
    "core/java/android/service/dreams/DreamService.java",
    "core/java/android/app/time/LocationTimeZoneManager.java",
    "core/java/android/os/TelephonyServiceManager.java",
    "core/java/android/os/BatteryStats.java", "core/java/android/bluetooth/BluetoothAdapter.java",
    "core/java/com/android/internal/app/procstats/ProcessStats.java",
    "core/java/android/app/sdksandbox/SdkSandboxManager.java",
    "core/java/android/net/metrics/IpConnectivityLog.java",
    "core/java/android/net/thread/ThreadNetworkManager.java",
    "adservices/framework/java/android/app/adservices/AdServicesManager.java",
)
TELEPHONY_GETTER = (
    r"TelephonyFrameworkInitializer\s*\.\s*getTelephonyServiceManager\(\s*\)\s*\.\s*(\w+)\(\s*\)"
)
DEVICE_POLICY_CONFIG = "core/res/res/values/config.xml"
SOURCE_STATES = {"VALID", "VALID_WITH_DIAGNOSTICS", "VALID_NO_HELP", "REGISTERED_NO_OUTPUT"}


def mask(text, comments_only=False):
    def replace(match):
        if comments_only and not match[0].startswith("/"):
            return match[0]
        return re.sub(r"[^\n]", " ", match[0])
    return LEXICAL.sub(replace, text)


def balanced(text):
    pairs, stack = {}, []
    for match in re.finditer(r"[{}()]", text):
        item = match[0]
        if item in "{(":
            stack.append((item, match.start()))
        elif stack and stack[-1][0] == ("{" if item == "}" else "("):
            pairs[stack.pop()[1]] = match.start()
    return pairs


@dataclass(eq=False)
class JavaClass:
    name: str
    path: str
    start: int
    end: int
    callbacks: dict
    named: bool = True
    base: str | None = None
    factories: set = field(default_factory=set)


def enclosing(classes, position):
    return max((c for c in classes if c.start < position < c.end),
               key=lambda item: item.start, default=None)


def enclosing_scopes(classes, position):
    return sorted((c for c in classes if c.start < position < c.end), key=lambda item: -item.start)


def inspect_file(path, text):
    code = mask(text)
    pairs = balanced(code)
    classes = []
    for match in CLASS.finditer(code):
        start = match.end() - 1
        if start in pairs:
            parent = re.match(r"class\s+\w+\s+extends\s+([\w.]+)", match[0])
            base = parent[1].split(".")[-1] if parent else None
            classes.append(JavaClass(match[1], path, start, pairs[start], {}, base=base))
    for match in INSTANCE.finditer(code):
        end = pairs.get(match.end() - 1)
        if end is None:
            continue
        body = re.match(r"\s*\{", code[end + 1:])
        if body:
            start = end + body.end()
            if start in pairs:
                classes.append(JavaClass(match[1], path, start, pairs[start], {}, named=False,
                                         base=match[1].split(".")[-1]))
    for match in METHOD.finditer(code):
        owner = enclosing(classes, match.start())
        if not owner:
            continue
        kind = match[1].split()[-1]
        params = match[2]
        arg_array = re.search(r"\bString\s*\[\s*\]", params)
        if not arg_array:
            continue
        if kind == "dump":
            if "FileDescriptor" not in params or "PrintWriter" not in params:
                continue
            command = "dumpsys"
        else:
            if "FileDescriptor" not in params:
                continue
            command = "cmd"
        owner.callbacks.setdefault(command, []).append(text.count("\n", 0, match.start()) + 1)
    if path.endswith(".kt"):
        for match in KOTLIN_METHOD.finditer(code):
            owner = enclosing(classes, match.start())
            params = match[2]
            if not owner or "FileDescriptor" not in params or not re.search(r"\bArray\s*<\s*(?:out\s+)?String", params):
                continue
            command = "dumpsys" if match[1] == "dump" else "cmd"
            if command == "cmd" or "PrintWriter" in params:
                owner.callbacks.setdefault(command, []).append(text.count("\n", 0, match.start()) + 1)
    overloads = defaultdict(list)
    for match in re.finditer(r"\bstatic\s+(\w+)\s+(create|make)\s*\(", code):
        owner = enclosing(classes, match.start())
        end = pairs.get(match.end() - 1)
        if not owner or owner.name != match[1] or end is None:
            continue
        outcomes = overloads[(owner, match[2])]
        outcomes.append("unresolved")
        body = re.match(r"\s*(?:throws\s+[\w.,\s]+)?\s*\{", code[end + 1:])
        if not body or (start := end + body.end()) not in pairs:
            continue
        statement = code[start + 1:pairs[start]]
        returns = re.findall(r"\breturn\s+([^;]+);", statement)
        if len(returns) != 1:
            continue
        name = re.escape(owner.name)
        if re.match(rf"new\s+{name}\s*\(", returns[0]):
            outcomes[-1] = "constructor"
        elif re.match(rf"{match[2]}\s*\(", returns[0]):
            outcomes[-1] = "delegates"
        elif re.fullmatch(r"\w+", returns[0]):
            variable = re.escape(returns[0])
            assignments = list(re.finditer(rf"\b{variable}\s*=\s*(?![=])", statement))
            if len(assignments) == 1 and re.match(rf"new\s+{name}\s*\(", statement[assignments[0].end():]):
                outcomes[-1] = "constructor"
    for (owner, name), outcomes in overloads.items():
        if "constructor" in outcomes and "unresolved" not in outcomes:
            owner.factories.add(name)
    return code, pairs, classes


def resolve_instance(code, path_classes, globally_named, start, pairs):
    match = INSTANCE.match(code, start)
    method = None
    if match:
        end = pairs.get(match.end() - 1)
        if end is None:
            return None
        body = re.match(r"\s*\{", code[end + 1:])
        if body:
            offset = end + body.end()
            return next((c for c in path_classes if c.start == offset and not c.named), None)
        name = match[1].split(".")[-1]
    else:
        factory = re.match(r"(\w+)\.(create|make|main)\s*\(", code[start:])
        if factory is None:
            local = re.match(r"(?:this\.)?((?:get|create|make)\w+)\s*\((\s*\w+(?:\s*,\s*\w+)*\s*|\s*)\)", code[start:])
            if not local:
                return None
            scope = enclosing(path_classes, start)
            argc = len(local[2].split(",")) if local[2].strip() else 0
            definitions = [item for item in re.finditer(rf"\b{local[1]}\s*\(([^()]*)\)\s*\{{", code)
                           if enclosing(path_classes, item.start()) is scope
                           and (len(item[1].split(",")) if item[1].strip() else 0) == argc]
            if len(definitions) != 1 or (end := pairs.get(definitions[0].end() - 1)) is None:
                return None
            body = definitions[0].end()
            returns = [item for item in re.compile(r"\breturn\s+").finditer(code, body, end)
                       if enclosing(path_classes, item.start()) is scope and not re.match(r"null\s*;", code[item.end():end])]
            if len(returns) == 1 and re.match(r"(?:new\s+|\w+\.(?:create|make)\s*\()", code[returns[0].end():end]):
                return resolve_instance(code, path_classes, globally_named, returns[0].end(), pairs)
            return None
        name, method = factory.groups()
    local = [c for c in path_classes if c.named and c.name == name]
    matches = local or globally_named.get(name, ())
    if len(matches) == 1 and (not method or method in matches[0].factories
                              or (name, method) == ("WindowManagerService", "main")):
        return matches[0]
    return None


def resolve_lifecycle_assignment(code, classes, by_name, scope, assignment, pairs):
    # A context-only constructor can provide the concrete Binder to a testable overload.
    if scope.base != "SystemService":
        return None
    owner = re.escape(scope.name)
    forwarding = re.compile(
        rf"\bpublic\s+{owner}\s*\(\s*Context\s+(\w+)\s*\)\s*\{{\s*"
        rf"this\(\s*(?:\1|\w+\.\w+\(\s*\1\s*\))\s*,\s*(?=new\s+(\w+)\s*\()"
    )
    forwards = []
    for match in forwarding.finditer(code, scope.start, scope.end):
        instance = INSTANCE.match(code, match.end())
        end = pairs.get(instance.end() - 1) if instance else None
        if (end is not None and re.match(r"\s*\)\s*;\s*\}", code[end + 1:])
                and enclosing(classes, match.start()) is scope):
            forwards.append(match)
    if len(forwards) != 1:
        return None
    match = forwards[0]
    overload = re.compile(
        rf"\b{owner}\s*\(\s*Context\s+\w+\s*,\s*(?:@\w+\s+)*"
        rf"{re.escape(match[2])}\s+(\w+)\s*\)\s*\{{"
    )
    for constructor in overload.finditer(code, scope.start, assignment.start()):
        end = pairs.get(constructor.end() - 1, constructor.end())
        if (assignment.end() < end and enclosing(classes, constructor.start()) is scope
                and re.match(rf"{re.escape(constructor[1])}\s*;", code[assignment.end():end])):
            return resolve_instance(code, classes, by_name, match.end(), pairs)
    return None


def resolve_binding(code, path_classes, by_name, start, pairs):
    position = start
    if re.match(r"(?:this|(?:this\.)?asBinder\(\s*\))\s*[,)]", code[position:]):
        return enclosing(path_classes, position)
    direct = resolve_instance(code, path_classes, by_name, position, pairs)
    if direct:
        return direct
    symbol = re.match(r"(?:this\.)?(\w+)\s*(?=[,)])", code[position:])
    if not symbol:
        return None
    assignments = list(re.finditer(rf"\b{re.escape(symbol[1])}\s*=\s*(?![=])", code))
    prior = next((item for item in reversed(assignments) if item.end() < start), None)
    if prior and enclosing(path_classes, prior.start()) is enclosing(path_classes, start):
        constructor = INSTANCE.match(code, prior.end())
        closer = pairs.get(constructor.end() - 1) if constructor else None
        if closer is not None and re.fullmatch(r"\s*;\s*(?:ServiceManager\s*\.\s*addService|publishBinderService)"
                                               r"\s*\([^,]+,\s*", code[closer + 1:start]):
            direct = resolve_instance(code, path_classes, by_name, prior.end(), pairs)
            if direct:
                return direct
    scopes = enclosing_scopes(path_classes, start)
    for scope in scopes:
        scoped = [item for item in assignments if enclosing(path_classes, item.start()) is scope]
        if scoped:
            test_constructors = []
            pattern = (rf"@VisibleForTesting(?:\([^)]*\))?\s+(?:(?:public|protected|private)\s+)?"
                       rf"{re.escape(scope.name)}\s*\([^,)]*,[^)]*\)\s*\{{")
            forwards = re.compile(rf"\b{re.escape(scope.name)}\s*\([^)]*\)\s*\{{\s*this\(")
            if not forwards.search(code, scope.start, scope.end):
                for constructor in re.compile(pattern).finditer(code, scope.start, scope.end):
                    if constructor.end() - 1 in pairs:
                        test_constructors.append((constructor.end() - 1, pairs[constructor.end() - 1]))
            assignments = [item for item in scoped if not any(low < item.start() < high for low, high in test_constructors)]
            break
    else:
        return None
    resolved = set()
    for assignment in assignments:
        position = assignment.end()
        if re.match(r"null\s*;", code[position:]):
            continue
        target = resolve_instance(code, path_classes, by_name, position, pairs)
        if target is None and len(assignments) == 1:
            target = resolve_lifecycle_assignment(code, path_classes, by_name, scope, assignment, pairs)
        if target is None:
            return None
        resolved.add(target)
    return next(iter(resolved)) if len(resolved) == 1 else None


def actual_callback(owner, command, classes):
    visited = set()
    while owner and owner not in visited:
        visited.add(owner)
        if spans := owner.callbacks.get(command):
            return f"{owner.path}#{spans[0]}" if len(spans) == 1 else None
        if not owner.base or owner.base in {"Binder", "Stub", "Object"}:
            return None
        candidates = classes.get(owner.base, ())
        local = [item for item in candidates if item.path == owner.path]
        matches = local or candidates
        owner = matches[0] if len(matches) == 1 else None
    return None


def aliases(directory):
    names = {}
    references = {}
    for filename in CONSTANT_FILES:
        source = directory / Path(filename).name
        if not source.is_file():
            continue
        scope = source.stem
        text = mask(source.read_text(encoding="utf-8"), comments_only=True)
        for key, value in STRING_CONSTANT.findall(text):
            names[scope + "." + key] = value
        for key, value in STRING_REFERENCE.findall(text):
            references[scope + "." + key] = value
    for alias, target in references.items():
        if target in names:
            names[alias] = names[target]
    return names


def service_name(token, names, code, local_names):
    if token.startswith('"'):
        return token.strip('"')
    if token in names:
        return names[token]
    if token in local_names and len(local_names[token]) == 1:
        return next(iter(local_names[token]))
    if "." not in token:
        imports = re.findall(rf"\bimport\s+static\s+[\w.]+\.(\w+)\.{re.escape(token)}\s*;", code)
        if len(imports) == 1:
            return names.get(imports[0] + "." + token)
    return None


def telephony_services(directory, names):
    path = directory / "TelephonyServiceManager.java"
    if not path.is_file():
        return {}
    text = path.read_text(encoding="utf-8")
    code = mask(text)
    if not re.search(r"\bvoid register\s*\([^)]*\)\s*\{\s*ServiceManager\.addService\(mServiceName, service\);", code):
        return {}
    definitions = re.findall(r'\bServiceRegisterer\s+(\w+)\(\)\s*\{\s*return new ServiceRegisterer\(("[\w.-]+"|[\w.]+)\);',
                             mask(text, comments_only=True))
    return {method: service_name(token, names, code, {}) for method, token in definitions}


def telephony_registrations(code, classes, aliases):
    for match in re.finditer(TELEPHONY_GETTER + r"\s*\.\s*register\s*\(\s*", code):
        if service := aliases.get(match[1]):
            yield service, match.start(), match.end()
    for match in re.finditer(r"\b(\w+)\s*\.\s*register\s*\(\s*", code):
        receiver = re.escape(match[1])
        owner = enclosing(classes, match.start())
        assignments = [row for row in re.finditer(rf"\b{receiver}\s*=\s*(?![=])", code[:match.start()])
                       if enclosing(classes, row.start()) is owner]
        if len(assignments) != 1:
            continue
        origin = re.match(TELEPHONY_GETTER + r"\s*;", code[assignments[0].end():])
        if origin and (service := aliases.get(origin[1])):
            yield service, match.start(), match.end()


def source_archives(directory, revision):
    for root in SOURCE_ROOTS:
        archive = directory / (root.replace("/", "-") + ".tar.gz")
        if archive.is_file():
            yield archive, BASE + revision + "/" + root
    module_folder = directory / "modules"
    for descriptor in sorted(module_folder.glob("*.json")):
        item = json.loads(descriptor.read_bytes())
        repository, ref, subtree, archive = (item[key] for key in ("repository", "reference", "path", "archive"))
        valid_path = r"[\w.-]+(?:/[\w.-]+)*"
        if (not PINNED.fullmatch(ref) or not re.fullmatch(valid_path, repository)
                or not re.fullmatch(valid_path, subtree) or Path(archive).name != archive
                or {"..", "."} & set((repository + "/" + subtree).split("/"))):
            raise ValueError(f"Invalid source archive descriptor: {descriptor}")
        prefix = f"https://android.googlesource.com/platform/{repository}/+/{ref}/{subtree}"
        yield module_folder / archive, prefix


def telecom_binding(loader, registration, module):
    required = {"components/TelecomService.java", "TelecomSystem.java", "TelecomServiceImpl.java"}
    if not required <= module.keys():
        return None
    if '"com.android.server.telecom.components.TelecomService"' not in loader:
        return None
    caller = mask(loader)
    if not re.match(r"(?:service\b|telecomService\.asBinder\(\))\s*[,)]", caller[registration:]):
        return None
    if not re.search(r"\bonServiceConnected\s*\([^)]*,\s*IBinder\s+service\)", caller):
        return None
    if caller[registration:].startswith("telecomService") and not re.search(
        r"\btelecomService\s*=\s*telecomLoader\.createTelecomService\(", caller
    ):
        return None
    _, component = module["components/TelecomService.java"]
    _, system = module["TelecomSystem.java"]
    path, implementation = module["TelecomServiceImpl.java"]
    if not re.search(r"\breturn getTelecomSystem\(\)\.getTelecomServiceImpl\(\)\.getBinder\(\);", mask(component)):
        return None
    system = mask(system)
    if not (re.search(r"\bmTelecomServiceImpl\s*=\s*new TelecomServiceImpl\(", system)
            and re.search(r"\bgetTelecomServiceImpl\(\)\s*\{\s*return mTelecomServiceImpl;", system)):
        return None
    code, pairs, classes = inspect_file(path, implementation)
    if not re.search(r"\bgetBinder\(\)\s*\{\s*return mBinderImpl;", code):
        return None
    allocation = re.search(r"\bmBinderImpl\s*=\s*(?=new ITelecomService\.Stub\()", code)
    return resolve_instance(code, classes, {}, allocation.end(), pairs) if allocation else None


def network_binding(service, registrar, position, implementations):
    if not re.match(r"service\s*,", mask(registrar)[position:]):
        return None
    if service == "network_stack":
        if "INetworkStackConnector.class.getName()" not in mask(registrar):
            return None
        connector, field = "NetworkStackConnector", "sConnector"
        bind = r"\bonBind\([^)]*\)\s*\{\s*return makeConnector\(this\);"
    else:
        if not ('"android.net.ITetheringConnector"' in registrar and "startModuleService" in mask(registrar)):
            return None
        connector, field = "TetheringConnector", "mConnector"
        bind = r"\bonBind\([^)]*\)\s*\{\s*return mConnector;"
    owners = []
    for path, text in implementations.items():
        code, pairs, classes = inspect_file(path, text)
        if not re.search(bind, code) or not re.search(rf"\bclass {connector}\s+extends I{connector}\.Stub\b", code):
            continue
        assignments = list(re.finditer(rf"\b{field}\s*=\s*(?=new {connector}\()", code))
        if len(assignments) != 1:
            continue
        if service == "network_stack" and not re.search(r"\breturn sConnector;", code):
            continue
        owner = resolve_instance(code, classes, {}, assignments[0].end(), pairs)
        if owner:
            owners.append(owner)
    return owners[0] if len(owners) == 1 else None


def framework_config(directory):
    path = directory / Path(DEVICE_POLICY_CONFIG).name
    if not path.is_file():
        return {}
    return {item.get("name"): (item.text or "").strip() for item in ElementTree.parse(path).findall("./string")}


def device_policy_binding(code, classes, position):
    if not re.match(r"mService\s*[,)]", code[position:]):
        return None
    allocation = re.search(
        r"\b(\w+)\s*=\s*context\.getResources\(\)\s*\.getString\("
        r"R\.string\.config_deviceSpecificDevicePolicyManagerService\);\s*"
        r"if\s*\(TextUtils\.isEmpty\(\1\)\)\s*\{\s*(?:mService\s*=\s*new DevicePolicyManagerService\("
        r"|\1\s*=\s*DevicePolicyManagerService\.class\.getName\(\);\s*\}\s*try\s*\{"
        r"\s*Class<\?>\s+(\w+)\s*=\s*Class\.forName\(\1\);"
        r"\s*Constructor<\?>\s+(\w+)\s*=\s*\2\.getConstructor\(Context\.class\);"
        r"\s*mService\s*=\s*\(BaseIDevicePolicyManager\)\s*\3\.newInstance\(context\);)", code,
    )
    if allocation and enclosing(classes, allocation.start()) is enclosing(classes, position):
        for item in classes:
            if item.named and item.name == "DevicePolicyManagerService":
                return item
    return None


def wallpaper_binding(code, classes, position):
    if not re.match(r"mService\s*[,)]", code[position:]):
        return None
    route = re.search(r"\b(\w+)\s*=\s*[^;]*Class\.forName\([^;]*R\.string\.config_wallpaperManagerServiceName\)\);"
                      r"\s*mService\s*=\s*\1\.getConstructor\(Context\.class\)\.newInstance\(getContext\(\)\);", code)
    if route and enclosing(classes, route.start()) is enclosing(classes, position):
        return next((item for item in classes if item.named and item.name == "WallpaperManagerService"), None)
    return None


def injected_registrations(code, classes, names):
    method = re.search(r"\bvoid publishBinderService\((\w+)\s+(\w+),\s*[\w.]+\s+(\w+)\)\s*\{"
                       r'\s*\2\.publishBinderService\(("[\w.-]+"|[\w.]+),\s*\3\);', code)
    if not method or not (service := service_name(method[4], names, code, {})):
        return
    injector = enclosing(classes, method.start())
    if not injector or injector.name != "Injector":
        return
    constructor = rf"\bpublic {method[1]}\(Context context\)\s*\{{\s*this\(context,\s*new Injector\(\)"
    if not re.search(constructor, code):
        return
    for match in re.finditer(r"\bmInjector\.publishBinderService\(this,\s*", code):
        owner = enclosing(classes, match.start())
        if owner and owner.name == method[1]:
            yield service, match.start(), match.end()


def backup_registration(code, classes):
    if not re.search(r"\bLifecycle\(Context context\)\s*\{\s*this\(context, new BackupManagerService\(context\)\);", code):
        return None
    assignment = re.search(r"\bLifecycle\(Context context, BackupManagerService (\w+)\)\s*\{\s*"
                           r"super\(context\);\s*(sInstance|mBackupManagerService)\s*=\s*\1;", code)
    if not assignment:
        return None
    if not re.search(r"\bvoid publishService\(String name, IBinder service\)\s*\{\s*publishBinderService\(name, service\);", code):
        return None
    instance = "BackupManagerService\\.sInstance" if assignment[2] == "sInstance" else "mBackupManagerService"
    call = re.search(rf"\bpublishService\(Context\.BACKUP_SERVICE,\s*{instance}\);", code)
    owner = next((item for item in classes if item.named and item.name == "BackupManagerService"), None)
    return (call.start(), owner) if call and owner else None


def bluetooth_routes(files, names):
    if "BluetoothService.kt" not in files:
        return
    source, text = files["BluetoothService.kt"]
    code = mask(text)
    direct = re.search(r"\bpublishBinderService\(\s*SERVICE_NAME,\s*ServerBinder\(", code)
    if direct and 'const val SERVICE_NAME = "bluetooth_manager"' in mask(text, comments_only=True) and "ServerBinder.kt" in files:
        path, binder = files["ServerBinder.kt"]
        for command, name in (("cmd", "handleShellCommand"), ("dumpsys", "dump")):
            matches = list(re.finditer(rf"\boverride fun {name}\s*\(([^)]*)\)\s*(?::\s*\w+\s*)?\{{", mask(binder)))
            if len(matches) == 1 and "FileDescriptor" in matches[0][1]:
                yield command, f"{path}#{binder.count(chr(10), 0, matches[0].start()) + 1}", f"{source}#{text.count(chr(10), 0, direct.start()) + 1}"
        return
    route = re.search(r"\bpublishBinderService\(\s*BluetoothAdapter\.BLUETOOTH_MANAGER_SERVICE,\s*"
                      r"mBluetoothManagerService(\.getBinder\(\))?\s*[,)]", code)
    if not route or names.get("BluetoothAdapter.BLUETOOTH_MANAGER_SERVICE") != "bluetooth_manager":
        return
    if not re.search(r"\bmBluetoothManagerService\s*=\s*BluetoothManagerService\(", code) or "BluetoothManagerService.java" not in files:
        return
    path, manager = files["BluetoothManagerService.java"]
    klass = "BluetoothManagerService"
    if route[1]:
        source_code = mask(manager)
        if not (re.search(r"\bgetBinder\(\)\s*\{\s*return mBinder;", source_code)
                and re.search(r"\bmBinder\s*=\s*new BluetoothServiceBinder\(", source_code)
                and "BluetoothServiceBinder.java" in files):
            return
        path, manager = files["BluetoothServiceBinder.java"]
        klass = "BluetoothServiceBinder"
    for item in inspect_file(path, manager)[2]:
        if item.name == klass:
            for command, spans in item.callbacks.items():
                if len(spans) == 1:
                    yield command, f"{path}#{spans[0]}", f"{source}#{text.count(chr(10), 0, route.start()) + 1}"


def child_routes(path, text, children):
    code = mask(text)
    pairs = balanced(code)
    with_literals = mask(text, comments_only=True)
    for handler in re.finditer(r"\bint\s+onCommand(?:WithSystemIdentity)?\s*\(\s*(?:@\w+\s+)?String\s+(\w+)\s*\)\s*\{", code):
        end = pairs.get(handler.end() - 1)
        if end is None:
            continue
        first_line = text.count("\n", 0, handler.start()) + 1
        last_line = text.count("\n", 0, end) + 1
        ranges = []
        switches = (rf"\bswitch\s*\(\s*(?:{handler[1]}(\.replace\(\s*'-'\s*,\s*'_'\s*\))?"
                    rf"|TextUtils\.emptyIfNull\(\s*{handler[1]}\s*\))\s*\)\s*\{{")
        for dispatch in re.finditer(switches, with_literals[handler.end():end]):
            start = handler.end() + dispatch.end() - 1
            if start in pairs:
                ranges.append((start, pairs[start], bool(dispatch[1])))
        for command, anchor in children:
            if not first_line <= anchor <= last_line:
                continue
            matches = set()
            for start, stop, normalized in ranges:
                name = command.rsplit(" ", 1)[-1]
                name = re.escape(name.replace("-", "_") if normalized else name)
                span = re.compile(rf'\bcase\s+"{name}"\s*(?::|->)')
                matches.update(match.start() for match in span.finditer(with_literals, start, stop)
                               if code[match.start():match.start() + 1].strip()
                               and not any(start < block < match.start() < closer < stop for block, closer in pairs.items()
                                           if code[block] == "{"))
            if len(matches) == 1:
                line = text.count("\n", 0, next(iter(matches))) + 1
                yield command, f"{path}#{line}", f"{path}#{anchor}"


def ime_wrapper(directory, revision):
    path = directory / "cmds-ime.tar.gz"
    if not path.is_file():
        return None
    with tarfile.open(path) as source:
        files = {item.name: source.extractfile(item).read().decode("utf-8") for item in source
                 if item.isfile() and item.name in {"Android.bp", "Android.mk", "ime", "ime.sh"}}
    build = files.get("Android.bp", "") + files.get("Android.mk", "")
    if not re.search(r'(?:name:\s*"ime"|LOCAL_MODULE\s*:=\s*ime\b)', build):
        return None
    for name in ("ime", "ime.sh"):
        match = re.search(r'^[ \t]*exec cmd input_method ime "\$@"[ \t\r]*$', files.get(name, ""), re.M)
        if match:
            line = files[name].count("\n", 0, match.start()) + 1
            return f"{BASE}{revision}/cmds/ime/{name}#{line}"
    return None


def ime_implementation(path, text):
    code = mask(text)
    pairs = balanced(code)
    dispatchers = set()
    for method in METHOD.finditer(code):
        if method[1] != "void onShellCommand":
            continue
        end = pairs.get(method.end() - 1)
        if end is not None:
            dispatchers.update(re.findall(r"\bnew\s+(\w+)\([^;{}]*\)\.exec\(", code[method.end():end]))
    if len(dispatchers) != 1:
        return None
    dispatcher = next(iter(dispatchers))
    klass = re.search(rf"\bclass {dispatcher}\s+extends ShellCommand\s*\{{", code)
    if not klass or (end := pairs.get(klass.end() - 1)) is None:
        return None
    handler = re.search(r"\bint onCommand\((?:@\w+\s+)?String\s+(\w+)\)\s*\{", code[klass.end():end])
    if not handler:
        return None
    position = klass.end() + handler.end()
    if re.search(rf"\breturn onCommandWithSystemIdentity\({handler[1]}\);", code[position:pairs.get(position - 1, position)]):
        forwarded = re.search(r"\bint onCommandWithSystemIdentity\((?:@\w+\s+)?String\s+(\w+)\)\s*\{", code[klass.end():end])
        if forwarded:
            handler = forwarded
            position = klass.end() + handler.end()
    anchor = text.count("\n", 0, klass.end() + handler.start()) + 1
    child = list(child_routes(path, text, [("shell ime", anchor)]))
    if len(child) == 1:
        return child[0][1]
    end = pairs.get(position - 1)
    branch = re.search(rf'\bif\s*\("ime"\.equals\({handler[1]}\)\)\s*\{{', mask(text, comments_only=True)[position:end])
    if branch and code[position + branch.start():position + branch.start() + 1].strip():
        return f"{path}#{text.count(chr(10), 0, position + branch.start()) + 1}"
    return None


def ime_controller_implementation(service, controller):
    code = mask(service)
    pairs = balanced(code)
    getter = re.search(
        r"\bImeShellCommandController getImeShellCommandControllerLocked\(\)\s*\{"
        r"\s*if\s*\(mShellCommandController\s*==\s*null\)\s*\{"
        r"\s*mShellCommandController\s*=\s*new ImeShellCommandController\(this\);"
        r"\s*\}\s*return mShellCommandController;\s*\}", code,
    )
    if not getter:
        return None
    callbacks = [match for match in METHOD.finditer(code) if match[1] == "void onShellCommand"]
    dispatch = (r"\bfinal ImeShellCommandController controller;\s*synchronized\s*\(ImfLock\.class\)\s*\{"
                r"\s*controller = getImeShellCommandControllerLocked\(\);\s*\}"
                r"\s*controller\.exec\(self, in, out, err, args, callback, resultReceiver\);")
    if not any(re.search(dispatch, code[match.end():pairs.get(match.end() - 1, match.end())])
               for match in callbacks):
        return None
    path, text = controller
    code = mask(text)
    if not re.search(r"\bclass ImeShellCommandController extends ShellCommand\s*\{", code):
        return None
    forwarder = re.search(r"\bint onCommand\((?:@\w+\s+)?String (\w+)\)\s*\{", code)
    handler = re.search(r"\bint onCommandWithSystemIdentity\((?:@\w+\s+)?String \w+\)\s*\{", code)
    if not forwarder or not handler:
        return None
    end = balanced(code).get(forwarder.end() - 1, forwarder.end())
    if not re.search(rf"\breturn onCommandWithSystemIdentity\({forwarder[1]}\);", code[forwarder.end():end]):
        return None
    anchor = text.count("\n", 0, handler.start()) + 1
    routes = list(child_routes(path, text, [("shell ime", anchor)]))
    return routes[0][1] if len(routes) == 1 else None


def inspect_release(directory, revision, wanted, children=None):
    names = aliases(directory)
    telephony = telephony_services(directory, names)
    inspected, by_name = {}, defaultdict(list)
    registrations = []
    seen = set()
    telecom_sources = {}
    telecom_loader = None
    bluetooth_sources = defaultdict(set)
    module_sources = defaultdict(dict)
    module_registrars = {}
    results = defaultdict(dict)
    config = framework_config(directory)
    ime = ime_wrapper(directory, revision) if "shell ime" in wanted else None
    ime_sources = {}
    for archive, prefix in source_archives(directory, revision):
        with tarfile.open(archive) as tar:
            for entry in tar:
                if not entry.isfile() or not entry.name.endswith((".java", ".kt")) or "tests" in entry.name.split("/"):
                    continue
                path = prefix + "/" + entry.name
                if path in seen:
                    continue
                seen.add(path)
                text = tar.extractfile(entry).read().decode("utf-8", errors="replace")
                if "/packages/modules/Bluetooth/+/" in path:
                    name = Path(path).name
                    if name in {"BluetoothService.kt", "BluetoothManagerService.java", "BluetoothServiceBinder.java", "ServerBinder.kt"}:
                        bluetooth_sources[name].add((path, text))
                if ime and path.endswith("/InputMethodManagerService.java"):
                    handler = ime_implementation(path, text)
                    if handler:
                        results["shell ime"][handler] = ime
                    ime_sources[path] = text
                if ime and path.endswith("/ImeShellCommandController.java"):
                    ime_sources[path] = text
                if children and path in children:
                    for command, handler, registration in child_routes(path, text, children[path]):
                        results[command][handler] = registration
                if "/packages/services/Telecomm/+/" in path:
                    for name in ("components/TelecomService.java", "TelecomSystem.java", "TelecomServiceImpl.java"):
                        if path.endswith("/" + name):
                            telecom_sources[name] = path, text
                if path.endswith("/telecom/TelecomLoaderService.java"):
                    telecom_loader = path, text
                if path.endswith("/NetworkStackService.java") and (
                    "/packages/modules/NetworkStack/+/" in path or "/packages/NetworkStack/src/" in path
                ):
                    module_sources["network_stack"][path] = text
                if path.endswith("/TetheringService.java") and "/packages/modules/Connectivity/+/" in path:
                    module_sources["tethering"][path] = text
                if path.endswith(("/NetworkStackClient.java", "/SystemServer.java")):
                    module_registrars[path] = text
                if not any(token in text for token in ("onShellCommand", "handleShellCommand", "void dump", "fun dump",
                                                       "publishBinderService", "ServiceManager.addService",
                                                       "getTelephonyServiceManager", "extends Binder", ".Stub")):
                    continue
                code, pairs, classes = inspect_file(path, text)
                for item in classes:
                    if item.named:
                        by_name[item.name].append(item)
                if "mInjector.publishBinderService" in code:
                    for service, offset, arguments in injected_registrations(mask(text, comments_only=True), classes, names):
                        registrations.append((path, text.count("\n", 0, offset) + 1, service, arguments))
                        inspected[path] = code, pairs, classes
                if "shell dumpsys backup" in wanted and path.endswith("/BackupManagerService.java"):
                    verified = backup_registration(code, classes)
                    if verified and len(verified[1].callbacks.get("dumpsys", [])) == 1:
                        offset, owner = verified
                        results["shell dumpsys backup"][f"{path}#{owner.callbacks['dumpsys'][0]}"] = (
                            f"{path}#{text.count(chr(10), 0, offset) + 1}"
                        )
                if telephony and "getTelephonyServiceManager" in code:
                    for service, offset, arguments in telephony_registrations(code, classes, telephony):
                        if any(f"shell {command} {service}" in wanted for command in ("cmd", "dumpsys")):
                            registrations.append((path, text.count("\n", 0, offset) + 1, service, arguments))
                            inspected[path] = code, pairs, classes
                if "publishBinderService" not in code and "ServiceManager" not in code:
                    continue
                with_literals = mask(text, comments_only=True)
                local_names = defaultdict(set)
                for constant in STRING_CONSTANT.finditer(with_literals):
                    owner = enclosing(classes, constant.start())
                    if owner and code[constant.start():constant.start() + 1].strip():
                        local_names[(owner, constant[1])].add(constant[2])
                for constant in STRING_REFERENCE.finditer(code):
                    owner = enclosing(classes, constant.start())
                    if owner and constant[2] in names:
                        local_names[(owner, constant[1])].add(names[constant[2]])
                for match in REGISTRATION.finditer(with_literals):
                    # The same position must be executable text in the string-masked version.
                    if not code[match.start():match.start() + 1].strip():
                        continue
                    scope = {}
                    for owner in enclosing_scopes(classes, match.start()):
                        for (cls, key), values in local_names.items():
                            if cls is owner:
                                scope.setdefault(key, values)
                    service = service_name(match[1], names, code, scope)
                    if service and any(f"shell {command} {service}" in wanted for command in ("cmd", "dumpsys")):
                        registrations.append((path, text.count("\n", 0, match.start()) + 1, service, match.end()))
                        inspected[path] = code, pairs, classes
    bluetooth = {name: next(iter(files)) for name, files in bluetooth_sources.items() if len(files) == 1}
    for path, service in ime_sources.items():
        if path.endswith("/InputMethodManagerService.java"):
            controller = path.removesuffix("InputMethodManagerService.java") + "ImeShellCommandController.java"
            if controller in ime_sources and (handler := ime_controller_implementation(service, (controller, ime_sources[controller]))):
                results["shell ime"][handler] = ime
    for scope, handler, registration in bluetooth_routes(bluetooth, names):
        key = f"shell {scope} bluetooth_manager"
        if key in wanted:
            results[key][handler] = registration
    for path, line, name, position in registrations:
        code, pairs, classes = inspected[path]
        owner = resolve_binding(code, classes, by_name, position, pairs)
        if owner is None and name == "telecom" and telecom_loader and telecom_loader[0] == path:
            owner = telecom_binding(telecom_loader[1], position, telecom_sources)
        if owner is None and name in {"network_stack", "tethering"} and path in module_registrars:
            owner = network_binding(name, module_registrars[path], position, module_sources[name])
        if (owner is None and name == "device_policy" and path.endswith("/DevicePolicyManagerService.java")
                and config.get("config_deviceSpecificDevicePolicyManagerService") == ""):
            owner = device_policy_binding(code, classes, position)
        if (owner is None and name == "wallpaper" and path.endswith("/WallpaperManagerService.java")
                and config.get("config_wallpaperManagerServiceName") == "com.android.server.wallpaper.WallpaperManagerService"):
            owner = wallpaper_binding(code, classes, position)
        if owner is None:
            continue
        for command in ("cmd", "dumpsys"):
            identity = f"shell {command} {name}"
            if identity in wanted and (link := actual_callback(owner, command, by_name)):
                results[identity][link] = f"{path}#{line}"
    return {command: next(iter(rows.items())) for command, rows in results.items() if len(rows) == 1}


def write_json(path, value):
    write_bytes(path, (json.dumps(value, ensure_ascii=False, indent=2) + "\n").encode())


def write_bytes(path, content):
    with tempfile.NamedTemporaryFile(dir=path.parent, delete=False) as temporary:
        staged = Path(temporary.name)
    try:
        staged.write_bytes(content)
        staged.replace(path)
    finally:
        staged.unlink(missing_ok=True)


def fetch_sources(work, revisions):
    def download(job):
        api, revision, path, archive = job
        directory = work / api
        if archive:
            filename = directory / (path.replace("/", "-") + ".tar.gz")
            request = BASE.replace("/+/", "/+archive/") + revision + "/" + path + ".tar.gz"
        else:
            filename = directory / Path(path).name
            request = BASE + revision + "/" + path + "?format=TEXT"
        if filename.is_file():
            return
        try:
            with urlopen(request, timeout=25) as response:
                content = response.read()
            if archive and not content.startswith(b"\x1f\x8b"):
                raise ValueError("Expected a compressed source archive")
            directory.mkdir(parents=True, exist_ok=True)
            write_bytes(filename, content if archive else base64.b64decode(content, validate=True))
        except (OSError, ValueError) as exc:
            print(f"API {api} {path}: {exc}")

    jobs = [(api, revision, path, True) for api, revision in revisions.items() for path in SOURCE_ROOTS]
    jobs.extend((api, revision, path, False) for api, revision in revisions.items() for path in CONSTANT_FILES)
    jobs.extend((api, revision, DEVICE_POLICY_CONFIG, False) for api, revision in revisions.items() if int(api.split(".")[0]) >= 28)
    with ThreadPoolExecutor(max_workers=5) as pool:
        list(pool.map(download, jobs))


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--work", type=Path, required=True)
    parser.add_argument("--fetch", action="store_true", help="Download missing pinned archives")
    parser.add_argument("--apply", action="store_true")
    args = parser.parse_args()
    registry_path = ROOT / "references/AdbCommandSources.json"
    registry = json.loads(registry_path.read_bytes())
    commands = registry["commands"]
    revisions = {}
    for api, url in commands["shell am"].items():
        match = re.match(re.escape(BASE) + r"(refs/tags/[^/]+|[a-f0-9]{40})/", url)
        if match:
            revisions[api] = match[1]
    args.work.mkdir(parents=True, exist_ok=True)
    if args.fetch:
        fetch_sources(args.work, revisions)
    cohorts = defaultdict(set)
    children = defaultdict(lambda: defaultdict(set))
    for path in (ROOT / "cache/generation").glob("api-*/*/api-*.json"):
        data = json.loads(path.read_bytes())
        api = data["apiLevel"]
        for command, entry in api_commands(data["commands"]).items():
            if entry["status"] not in SOURCE_STATES or api in commands.get(command, {}):
                continue
            if command == "shell ime" or (command.count(" ") == 2 and command.startswith(("shell cmd ", "shell dumpsys "))):
                cohorts[api].add(command)
            elif (command.startswith("shell cmd ") and command.count(" ") == 3) or command == "shell wm shell":
                parent = command.rsplit(" ", 1)[0]
                link = commands.get(parent, {}).get(api, "")
                match = re.fullmatch(r"(https://android\.googlesource\.com/platform/[^#]+\.java)#(\d+)", link)
                if match:
                    children[api][match[1]].add((command, int(match[2])))
    rows = []
    status = Counter()
    for api in sorted(cohorts.keys() | children.keys(), key=lambda level: tuple(map(int, level.split(".")))):
        wanted = cohorts[api]
        candidate_count = len(wanted) + sum(map(len, children[api].values()))
        revision = revisions.get(api)
        if not revision or not PINNED.fullmatch(revision):
            status["NO_PINNED_REVISION"] += candidate_count
            continue
        verified = inspect_release(args.work / api, revision, wanted, children[api])
        for command, (handler, registration) in sorted(verified.items()):
            rows.append(dict(command=command, apiLevel=api, handler=handler, registration=registration))
        status["VERIFIED"] += len(verified)
        status["UNRESOLVED"] += candidate_count - len(verified)
        print(f"API {api}: {len(verified)} of {candidate_count} candidates verified.", flush=True)
    if args.apply and rows:
        for row in rows:
            command, api = row["command"], row["apiLevel"]
            commands.setdefault(command, {})[api] = row["handler"]
            if row["registration"].split("#")[0] != row["handler"].split("#")[0]:
                registry.setdefault("additionalSources", {}).setdefault(command, {}).setdefault(api, []).append(
                    {"role": "DISPATCHER", "url": row["registration"]}
                )
        write_json(registry_path, registry)
    write_json(args.work / "framework-report.json", dict(status=dict(status), results=rows))


if __name__ == "__main__":
    main()
