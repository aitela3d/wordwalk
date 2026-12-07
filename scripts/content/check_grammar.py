#!/usr/bin/env python3 -I
"""Check generated grammar parts.

Usage: python3 -I scripts/content/check_grammar.py a1-1 [a1-2 ...]
Checks data/generated/grammar/<part>.json against the syllabus. Prints "OK <part> (N topics)" or the
problems, and exits non-zero on problems.
"""

import json
import os
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from common import GENERATED  # noqa: E402
from grammar_schema import check_part, contraction_table, syllabus_parts, vocabulary_ranks  # noqa: E402


def main():
    parts = sys.argv[1:]
    syllabus = syllabus_parts()
    if not parts or any(p not in syllabus for p in parts):
        sys.exit(__doc__ + f"\nParts: {', '.join(syllabus)}")
    rank_of = vocabulary_ranks()
    table = contraction_table()
    failed = False
    for part in parts:
        path = os.path.join(GENERATED, "grammar", part + ".json")
        try:
            with open(path, encoding="utf-8") as f:
                data = json.load(f)
        except (OSError, json.JSONDecodeError) as error:
            print(f"{part}: cannot read {path}: {error}")
            failed = True
            continue
        problems = check_part(data, part, syllabus[part], rank_of, table)
        if problems:
            failed = True
            print("\n".join(f"{part}: {p}" for p in problems))
            print(f"FAILED {part}: {len(problems)} problems")
        else:
            print(f"OK {part} ({len(data['topics'])} topics)")
    sys.exit(1 if failed else 0)


if __name__ == "__main__":
    main()
