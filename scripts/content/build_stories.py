#!/usr/bin/env python3 -I
"""Build content/stories/<level>.json from the generated story parts.

Usage: python3 -I scripts/content/build_stories.py

Reads data/generated/stories/<part>.json for every part of the story plan, checks every story (the
same checks as check_stories.py) and writes one file per CEFR level:
  {"schema": 1, "level": "A1", "stories": [{"id", "unit", "level", "order", "kind", "title", ...}]}
The plan is computed from the content, so the build does not need data/build/.
"""

import json
import os
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))

from common import CONTENT, GENERATED, read_json  # noqa: E402
from story_schema import LEVELS, check_story, lemma_table, rank_table, story_plan, word_count  # noqa: E402

STORY_ORDER = ["id", "unit", "level", "order", "kind", "words", "title", "names", "paragraphs", "glossary", "questions"]


def content_items():
    items = []
    for path in ("words/ngsl.json", "words/spoken.json", "contractions/contractions.json"):
        items += read_json(os.path.join(CONTENT, path))["words"]
    return items


def main():
    items = content_items()
    rank_of, lemma_of = rank_table(items), lemma_table(items)
    plan = story_plan({w["rank"]: w["lemma"] for w in items if w.get("kind") == "word"})
    parts = {}
    for entry in plan:
        parts.setdefault(entry["part"], []).append(entry)
    by_level = {level: [] for level in LEVELS}
    failed = False
    for part, entries in parts.items():
        path = os.path.join(GENERATED, "stories", part + ".json")
        if not os.path.exists(path):
            print(f"note: {part} is not generated yet; skipped")
            continue
        stories = {s.get("id"): s for s in read_json(path).get("stories", []) if isinstance(s, dict)}
        for entry in entries:
            story = stories.get(entry["id"])
            if story is None:
                print(f"{part}: {entry['id']} is missing")
                failed = True
                continue
            problems = check_story(story, entry, rank_of, lemma_of)
            if problems:
                failed = True
                print("\n".join(f"{part}: {p}" for p in problems[:10]))
                continue
            built = dict(story, unit=entry["unit"], level=entry["level"], order=entry["order"], words=word_count(story))
            by_level[entry["level"]].append({key: built[key] for key in STORY_ORDER})
    if failed:
        sys.exit("Story build FAILED; nothing written.")

    manifest_path = os.path.join(CONTENT, "manifest.json")
    manifest = read_json(manifest_path)
    written = 0
    for level, stories in by_level.items():
        relative = f"stories/{level.lower()}.json"
        out_path = os.path.join(CONTENT, relative)
        manifest["files"] = [e for e in manifest["files"] if e.get("path") != relative]
        if not stories:
            if os.path.exists(out_path):
                os.remove(out_path)
            continue
        os.makedirs(os.path.dirname(out_path), exist_ok=True)
        with open(out_path, "w", encoding="utf-8") as f:
            json.dump({"schema": 1, "level": level, "stories": stories}, f, ensure_ascii=False, indent=1)
            f.write("\n")
        written += len(stories)
        manifest["files"].append({"path": relative, "kind": "stories"})
    manifest["files"].sort(key=lambda entry: entry["path"])
    with open(manifest_path, "w", encoding="utf-8") as f:
        json.dump(manifest, f, ensure_ascii=False, indent=2)
        f.write("\n")
    print(f"Built {written} stories: " + ", ".join(f"{lv} {len(s)}" for lv, s in by_level.items()))


if __name__ == "__main__":
    main()
