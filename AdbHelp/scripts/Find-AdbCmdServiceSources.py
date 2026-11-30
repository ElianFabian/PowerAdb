"""Verify AOSP Binder command routing for services with saved cmd help."""

import argparse
import base64
from concurrent.futures import ThreadPoolExecutor
import json
from pathlib import Path
from AdbHelpMetadata import api_commands
import re
import tempfile
from urllib.error import HTTPError
from urllib.request import urlopen


ROOT = Path(__file__).resolve().parents[1]
BASE = "https://android.googlesource.com/platform/frameworks/base/+/"
MIRROR = "https://raw.githubusercontent.com/aosp-mirror/platform_frameworks_base/"
SERVER = "services/core/java/com/android/server/"
SERVICES = {
    "notification": ("notification/NotificationManagerService", "NotificationShellCmd"),
    "power": ("power/PowerManagerService", "PowerManagerShellCommand"),
    "package": ("pm/PackageManagerService", "PackageManagerShellCommand"),
    "appops": ("appop/AppOpsService", "AppOpsShellCommand"),
    "battery": ("BatteryService", "Shell"),
    "deviceidle": ("DeviceIdleController", "Shell"),
    "jobscheduler": ("job/JobSchedulerService", "JobSchedulerShellCommand"),
    "shortcut": ("pm/ShortcutService", "MyShellCommand"),
    "statusbar": ("statusbar/StatusBarManagerService", "StatusBarShellCommand"),
    "user": ("pm/UserManagerService", "UserManagerServiceShellCommand"),
    "overlay": ("om/OverlayManagerService", "OverlayManagerShellCommand"),
    "uimode": ("UiModeManagerService", "Shell"),
    "alarm": ("alarm/AlarmManagerService", "ShellCmd"),
    "account": ("accounts/AccountManagerService", "AccountManagerServiceShellCommand"),
    "display": ("display/DisplayManagerService", "DisplayManagerShellCommand"),
    "autofill": ("autofill/AutofillManagerService", "AutofillManagerServiceShellCommand"),
    "netpolicy": ("net/NetworkPolicyManagerService", "NetworkPolicyManagerShellCommand"),
    "content": ("content/ContentService", "ContentShellCommand"),
    "window": ("wm/WindowManagerService", "WindowManagerShellCommand"),
    "webviewupdate": ("webkit/WebViewUpdateService", "WebViewUpdateServiceShellCommand"),
}
NESTED = {
    "notification": "ShellCmd", "appops": "Shell", "battery": "Shell", "deviceidle": "Shell",
    "shortcut": "MyShellCommand", "uimode": "Shell", "alarm": "ShellCmd", "netpolicy": "Shell",
    "user": "Shell",
}
PREFIXES = {
    "deviceidle": ("apex/jobscheduler/service/java/com/android/server/", SERVER),
    "jobscheduler": ("apex/jobscheduler/service/java/com/android/server/", SERVER),
    "alarm": ("apex/jobscheduler/service/java/com/android/server/", SERVER),
    "autofill": ("services/autofill/java/com/android/server/", SERVER),
}
SERVICE_CONSTANTS = {"appops": "APP_OPS_SERVICE", "jobscheduler": "JOB_SCHEDULER_SERVICE",
                     "deviceidle": "DEVICE_IDLE_CONTROLLER", "uimode": "UI_MODE_SERVICE",
                     "netpolicy": "NETWORK_POLICY_SERVICE", "webviewupdate": "WEBVIEW_UPDATE_SERVICE",
                     "statusbar": "STATUS_BAR_SERVICE", "autofill": "AUTOFILL_MANAGER_SERVICE"}
SYSTEM_SERVER = "services/java/com/android/server/SystemServer.java"
EXTERNAL_REGISTRATION = {"statusbar", "window", "netpolicy"}
ON_SHELL = re.compile(
    r"^(?P<indent>[ \t]*)(?:@Override[ \t]+)?(?:public|protected)\s+(?:final\s+)?"
    r"(?:void\s+onShellCommand|int\s+handleShellCommand)"
    r"\s*\([^)]*\)\s*(?:throws\s+[\w.,\s]+)?\s*\{(?P<body>.*?)^(?P=indent)\}", re.M | re.S,
)


def read_json(path):
    return json.loads(path.read_text(encoding="utf-8-sig"))


def write_bytes(path, data):
    with tempfile.NamedTemporaryFile(dir=path.parent, delete=False) as temporary:
        staged = Path(temporary.name)
    try:
        staged.write_bytes(data)
        staged.replace(path)
    finally:
        staged.unlink(missing_ok=True)


