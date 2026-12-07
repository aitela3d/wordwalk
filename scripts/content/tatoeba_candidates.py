#!/usr/bin/env python3 -I
"""Step 2 of the word pipeline: pick Tatoeba English–Russian example candidates for every NGSL lemma.

Inputs: data/build/ngsl_base.json, data/raw/tatoeba/{eng_sentences,rus_sentences,eng-rus_links}.tsv.bz2
Output: data/build/tatoeba_candidates.json  {word id: [{"en_id", "en", "ru": [{"id", "text"}]}]}

With `--list spoken` it picks candidates for the Spoken extras (data/build/spoken_base.json) instead,
treating NGSL words and the extras as known vocabulary -> data/build/tatoeba_candidates_spoken.json.

A good example (SPEC §6.3): at most 12 words, contains a form of the headword, made mostly of
higher-frequency words. Candidates are ranked; the generation step picks the final two.
"""

import bz2
import heapq
import os
import re
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from common import BUILD, CYRILLIC_RE, LATIN_RE, RAW, read_json, tokens, write_json  # noqa: E402

KEEP_PER_WORD = 8
POOL_PER_WORD = 60
MAX_WORDS = 12
MIN_WORDS = 3
# Pieces of contractions ("it's" -> it, s). They never decide whether a sentence fits.
FRAGMENTS = {"s", "t", "m", "re", "ll", "d", "ve"}
EN_OK = re.compile(r"^[A-Z][A-Za-z0-9 ,.'’?!\-]*[.?!]$")
RU_OK = re.compile(r"^[А-ЯЁ0-9«\"—\-][А-Яа-яЁё0-9 ,.:;'’\"«»?!\-—–]*[.?!…»\"]$")


def read_tsv(path, wanted=None):
    with bz2.open(path, "rt", encoding="utf-8") as f:
        for line in f:
            parts = line.rstrip("\n").split("\t")
            if len(parts) < 3:
                continue
            sid = int(parts[0])
            if wanted is None or sid in wanted:
                yield sid, parts[2].strip()


def main():
    spoken = sys.argv[1:] == ["--list", "spoken"]
    ngsl = read_json(os.path.join(BUILD, "ngsl_base.json"))
    words = read_json(os.path.join(BUILD, "spoken_base.json")) if spoken else ngsl
    vocabulary = ngsl + words if spoken else ngsl
    src = os.path.join(RAW, "tatoeba")

    # token -> best (lowest) rank of a known lemma that has this form; token -> target words that own it
    rank_of = {}
    owners = {}
    for w in vocabulary:
        for form in w["forms"]:
            rank_of[form] = min(rank_of.get(form, 10**6), w["rank"])
    for w in words:
        for form in w["forms"]:
            if form not in FRAGMENTS:
                owners.setdefault(form, []).append(w)

    links = {}
    with bz2.open(os.path.join(src, "eng-rus_links.tsv.bz2"), "rt", encoding="utf-8") as f:
        for line in f:
            a, b = line.split("\t")
            links.setdefault(int(a), []).append(int(b))

    ru_wanted = set()
    english = {}
    for sid, text in read_tsv(os.path.join(src, "eng_sentences.tsv.bz2"), set(links)):
        n_words = len(text.split())
        if MIN_WORDS <= n_words <= MAX_WORDS and EN_OK.match(text) and "  " not in text:
            english[sid] = text
            ru_wanted.update(links[sid])

    russian = {}
    for sid, text in read_tsv(os.path.join(src, "rus_sentences.tsv.bz2"), ru_wanted):
        if CYRILLIC_RE.search(text) and not LATIN_RE.search(text) and RU_OK.match(text) and len(text.split()) <= 16:
            russian[sid] = text

    pools = {w["id"]: [] for w in words}
    for sid, text in english.items():
        ru = [r for r in links[sid] if r in russian]
        if not ru:
            continue
        raw_words = text.split()
        toks = tokens(text)
        capitalized = {t.lower().strip(".,?!'’") for i, t in enumerate(raw_words) if i > 0 and t[:1].isupper()}
        unknown = [t for t in toks if t not in rank_of and t not in FRAGMENTS and t not in capitalized]
        if len(unknown) > 1:
            continue
        names = len(capitalized - {"i"})
        seen = set()
        for t in toks:
            for w in owners.get(t, ()):
                if w["id"] in seen:
                    continue
                seen.add(w["id"])
                ceiling = max(1000, w["rank"])
                other = [rank_of[x] for x in toks if x in rank_of and x not in w["forms"] and x not in FRAGMENTS]
                over = sum(1 for r in other if r > ceiling)
                hardest = max(other, default=0)
                # Lower is better: unknown words, words above the level, the hardest word, names, length.
                score = (len(unknown) * 3 + over * 2, hardest // 250, names, abs(len(raw_words) - 7))
                entry = (tuple(-x for x in score), -sid, sid)
                pool = pools[w["id"]]
                if len(pool) < POOL_PER_WORD:
                    heapq.heappush(pool, entry)
                elif entry > pool[0]:
                    heapq.heapreplace(pool, entry)

    result = {}
    empty = []
    for w in words:
        best = sorted(pools[w["id"]], reverse=True)
        chosen = []
        seen_text = set()
        tom = 0
        for _, _, sid in best:
            text = english[sid]
            key = " ".join(tokens(text))
            if key in seen_text:
                continue
            if "Tom" in text or "Mary" in text:
                if tom >= KEEP_PER_WORD // 2:
                    continue
                tom += 1
            seen_text.add(key)
            ru_ids = sorted(r for r in links[sid] if r in russian)[:2]
            chosen.append({"en_id": sid, "en": text, "ru": [{"id": r, "text": russian[r]} for r in ru_ids]})
            if len(chosen) == KEEP_PER_WORD:
                break
        if not chosen:
            empty.append(w["lemma"])
        result[w["id"]] = chosen
    name = "tatoeba_candidates_spoken.json" if spoken else "tatoeba_candidates.json"
    write_json(os.path.join(BUILD, name), result, compact=True)
    counts = [len(v) for v in result.values()]
    print(
        f"english kept {len(english)}, russian kept {len(russian)}; "
        f"words with candidates {sum(1 for c in counts if c)}/{len(counts)}, "
        f"with >=2: {sum(1 for c in counts if c >= 2)}; none: {len(empty)} e.g. {empty[:15]}"
    )


if __name__ == "__main__":
    main()
