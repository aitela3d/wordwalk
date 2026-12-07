#!/usr/bin/env python3
"""Checks generated story parts: python3 -I scripts/content/check_stories.py a1-1 [a1-2 ...]

Reads data/generated/stories/<part>.json ({"part": ..., "stories": [...]}) and checks every story
against its plan entry (data/build/story_plan.json, made by story_plan.py). Prints the problems and,
for each story, its length and the words above its rank limit. Exit code 1 on any problem.
"""

import os
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))

from common import BUILD, CONTENT, GENERATED, read_json  # noqa: E402
from story_schema import check_story, lemma_table, rank_table, vocabulary, word_count  # noqa: E402


def content_items():
    items = []
    for path in ("words/ngsl.json", "words/spoken.json", "contractions/contractions.json"):
        items += read_json(os.path.join(CONTENT, path))["words"]
    return items


def check_part(part, plan, rank_of, lemma_of, verbose=True):
    entries = [e for e in plan if e["part"] == part]
    path = os.path.join(GENERATED, "stories", f"{part}.json")
    if not os.path.exists(path):
        return [f"{part}: {os.path.relpath(path)} is missing"]
    try:
        data = read_json(path)
    except ValueError as error:
        return [f"{part}: not valid JSON: {error}"]
    stories = data.get("stories") if isinstance(data, dict) else None
    if data.get("part") != part or not isinstance(stories, list):
        return [f"{part}: needs {{\"part\": \"{part}\", \"stories\": [...]}}"]
    problems = []
    by_id = {s.get("id"): s for s in stories if isinstance(s, dict)}
    expected = [e["id"] for e in entries]
    if [s.get("id") for s in stories if isinstance(s, dict)] != expected:
        problems.append(f"{part}: stories must be exactly, in order: {', '.join(expected)}")
    for entry in entries:
        story = by_id.get(entry["id"])
        if story is None:
            continue
        problems += check_story(story, entry, rank_of, lemma_of)
        if verbose:
            total, above = vocabulary(story, entry["limit"], rank_of)
            words = sorted({t for t, _ in above})
            print(f"  {entry['id']}: {word_count(story)} words, {len(above)}/{total} above {entry['limit']}"
                  + (f" ({', '.join(words)})" if words else ""))
    return problems


def main():
    parts = sys.argv[1:]
    if not parts:
        print(__doc__)
        return 2
    plan = read_json(os.path.join(BUILD, "story_plan.json"))
    items = content_items()
    rank_of, lemma_of = rank_table(items), lemma_table(items)
    problems = []
    for part in parts:
        print(part)
        problems += check_part(part, plan, rank_of, lemma_of)
    if problems:
        print(f"{len(problems)} problem(s):")
        for problem in problems:
            print(f"  - {problem}")
        return 1
    print("OK")
    return 0


if __name__ == "__main__":
    sys.exit(main())