def write_json(path, data):
    write_bytes(path, (json.dumps(data, indent=2, ensure_ascii=False) + "\n").encode())


def source(cache, revision, path, offline):
    local = cache / revision.replace("/", "_") / path
    if local.is_file():
        return local.read_text(encoding="utf-8")
    if offline:
        raise FileNotFoundError(f"Source missing from cache: {path}")
    urls = [(BASE + revision + "/" + path + "?format=TEXT", True)]
    if revision.startswith("refs/tags/"):
        urls.insert(0, (MIRROR + revision.removeprefix("refs/tags/") + "/" + path, False))
    for url, encoded in urls:
        try:
            with urlopen(url, timeout=12) as response:
                body = response.read()
            text = (base64.b64decode(body, validate=True) if encoded else body).decode("utf-8")
            local.parent.mkdir(parents=True, exist_ok=True)
            write_bytes(local, text.encode())
            return text
        except (OSError, ValueError) as exc:
            error = exc
    raise error


def link(revision, path, text, offset):
    return BASE + revision + "/" + path + "#" + str(text.count("\n", 0, offset) + 1)


def find_dispatch(text, handler):
    direct = rf"\bnew\s+{handler}\s*\([^;]*?\)\s*\.\s*exec\s*\("
    fields = re.findall(rf"\b{handler}\s+(\w+)\s*;", text)
    for method in ON_SHELL.finditer(text):
        match = re.search(direct, method["body"])
        if match:
            return method.start("body") + match.start()
        match = re.search(
            rf"\b{handler}\s+(\w+)\s*=\s*new\s+{handler}\s*\([^;]*?\)\s*;\s*\1\.exec\(",
            method["body"],
        )
        if match:
            return method.start("body") + match.start()
        for field in fields:
            if re.search(rf"\b{field}\s*=\s*new\s+{handler}\s*\(", text):
                match = re.search(rf"\b{field}\.exec\s*\(", method["body"])
                if match:
                    return method.start("body") + match.start()
    return None


