#!/usr/bin/env python3 -I
"""Build phrases and contractions: data/generated/{phrases,contractions}/*.json -> content/.

Outputs (same item schema as words, SPEC §6.2):
- content/phrases/phrases.json            kind "phrase", ids "p.give-up"
- content/contractions/contractions.json  kind "contraction", ids "c.don't"

Every item gets a `rank`: its place in the single shared queue of new items (SPEC §6.5). It is the
largest of
- the NGSL rank of its hardest word (a phrase comes after the words it is made of),
- the category floor (idioms from B1, reductions and phrasal verbs from A2, …),
- its usefulness slot: floor + position in the writer's list × spacing, so phrases are spread over
  the queue instead of arriving all at once.
"""

import os
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from common import BUILD, CONTENT, GENERATED, read_json, tokens, write_json  # noqa: E402
from item_schema import check_file, known_vocabulary, normalize  # noqa: E402

FRAGMENTS = {"s", "t", "m", "re", "ll", "d", "ve"}
# category: (floor rank, spacing between consecutive items of the list)
PLACEMENT = {
    "standard": (1, 3),
    "reduction": (501, 12),
    "chunk": (101, 6),
    "phrasal": (301, 10),
    "idiom": (1201, 12),
}
# Lists written as two parallel series (discourse markers, conversational chunks) are interleaved.
SERIES = {"chunk-1": "chunk-a", "chunk-2": "chunk-a", "chunk-3": "chunk-b", "chunk-4": "chunk-b"}
LAST_RANK = 2809


def word_ranks():
    words = read_json(os.path.join(BUILD, "ngsl_base.json"))
    spoken_path = os.path.join(BUILD, "spoken_base.json")
    if os.path.exists(spoken_path):
        words += read_json(spoken_path)
    rank_of = {}
    for w in words:
        for form in w["forms"]:
            rank_of[form] = min(rank_of.get(form, 10**6), w["rank"])
    return rank_of


def hardest(text, rank_of):
    ranks = [rank_of.get(t, LAST_RANK) for t in tokens(text) if t not in FRAGMENTS]
    return max(ranks, default=1)


def load(folder, kind, known):
    """[(file stem, category, items)] in file-name order; exits on problems."""
    directory = os.path.join(GENERATED, folder)
    files = sorted(f for f in os.listdir(directory) if f.endswith(".json")) if os.path.isdir(directory) else []
    result, problems = [], []
    for name in files:
        data = read_json(os.path.join(directory, name))
        problems.extend(f"{name}: {p}" for p in check_file(data, kind, known))
        result.append((name[:-5], data.get("category"), data.get("items", [])))
    if problems:
        print("\n".join(problems[:50]))
        sys.exit(f"{len(problems)} problems in data/generated/{folder}")
    return result


def place(groups, rank_of, rank_text):
    """Adds `rank` to every item. groups: [(stem, category, items)]."""
    series = {}
    for stem, category, items in groups:
        series.setdefault(SERIES.get(stem, category), []).extend((category, item) for item in items)
    placed = []
    for members in series.values():
        for position, (category, item) in enumerate(members):
            floor, spacing = PLACEMENT[category]
            item["rank"] = max(floor, hardest(rank_text(item), rank_of), floor + position * spacing)
            placed.append((category, item))
    return placed


def phrase_entry(category, item):
    informal = item["register"] in ("informal", "very-informal")
    entry = {
        "id": "p." + normalize(item["lemma"]).replace(" ", "-"),
        "kind": "phrase",
        "category": category,
        "lemma": item["lemma"],
        "rank": item["rank"],
        "freq": 0,
        "pos": ["verb"] if category == "phrasal" else [],
        "meanings": item["meanings"],
        "forms": [normalize(f) for f in item["forms"]],
        "collocations": [],
        "synonyms": item["synonyms"],
        "examples": item["examples"],
        "definition": item["definition"],
        "tags": ["informal"] if informal else [],
        "register": item["register"],
    }
    if item.get("variants"):
        entry["accepted"] = item["variants"]
    if item.get("note"):
        entry["note"] = item["note"]
    return entry


def contraction_entry(category, item):
    return {
        "id": "c." + normalize(item["lemma"]),
        "kind": "contraction",
        "category": category,
        "lemma": item["lemma"],
        "rank": item["rank"],
        "freq": 0,
        "pos": [],
        "meanings": item["meanings"],
        "forms": [normalize(item["lemma"])],
        "collocations": [],
        "synonyms": [],
        "examples": item["examples"],
        "definition": "short for " + " / ".join(item["full"]),
        "tags": [] if category == "standard" else ["informal"],
        "register": item["register"],
        "full": item["full"],
        "note": item["note"],
    }


def build(folder, kind, out_path, list_name, make_entry, rank_text, rank_of, known):
    groups = load(folder, kind, known)
    if not groups:
        print(f"{folder}: nothing generated yet")
        return None
    entries, seen = [], {}
    for category, item in place(groups, rank_of, rank_text):
        entry = make_entry(category, item)
        if entry["id"] in seen:
            print(f"skipped duplicate {entry['lemma']!r} ({category}; kept {seen[entry['id']]})")
            continue
        seen[entry["id"]] = category
        entries.append(entry)
    entries.sort(key=lambda e: (e["rank"], e["id"]))
    write_json(os.path.join(CONTENT, out_path), {"schema": 1, "list": list_name, "words": entries}, compact=True)
    counts = {}
    for e in entries:
        counts[e["category"]] = counts.get(e["category"], 0) + 1
    print(f"{out_path}: {len(entries)} items {counts}")
    return out_path


def main():
    rank_of = word_ranks()
    known = known_vocabulary()
    built = [
        build(
            "phrases", "phrase", "phrases/phrases.json", "phrases", phrase_entry,
            lambda item: item["lemma"], rank_of, known,
        ),
        build(
            "contractions", "contraction", "contractions/contractions.json", "contractions",
            contraction_entry, lambda item: item["full"][0], rank_of, known,
        ),
    ]
    manifest_path = os.path.join(CONTENT, "manifest.json")
    manifest = read_json(manifest_path)
    kinds = {"phrases/phrases.json": "phrases", "contractions/contractions.json": "contractions"}
    for path in built:
        if path and not any(entry.get("path") == path for entry in manifest["files"]):
            manifest["files"].append({"path": path, "kind": kinds[path]})
    manifest["files"].sort(key=lambda entry: entry["path"])
    write_manifest(manifest_path, manifest)


def write_manifest(path, manifest):
    import json

    with open(path, "w", encoding="utf-8") as f:
        json.dump(manifest, f, ensure_ascii=False, indent=2)
        f.write("\n")


if __name__ == "__main__":
    main()
