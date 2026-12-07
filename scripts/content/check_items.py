#!/usr/bin/env python3 -I
"""Check generated phrase or contraction files.

Usage: python3 -I scripts/content/check_items.py data/generated/phrases/phrasal-1.json [more files...]
The kind comes from the folder (phrases/ or contractions/). Prints "OK <file> (N items)" or the
problems, and exits non-zero on problems. Also lists lemmas that repeat across the given files.
"""

import json
import os
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from item_schema import check_file, known_vocabulary, normalize  # noqa: E402


def main():
    paths = sys.argv[1:]
    if not paths:
        sys.exit(__doc__)
    known = known_vocabulary()
    failed = False
    owner = {}
    for path in paths:
        folder = os.path.basename(os.path.dirname(os.path.abspath(path)))
        kind = {"phrases": "phrase", "contractions": "contraction"}.get(folder)
        if kind is None:
            sys.exit(f"{path}: the file must be in data/generated/phrases/ or data/generated/contractions/")
        try:
            with open(path, encoding="utf-8") as f:
                data = json.load(f)
        except (OSError, json.JSONDecodeError) as error:
            print(f"{path}: cannot read: {error}")
            failed = True
            continue
        problems = check_file(data, kind, known)
        for item in data.get("items", []) if isinstance(data, dict) else []:
            if isinstance(item, dict) and isinstance(item.get("lemma"), str):
                key = normalize(item["lemma"])
                if key in owner and owner[key] != path:
                    problems.append(f"{item['lemma']}: also in {owner[key]}")
                owner.setdefault(key, path)
        if problems:
            failed = True
            print("\n".join(f"{os.path.basename(path)}: {p}" for p in problems))
            print(f"FAILED {path}: {len(problems)} problems")
        else:
            print(f"OK {path} ({len(data['items'])} items)")
    sys.exit(1 if failed else 0)


if __name__ == "__main__":
    main()
