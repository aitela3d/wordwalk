"""The schema of generated word data (data/generated/words/batch-NN.json) and its checks.

Used by check_batch.py (per batch, while generating) and build_words.py (before merging).
"""

import re

from common import CYRILLIC_RE, LATIN_RE, tokens

POS = {
    "noun",
    "verb",
    "adjective",
    "adverb",
    "pronoun",
    "preposition",
    "conjunction",
    "determiner",
    "article",
    "number",
    "interjection",
    "modal",
}
TAGS = {"informal"}
MAX_EXAMPLE_WORDS = 12
ENGLISH_RE = re.compile(r"^[A-Za-z0-9 ,.'’?!\-;:\"()]+$")
SYNONYM_RE = re.compile(r"^[a-z][a-z' \-]*[a-z]$")


def headword_forms(base):
    return set(base["forms"]) | {base["lemma"].lower()}


def contains_form(text, forms):
    return any(t in forms for t in tokens(text))


def is_russian(text, allow_latin=False):
    if not isinstance(text, str) or not text.strip() or not CYRILLIC_RE.search(text):
        return False
    return allow_latin or not LATIN_RE.search(text)


def check_item(item, base, candidates):
    """Returns a list of problems (empty when the item is fine)."""
    problems = []
    lemma = base["lemma"]
    forms = headword_forms(base)

    def bad(message):
        problems.append(f"{base['id']}: {message}")

    allowed = {"id", "pos", "meanings", "collocations", "synonyms", "examples", "tags"}
    extra = set(item) - allowed
    if extra:
        bad(f"unknown keys {sorted(extra)}")

    pos = item.get("pos")
    if not isinstance(pos, list) or not pos or any(p not in POS for p in pos) or len(set(pos)) != len(pos):
        bad(f"pos must be a non-empty list from {sorted(POS)}")

    meanings = item.get("meanings")
    if not isinstance(meanings, list) or not 1 <= len(meanings) <= 3:
        bad("meanings: 1-3 required")
        meanings = []
    for m in meanings:
        if not isinstance(m, dict) or set(m) != {"ru", "hint"}:
            bad("meaning needs exactly 'ru' and 'hint'")
            continue
        if not is_russian(m["ru"]) or len(m["ru"]) > 48:
            bad(f"meaning ru must be short Russian without Latin letters: {m['ru']!r}")
        if not is_russian(m["hint"], allow_latin=True) or len(m["hint"]) > 60:
            bad(f"hint must be short Russian: {m['hint']!r}")

    collocations = item.get("collocations")
    if not isinstance(collocations, list) or not 2 <= len(collocations) <= 3:
        bad("collocations: 2-3 required")
        collocations = []
    for c in collocations:
        if not isinstance(c, dict) or set(c) != {"en", "ru"}:
            bad("collocation needs exactly 'en' and 'ru'")
            continue
        if not isinstance(c["en"], str) or not ENGLISH_RE.match(c["en"]) or not contains_form(c["en"], forms):
            bad(f"collocation en must be English and contain a form of '{lemma}': {c['en']!r}")
        if not is_russian(c["ru"]):
            bad(f"collocation ru must be Russian without Latin letters: {c['ru']!r}")

    synonyms = item.get("synonyms")
    if not isinstance(synonyms, list) or len(synonyms) > 3:
        bad("synonyms: a list of 0-3")
        synonyms = []
    for s in synonyms:
        if not isinstance(s, str) or not SYNONYM_RE.match(s) or s == lemma.lower():
            bad(f"synonym must be a lowercase English word or phrase, not the headword: {s!r}")

    tags = item.get("tags", [])
    if not isinstance(tags, list) or any(t not in TAGS for t in tags):
        bad(f"tags must be a subset of {sorted(TAGS)}")

    examples = item.get("examples")
    if not isinstance(examples, list) or len(examples) != 2:
        bad("examples: exactly 2 required")
        examples = []
    by_id = {c["en_id"]: c for c in candidates}
    seen = set()
    for e in examples:
        if not isinstance(e, dict):
            bad("example must be an object")
            continue
        keys = set(e)
        if keys == {"en_id", "ru_id"} or keys == {"en_id", "ru"}:
            candidate = by_id.get(e["en_id"])
            if candidate is None:
                bad(f"en_id {e['en_id']} is not one of this word's Tatoeba candidates")
                continue
            en = candidate["en"]
            if "ru_id" in e and e["ru_id"] not in {r["id"] for r in candidate["ru"]}:
                bad(f"ru_id {e['ru_id']} is not a translation of en_id {e['en_id']}")
            if "ru" in e and not is_russian(e["ru"]):
                bad(f"example ru must be Russian without Latin letters: {e['ru']!r}")
        elif keys == {"en", "ru"}:
            en = e["en"]
            if not isinstance(en, str) or not ENGLISH_RE.match(en) or not en[:1].isupper():
                bad(f"example en must be an English sentence: {en!r}")
                continue
            if len(en.split()) > MAX_EXAMPLE_WORDS:
                bad(f"example has more than {MAX_EXAMPLE_WORDS} words: {en!r}")
            if not en.rstrip()[-1:] in ".?!":
                bad(f"example must end with . ? or !: {en!r}")
            if not is_russian(e["ru"]):
                bad(f"example ru must be Russian without Latin letters: {e['ru']!r}")
        else:
            bad("example must be {en_id, ru_id}, {en_id, ru} or {en, ru}")
            continue
        if not contains_form(en, forms):
            bad(f"example must contain a form of '{lemma}' ({', '.join(sorted(forms))}): {en!r}")
        key = " ".join(tokens(en))
        if key in seen:
            bad("the two examples are the same")
        seen.add(key)
    return problems
