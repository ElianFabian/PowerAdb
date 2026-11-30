"""Validate a saved classifier reply on PowerShell versions without Test-Json 7.4."""

import json
import sys
from pathlib import Path


def unique_object(pairs):
    result = {}
    for name, value in pairs:
        if name in result:
            raise ValueError("Duplicate JSON property")
        result[name] = value
    return result


def reject_constant(_):
    raise ValueError("Invalid JSON number")


def read_json(filename):
    return json.loads(
        Path(filename).read_text(encoding="utf-8-sig"),
        object_pairs_hook=unique_object,
        parse_constant=reject_constant,
    )


def main():
    try:
        from jsonschema import Draft202012Validator
        from referencing import Registry
    except ImportError:
        print("Install jsonschema with: python -m pip install jsonschema")
        return 2

    try:
        schema = read_json(sys.argv[1])["responseSchema"]
        reply = read_json(sys.argv[2])
        Draft202012Validator.check_schema(schema)
        validator = Draft202012Validator(schema, registry=Registry())
        error = next(validator.iter_errors(reply), None)
        if error is not None:
            print(f"Schema keyword failed: {error.validator}.")
            return 1
    except (OSError, ValueError, KeyError):
        print("Unable to read strict classifier JSON.")
        return 1
    return 0


if __name__ == "__main__":
    sys.exit(main())
