#!/usr/bin/env python3 -I
"""Check one generated word batch against its input.

Usage: python3 -I scripts/content/check_batch.py 7          (checks data/generated/words/batch-07.json)
       python3 -I scripts/content/check_batch.py spoken 1   (checks data/generated/spoken/spoken-01.json)
Prints "OK batch-07 (50 words)" or the list of problems, and exits non-zero on problems.
"""

import json
import os
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from common import BUILD, GENERATED, read_json  # noqa: E402
from make_batches import batch_name  # noqa: E402
from word_schema import check_item  # noqa: E402


def check(number, list_name="ngsl"):
    name = batch_name(number, list_name)
    source = read_json(os.path.join(BUILD, "batches", name + ".json"))
    folder = "spoken" if list_name == "spoken" else "words"
    path = os.path.join(GENERATED, folder, name + ".json")
    try:
        generated = read_json(path)
    except (OSError, json.JSONDecodeError) as error:
        return [f"{name}: cannot read {path}: {error}"]
    problems = []
    if not isinstance(generated, dict) or generated.get("batch") != number or not isinstance(
        generated.get("items"), list
    ):
        return [f'{name}: top level must be {{"batch": {number}, "items": [...]}}']
    expected = [i["id"] for i in source["items"]]
    got = [i.get("id") for i in generated["items"] if isinstance(i, dict)]
    if got != expected:
        missing = [i for i in expected if i not in got]
        extra = [i for i in got if i not in expected]
        problems.append(f"{name}: ids must match the input in order; missing {missing[:10]}, extra {extra[:10]}")
    by_id = {i["id"]: i for i in source["items"]}
    for item in generated["items"]:
        base = by_id.get(item.get("id")) if isinstance(item, dict) else None
        if base is not None:
            problems.extend(check_item(item, base, base["candidates"]))
    return problems


def main():
    args = sys.argv[1:]
    list_name = "ngsl"
    if len(args) == 2 and args[0] == "spoken":
        list_name = "spoken"
        args = args[1:]
    if len(args) != 1 or not args[0].isdigit():
        sys.exit(__doc__)
    number = int(args[0])
    problems = check(number, list_name)
    if problems:
        print("\n".join(problems))
        print(f"FAILED {batch_name(number, list_name)}: {len(problems)} problems")
        sys.exit(1)
    print(f"OK {batch_name(number, list_name)}")


if __name__ == "__main__":
    main()
