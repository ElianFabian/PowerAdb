"""Convert API metadata command keys at the storage boundary."""


def api_command_key(name):
    return name if name.startswith("shell ") else f"shell {name}"


def api_commands(entries, *, compact=False):
    commands = {}
    for name, entry in entries.items():
        key = name.removeprefix("shell ") if compact else api_command_key(name)
        if key in commands:
            raise ValueError(f"Duplicate command in API metadata: {key}")
        commands[key] = entry
    return commands
