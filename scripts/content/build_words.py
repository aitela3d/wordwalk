#!/usr/bin/env python3 -I
"""Step 4 of the word pipeline: merge base data + generated batches -> content/words/{ngsl,spoken}.json.

NGSL words that are also in NGSL-Spoken get a `spoken` tag and their `spokenRank` (spoken.py); the
Spoken extras (kind "spoken") are built from data/build/spoken_base.json and data/generated/spoken/.

Tatoeba sentence texts are looked up by id in the downloaded dumps, so the shipped file carries the
exact text and both ids (attribution, SPEC §6.1). Verb forms come from irregular_verbs.py and the NGSL
form lists, never from generated text.

Usage: python3 -I scripts/content/build_words.py [--partial]
  --partial  build from the batches that exist (development only; the validator rejects it).
"""

import bz2
import json
import os
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from common import BUILD, CONTENT, GENERATED, RAW, read_json, write_json  # noqa: E402
from irregular_verbs import IRREGULAR, MODALS, REGULAR_IN_US, is_irregular, regular_past  # noqa: E402
from make_batches import batch_name  # noqa: E402
from word_schema import check_item  # noqa: E402

# Verbs whose senses have different past forms (lie = лежать / лгать, hang = вешать / казнить).
VERB_OVERRIDES = {
    "lie": (["lay", "lied"], ["lain", "lied"]),
    "hang": (["hung"], ["hung"]),
    "found": (["founded"], ["founded"]),
    "wound": (["wounded"], ["wounded"]),
}


def lookup_sentences(path, wanted):
    found = {}
    if not wanted:
        return found
    with bz2.open(path, "rt", encoding="utf-8") as f:
        for line in f:
            parts = line.rstrip("\n").split("\t")
            if len(parts) >= 3 and int(parts[0]) in wanted:
                found[int(parts[0])] = parts[2].strip()
    return found


def regular_forms(lemma, forms):
    past = sorted((f for f in forms if f != lemma and f.endswith("ed")), key=len)
    return past[0] if past else regular_past(lemma)


def verb_forms(lemma, forms):
    if lemma in VERB_OVERRIDES:
        past, participle = VERB_OVERRIDES[lemma]
        return {"past": past, "participle": participle, "irregular": lemma not in ("found", "wound")}
    if lemma in IRREGULAR and lemma not in REGULAR_IN_US:
        past, participle = IRREGULAR[lemma]
        return {"past": past, "participle": participle, "irregular": is_irregular(lemma)}
    if lemma in IRREGULAR:
        past, participle = IRREGULAR[lemma]
        return {"past": past, "participle": participle, "irregular": False}
    regular = regular_forms(lemma, forms)
    return {"past": [regular], "participle": [regular], "irregular": False}


def main():
    partial = "--partial" in sys.argv
    overlap = read_json(os.path.join(BUILD, "spoken_overlap.json"))
    build_list("ngsl", partial, overlap)
    build_list("spoken", partial, overlap)


def build_list(list_name, partial, overlap):
    spoken = list_name == "spoken"
    words = read_json(os.path.join(BUILD, "spoken_base.json" if spoken else "ngsl_base.json"))
    candidates = read_json(os.path.join(BUILD, "tatoeba_candidates_spoken.json" if spoken else "tatoeba_candidates.json"))
    generated = {}
    number = 0
    while True:
        number += 1
        path = os.path.join(GENERATED, "spoken" if spoken else "words", batch_name(number, list_name) + ".json")
        if not os.path.exists(path):
            break
        for item in read_json(path)["items"]:
            generated[item["id"]] = item
    missing = [w["id"] for w in words if w["id"] not in generated]
    if missing and not partial:
        sys.exit(f"{len(missing)} words have no generated data yet (first: {missing[:5]}); use --partial")

    problems = []
    en_ids, ru_ids = set(), set()
    for w in words:
        item = generated.get(w["id"])
        if item is None:
            continue
        problems.extend(check_item(item, w, candidates[w["id"]]))
        for e in item["examples"]:
            if "en_id" in e:
                en_ids.add(e["en_id"])
            if "ru_id" in e:
                ru_ids.add(e["ru_id"])
    if problems:
        print("\n".join(problems[:50]))
        sys.exit(f"{len(problems)} problems in generated word data")

    src = os.path.join(RAW, "tatoeba")
    english = lookup_sentences(os.path.join(src, "eng_sentences.tsv.bz2"), en_ids)
    russian = lookup_sentences(os.path.join(src, "rus_sentences.tsv.bz2"), ru_ids)

    out = []
    for w in words:
        item = generated.get(w["id"])
        if item is None:
            continue
        examples = []
        for e in item["examples"]:
            example = {}
            if "en_id" in e:
                example["en"] = english[e["en_id"]]
                example["enTatoeba"] = e["en_id"]
            else:
                example["en"] = e["en"]
            if "ru_id" in e:
                example["ru"] = russian[e["ru_id"]]
                example["ruTatoeba"] = e["ru_id"]
            else:
                example["ru"] = e["ru"]
            examples.append(example)
        tags = item.get("tags", [])
        if not spoken and w["lemma"].lower() in overlap:
            tags = tags + ["spoken"]
        word = {
            "id": w["id"],
            "kind": "spoken" if spoken else "word",
            "lemma": w["lemma"],
            "rank": w["rank"],
            "freq": w["freq"],
            "pos": item["pos"],
            "meanings": item["meanings"],
            "forms": w["forms"],
            "collocations": item["collocations"],
            "synonyms": item["synonyms"],
            "examples": examples,
            "definition": w["definition"],
            "tags": tags,
        }
        spoken_rank = w["spokenRank"] if spoken else overlap.get(w["lemma"].lower())
        if spoken_rank is not None:
            word["spokenRank"] = spoken_rank
        if "verb" in item["pos"] and w["lemma"] not in MODALS:
            word["verb"] = verb_forms(w["lemma"].lower(), w["forms"])
        out.append(word)

    file_path = f"words/{list_name}.json"
    source = "NGSL-Spoken 1.2" if spoken else "NGSL 1.2"
    write_json(
        os.path.join(CONTENT, file_path), {"schema": 1, "list": list_name, "source": source, "words": out}, compact=True
    )
    manifest_path = os.path.join(CONTENT, "manifest.json")
    manifest = read_json(manifest_path)
    if not any(entry.get("path") == file_path for entry in manifest["files"]):
        manifest["files"].append({"path": file_path, "kind": "words"})
        manifest["files"].sort(key=lambda entry: entry["path"])
        with open(manifest_path, "w", encoding="utf-8") as f:
            json.dump(manifest, f, ensure_ascii=False, indent=2)
            f.write("\n")
    tatoeba = sum(1 for x in out for e in x["examples"] if "enTatoeba" in e)
    total = sum(len(x["examples"]) for x in out)
    print(f"{file_path}: {len(out)} words, {tatoeba}/{total} examples from Tatoeba" + (" (PARTIAL)" if missing else ""))


if __name__ == "__main__":
    main()
