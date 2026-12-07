#!/usr/bin/env python3 -I
"""NGSL-Spoken 1.2 -> the overlap with the NGSL and the Spoken extras (SPEC §6.1).

Inputs: data/build/ngsl_base.json, data/raw/ngsl-spoken/NGSL-Spoken_12_{stats,lemmatized_for_teaching,
with_en_definitions}.csv
Outputs:
- data/build/spoken_overlap.json  {lemma: spoken rank}: these NGSL words get a `spoken` tag.
- data/build/spoken_base.json     the extras, shaped like ngsl_base.json entries.

Overlapping words are not duplicated. An extra is placed in the shared queue among the NGSL words that
are about as common in speech (the median NGSL rank of the overlap words within 25 spoken ranks), so
"two" (spoken rank 71) comes next to NGSL words that are just as common in speech. Its `rank` is that
queue position; `spokenRank` is shown on the card.
"""

import csv
import os
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from common import BUILD, RAW, read_json, word_id, write_json  # noqa: E402

SRC = os.path.join(RAW, "ngsl-spoken")
WINDOW = 25


def read_stats():
    with open(os.path.join(SRC, "NGSL-Spoken_12_stats.csv"), encoding="utf-8-sig", newline="") as f:
        rows = []
        for row in csv.DictReader(f):
            # The spreadsheet export turned "true" into TRUE and lost its numbers.
            rank = row["Rank"].strip()
            rows.append((row["Lemma"].strip().lower(), int(rank) if rank.isdigit() else None))
        return rows


def read_forms():
    forms = {}
    with open(os.path.join(SRC, "NGSL-Spoken_12_lemmatized_for_teaching.csv"), encoding="utf-8-sig") as f:
        for line in f:
            parts = [p.strip().lower() for p in line.strip().split(",") if p.strip()]
            if parts:
                forms[parts[0]] = parts
    return forms


def read_definitions():
    with open(os.path.join(SRC, "NGSL-Spoken_12_with_en_definitions.csv"), encoding="cp1252", newline="") as f:
        return {row["Word"].strip().lower(): " ".join(row["Definition"].split()) for row in csv.DictReader(f)}


def main():
    ngsl = read_json(os.path.join(BUILD, "ngsl_base.json"))
    ngsl_rank = {w["lemma"].lower(): w["rank"] for w in ngsl}
    stats = read_stats()
    forms = read_forms()
    definitions = read_definitions()

    overlap = {lemma: rank for lemma, rank in stats if lemma in ngsl_rank}
    anchors = sorted((rank, ngsl_rank[lemma]) for lemma, rank in overlap.items() if rank is not None)
    extras = []
    for lemma, spoken_rank in stats:
        if lemma in ngsl_rank:
            continue
        if spoken_rank is None:
            sys.exit(f"spoken extra {lemma!r} has no rank")
        # Its place in the shared queue: the median NGSL rank of the overlap words that are about as
        # common in speech (a window of spoken ranks around it).
        near = sorted(ngsl for rank, ngsl in anchors if abs(rank - spoken_rank) <= WINDOW)
        queue_rank = near[len(near) // 2] if near else 1
        # Cardinal forms only: "three, threes"; ordinals (third) are separate words.
        own = [f for f in forms.get(lemma, [lemma]) if f == lemma or f == lemma + "s"]
        definition = definitions.get(lemma, "")
        if not definition:
            sys.exit(f"no definition for spoken extra {lemma!r}")
        extras.append(
            {
                "id": word_id(lemma),
                "lemma": lemma,
                "rank": queue_rank,
                "spokenRank": spoken_rank,
                "freq": 0,
                "forms": own or [lemma],
                "definition": definition,
            }
        )
    extras.sort(key=lambda w: (w["rank"], w["spokenRank"]))
    write_json(os.path.join(BUILD, "spoken_overlap.json"), overlap)
    write_json(os.path.join(BUILD, "spoken_base.json"), extras)
    print(f"spoken: {len(stats)} lemmas, {len(overlap)} overlap with NGSL, {len(extras)} extras")
    print("extras:", ", ".join(f"{w['lemma']}@{w['rank']}" for w in extras))


if __name__ == "__main__":
    main()
