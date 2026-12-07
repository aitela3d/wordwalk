#!/usr/bin/env python3 -I
"""Build content/grammar/<level>.json from the generated grammar parts.

Usage: python3 -I scripts/content/build_grammar.py
Reads data/generated/grammar/<part>.json for every syllabus part, checks each part (the same checks as
check_grammar.py), and writes one file per CEFR level:
  {"schema": 1, "level": "A1", "topics": [{"id", "level", "order", "title", ...}, ...]}
`order` is the topic's position in the whole syllabus (1...N); the Path uses it to link units to topics.
Missing parts are skipped with a note, so the reference can grow part by part.
"""

import json
import os
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from common import CONTENT, GENERATED  # noqa: E402
from grammar_schema import check_part, contraction_table, syllabus_parts, vocabulary_ranks  # noqa: E402

LEVELS = ["A1", "A2", "B1", "B2"]
TOPIC_ORDER = ["id", "level", "order", "title", "summary", "explanation", "table", "examples", "mistakes", "exercises"]


def main():
    syllabus = syllabus_parts()
    rank_of = vocabulary_ranks()
    table = contraction_table()
    by_level = {level: [] for level in LEVELS}
    order = 0
    failed = False
    for part, specs in syllabus.items():
        path = os.path.join(GENERATED, "grammar", part + ".json")
        if not os.path.exists(path):
            print(f"note: {part} is not generated yet; skipped")
            order += len(specs)
            continue
        with open(path, encoding="utf-8") as f:
            data = json.load(f)
        problems = check_part(data, part, specs, rank_of, table)
        if problems:
            failed = True
            print("\n".join(f"{part}: {p}" for p in problems[:20]))
            order += len(specs)
            continue
        for topic, (topic_id, level, title_en, title_ru) in zip(data["topics"], specs):
            order += 1
            entry = dict(topic, level=level, order=order, title={"en": title_en, "ru": title_ru})
            by_level[level].append({key: entry[key] for key in TOPIC_ORDER})
    if failed:
        sys.exit("Grammar build FAILED; nothing written.")

    manifest_path = os.path.join(CONTENT, "manifest.json")
    with open(manifest_path, encoding="utf-8") as f:
        manifest = json.load(f)
    written = 0
    for level, topics in by_level.items():
        relative = f"grammar/{level.lower()}.json"
        out_path = os.path.join(CONTENT, relative)
        listed = any(entry.get("path") == relative for entry in manifest["files"])
        if not topics:
            if os.path.exists(out_path):
                os.remove(out_path)
            manifest["files"] = [entry for entry in manifest["files"] if entry.get("path") != relative]
            continue
        os.makedirs(os.path.dirname(out_path), exist_ok=True)
        with open(out_path, "w", encoding="utf-8") as f:
            json.dump({"schema": 1, "level": level, "topics": topics}, f, ensure_ascii=False, indent=1)
            f.write("\n")
        written += len(topics)
        if not listed:
            manifest["files"].append({"path": relative, "kind": "grammar"})
    manifest["files"].sort(key=lambda entry: entry["path"])
    with open(manifest_path, "w", encoding="utf-8") as f:
        json.dump(manifest, f, ensure_ascii=False, indent=2)
        f.write("\n")
    print(f"Built {written} grammar topics: " + ", ".join(f"{lv} {len(t)}" for lv, t in by_level.items()))


if __name__ == "__main__":
    main()
