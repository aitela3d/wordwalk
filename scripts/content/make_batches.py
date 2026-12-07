#!/usr/bin/env python3 -I
"""Step 3 of the word pipeline: split NGSL into generation batches -> data/build/batches/batch-NN.json.

Each batch item has everything the writer needs: the headword, rank, level, easy-English definition,
the forms that count as "a form of the headword", and up to 6 Tatoeba candidates.
"""

import os
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from common import BUILD, level_for_rank, read_json, write_json  # noqa: E402

BATCH_SIZE = 50
CANDIDATES = 6


def batch_name(number, list_name="ngsl"):
    return f"spoken-{number:02d}" if list_name == "spoken" else f"batch-{number:02d}"


def main():
    """`--list spoken` makes the batch of the Spoken extras (spoken-01)."""
    list_name = "spoken" if sys.argv[1:] == ["--list", "spoken"] else "ngsl"
    if list_name == "spoken":
        words = read_json(os.path.join(BUILD, "spoken_base.json"))
        candidates = read_json(os.path.join(BUILD, "tatoeba_candidates_spoken.json"))
    else:
        words = read_json(os.path.join(BUILD, "ngsl_base.json"))
        candidates = read_json(os.path.join(BUILD, "tatoeba_candidates.json"))
    out = os.path.join(BUILD, "batches")
    count = 0
    for start in range(0, len(words), BATCH_SIZE):
        count += 1
        items = []
        for w in words[start : start + BATCH_SIZE]:
            items.append(
                {
                    "id": w["id"],
                    "lemma": w["lemma"],
                    "rank": w["rank"],
                    "level": level_for_rank(w["rank"]),
                    "definition": w["definition"],
                    "forms": w["forms"],
                    "candidates": candidates[w["id"]][:CANDIDATES],
                }
            )
        write_json(os.path.join(out, batch_name(count, list_name) + ".json"), {"batch": count, "items": items})
    print(f"{count} batches of up to {BATCH_SIZE} words in {out}")


if __name__ == "__main__":
    main()
