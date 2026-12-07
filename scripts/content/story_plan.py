#!/usr/bin/env python3
"""Writes data/build/story_plan.json: the stories to write, one per Path unit plus one per level.

Each entry gives the subagent the unit's grammar topic, the length, the vocabulary rank limit and the
unit's new words (D-036). Run: python3 -I scripts/content/story_plan.py
"""

import json
import os
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))

from common import BUILD, CONTENT, read_json  # noqa: E402
from story_schema import story_plan  # noqa: E402


def lemmas_by_rank():
    words = read_json(os.path.join(CONTENT, "words", "ngsl.json"))["words"]
    return {w["rank"]: w["lemma"] for w in words}


def main():
    plan = story_plan(lemmas_by_rank())
    os.makedirs(BUILD, exist_ok=True)
    path = os.path.join(BUILD, "story_plan.json")
    with open(path, "w", encoding="utf-8") as f:
        json.dump(plan, f, ensure_ascii=False, indent=1)
        f.write("\n")
    parts = {}
    for entry in plan:
        parts.setdefault(entry["part"], []).append(entry["id"])
    for part, ids in parts.items():
        print(f"{part}: {len(ids)} stories")
    print(f"Wrote {len(plan)} entries to {os.path.relpath(path)}")


if __name__ == "__main__":
    main()