def verify(api, name, revision, cache, offline):
    row = {"apiLevel": api, "command": f"shell cmd {name}"}
    if not revision:
        return dict(row, status="NO_PINNED_REVISION")
    owner, handler = SERVICES[name]
    literal = f'"{name}"'
    constant = ("ContentResolver.CONTENT_SERVICE_NAME" if name == "content"
                else "Context." + SERVICE_CONSTANTS.get(name, name.upper() + "_SERVICE"))
    constant_pattern = re.escape(constant)
    if name == "autofill":
        constant_pattern = r"(?:Context\.)?AUTOFILL_(?:MANAGER_)?SERVICE"
    registration_pattern = rf"\b(?:publishBinderService|ServiceManager\.addService)\s*\(\s*(?:{literal}|{constant_pattern})\s*,"
    try:
        if name == "appops" and int(api.split(".")[0]) < 29:
            owner = "AppOpsService"
        if name == "alarm" and int(api.split(".")[0]) < 31:
            owner = "AlarmManagerService"
        for prefix in dict.fromkeys(PREFIXES.get(name, (SERVER,))):
            owner_path = prefix + owner + ".java"
            try:
                owner_text = source(cache, revision, owner_path, offline)
                break
            except (FileNotFoundError, HTTPError) as exc:
                if isinstance(exc, HTTPError) and exc.code != 404:
                    raise
                missing = exc
        else:
            raise missing
        handler_path = owner_path.rpartition("/")[0] + "/" + handler + ".java"
        registration_path, registration_text = owner_path, owner_text
        registration = re.search(registration_pattern, registration_text)
        if not registration and name in EXTERNAL_REGISTRATION:
            registration_path = SYSTEM_SERVER
            registration_text = source(cache, revision, SYSTEM_SERVER, offline)
            owner_name = owner.rsplit("/", 1)[-1]
            for match in re.finditer(registration_pattern + r"\s*(\w+)\s*[,)]", registration_text):
                variable = match[1]
                construction = rf"\b{variable}\s*=\s*(?:new\s+{owner_name}\s*\(|{owner_name}\.\w+\s*\()"
                if re.search(construction, registration_text[:match.start()]):
                    registration = match
                    break
        if not registration:
            return dict(row, status="REGISTRATION_NOT_VERIFIED")
        route = find_dispatch(owner_text, handler)
        alternative = "WebViewUpdateServiceShellCommand2" if name == "webviewupdate" else None
        if alternative and route is None:
            handler = alternative
            handler_path = owner_path.rpartition("/")[0] + "/" + handler + ".java"
            route = find_dispatch(owner_text, handler)
        handler_text = None
        if name in NESTED and (route is None or handler == NESTED[name]):
            handler = NESTED[name]
            route = find_dispatch(owner_text, handler)
            handler_path = owner_path
            handler_text = owner_text
        if route is None:
            return dict(row, status="DISPATCH_NOT_VERIFIED")
        handler_text = handler_text or source(cache, revision, handler_path, offline)
        declaration = re.search(
            rf"^(?P<indent>[ \t]*)[^\n]*\bclass\s+{handler}\s+extends\s+(?:ShellCommand|BasicShellCommandHandler)\s*\{{"
            r"(?P<body>.*?)^(?P=indent)\}", handler_text, re.M | re.S,
        )
        entry = declaration and re.search(r"\bpublic\s+(?:final\s+)?int\s+onCommand\s*\(", declaration["body"])
        if not entry:
            return dict(row, status="HANDLER_NOT_VERIFIED")
        if alternative and handler != alternative and find_dispatch(owner_text, alternative) is not None:
            alternate_path = handler_path.replace(handler + ".java", alternative + ".java")
            alternate_text = source(cache, revision, alternate_path, offline)
            alternate_entry = re.search(r"\bpublic\s+(?:final\s+)?int\s+onCommand\s*\(", alternate_text)
            if not alternate_entry or f"class {alternative} extends " not in alternate_text:
                return dict(row, status="HANDLER_NOT_VERIFIED")
            row["alternateHandler"] = link(revision, alternate_path, alternate_text, alternate_entry.start())
    except (OSError, ValueError) as exc:
        return dict(row, status="SOURCE_UNAVAILABLE", detail=str(exc))
    return dict(row, status="VERIFIED",
                registration=link(revision, registration_path, registration_text, registration.start()),
                dispatcher=link(revision, owner_path, owner_text, route),
                handler=link(revision, handler_path, handler_text, declaration.start("body") + entry.start()))


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--service", choices=SERVICES, nargs="+", default=list(SERVICES))
    parser.add_argument("--work", type=Path, required=True)
    parser.add_argument("--offline", action="store_true")
    parser.add_argument("--apply", action="store_true", help="Add verified missing handlers to the catalog")
    args = parser.parse_args()
    args.work.mkdir(parents=True, exist_ok=True)
    registry = ROOT / "references/AdbCommandSources.json"
    catalog = read_json(registry)
    commands = catalog["commands"]
    revisions = {}
    for api, url in commands["shell am"].items():
        match = re.match(re.escape(BASE) + r"(refs/tags/[^/]+|[0-9a-f]{40})/", url)
        if match:
            revisions[api] = match[1]
    jobs = set()
    for profile in (ROOT / "cache/generation").glob("api-*/*/api-*.json"):
        metadata = read_json(profile)
        entries = api_commands(metadata["commands"])
        for name in args.service:
            if entries.get(f"shell cmd {name}", {}).get("hasHelp"):
                jobs.add((metadata["apiLevel"], name))
    with ThreadPoolExecutor(max_workers=4) as pool:
        results = list(pool.map(
            lambda job: verify(*job, revisions.get(job[0]), args.work / "source", args.offline),
            sorted(jobs, key=lambda job: (job[1], tuple(map(int, job[0].split("."))))),
        ))
    stored = 0
    if args.apply:
        for row in results:
            if row["status"] != "VERIFIED":
                continue
            command, api = row["command"], row["apiLevel"]
            entries = commands.setdefault(command, {})
            if api in entries:
                continue
            entries[api] = row["handler"]
            files = [{"role": "DISPATCHER", "url": row["dispatcher"]}] if (
                row["handler"].split("#")[0] != row["dispatcher"].split("#")[0]
            ) else []
            if row.get("alternateHandler"):
                files.append({"role": "HANDLER", "url": row["alternateHandler"]})
            if files:
                catalog.setdefault("additionalSources", {}).setdefault(command, {}).setdefault(api, []).extend(files)
            stored += 1
        if stored:
            write_json(registry, catalog)
    write_json(args.work / "report.json", {"added": stored, "results": results})
    for name in args.service:
        statuses = {}
        for row in results:
            if row["command"] == f"shell cmd {name}":
                status = row["status"]
                statuses[status] = statuses.get(status, 0) + 1
        print(f"{name}: {statuses}")
    print(f"Added {stored} command/API links.")


if __name__ == "__main__":
    main()
