"""The schema of generated phrases and contractions and its checks (SPEC §6.2).

Generated files:
- data/generated/phrases/<category>-N.json  {"category": "phrasal" | "chunk" | "idiom", "items": [...]}
- data/generated/contractions/<category>.json  {"category": "standard" | "reduction", "items": [...]}

Used by check_items.py (while generating) and build_items.py (before building content/).
"""

import os
import re

from common import BUILD, CYRILLIC_RE, LATIN_RE, read_json, tokens

PHRASE_CATEGORIES = {"phrasal", "chunk", "idiom"}
CONTRACTION_CATEGORIES = {"standard", "reduction"}
REGISTERS = {"neutral", "formal", "informal", "very-informal"}
MAX_EXAMPLE_WORDS = 14
# Example words outside the NGSL + Spoken vocabulary (names and the item's own words not counted).
MAX_UNKNOWN_PER_EXAMPLE = 1
LEMMA_RE = re.compile(r"^[A-Za-z'][A-Za-z' \-]*[A-Za-z]$")
ENGLISH_RE = re.compile(r"^[A-Za-z0-9 ,.'?!\-;:\"()$%]+$")
SYNONYM_RE = re.compile(r"^[a-z][a-z' \-]*[a-z]$")


def known_vocabulary():
    words = read_json(os.path.join(BUILD, "ngsl_base.json"))
    spoken_path = os.path.join(BUILD, "spoken_base.json")
    if os.path.exists(spoken_path):
        words += read_json(spoken_path)
    known = set()
    for w in words:
        known.update(w["forms"])
    # Pieces of contractions ("it's" -> it, s) and common names never make a sentence hard.
    known.update({"s", "t", "m", "re", "ll", "d", "ve", "ok", "okay"})
    return known


def normalize(text):
    return " ".join(text.lower().replace("’", "'").split())


def find_form(sentence, forms):
    """The first form found in the sentence as whole words (case-insensitive), or None."""
    low = sentence.lower().replace("’", "'")
    for form in sorted(forms, key=len, reverse=True):
        pattern = r"(?<![A-Za-z'])" + re.escape(form) + r"(?![A-Za-z'])"
        if re.search(pattern, low):
            return form
    return None


def is_russian(text, allow_latin=False, limit=None):
    if not isinstance(text, str) or not text.strip() or not CYRILLIC_RE.search(text):
        return False
    if limit is not None and len(text) > limit:
        return False
    return allow_latin or not LATIN_RE.search(text)


def check_item(item, kind, category, known):
    """Problems of one generated phrase (kind "phrase") or contraction (kind "contraction")."""
    problems = []
    lemma = item.get("lemma") if isinstance(item, dict) else None
    label = lemma if isinstance(lemma, str) else "?"

    def bad(message):
        problems.append(f"{label}: {message}")

    if not isinstance(item, dict):
        return ["item must be an object"]
    if kind == "phrase":
        allowed = {"lemma", "meanings", "forms", "register", "synonyms", "definition", "examples", "note", "variants"}
        required = {"lemma", "meanings", "forms", "register", "synonyms", "definition", "examples"}
    else:
        allowed = {"lemma", "full", "meanings", "register", "note", "examples"}
        required = allowed
    missing = required - set(item)
    if missing:
        bad(f"missing keys {sorted(missing)}")
    extra = set(item) - allowed
    if extra:
        bad(f"unknown keys {sorted(extra)}")
    if not isinstance(lemma, str) or not LEMMA_RE.match(lemma) or "  " in lemma:
        bad("lemma must be plain English words (letters, apostrophes, spaces, hyphens), no end punctuation")
        return problems

    if kind == "phrase" and len(lemma.split()) < 2:
        bad("a phrase has at least two words (single words belong to the word lists)")

    register = item.get("register")
    if register not in REGISTERS:
        bad(f"register must be one of {sorted(REGISTERS)}")
    if kind == "contraction":
        if category == "standard" and register != "neutral":
            bad("standard contractions are neutral")
        if category == "reduction" and register not in {"informal", "very-informal"}:
            bad("reductions are informal or very-informal")
        if "'" not in lemma and category == "standard":
            bad("a standard contraction has an apostrophe")
        if " " in lemma:
            bad("a contraction is one word (answer checking replaces word by word)")

    meanings = item.get("meanings")
    if not isinstance(meanings, list) or not 1 <= len(meanings) <= (1 if kind == "contraction" else 2):
        bad("meanings: 1-2 for a phrase, exactly 1 for a contraction")
        meanings = []
    for m in meanings:
        if not isinstance(m, dict) or set(m) != {"ru", "hint"}:
            bad("meaning needs exactly 'ru' and 'hint'")
            continue
        if not is_russian(m["ru"], limit=48):
            bad(f"meaning ru must be short Russian (<= 48 chars) without Latin letters: {m['ru']!r}")
        if not is_russian(m["hint"], allow_latin=True, limit=60):
            bad(f"hint must be short Russian (<= 60 chars): {m['hint']!r}")

    if kind == "phrase":
        forms = item.get("forms")
        if not isinstance(forms, list) or not forms or not all(isinstance(f, str) and f.strip() for f in forms):
            bad("forms must be a non-empty list of strings")
            forms = [lemma]
        forms = [normalize(f) for f in forms]
        if normalize(lemma) not in forms:
            bad("forms must include the lemma")
        if len(set(forms)) != len(forms):
            bad("forms must not repeat")
        synonyms = item.get("synonyms")
        if not isinstance(synonyms, list) or len(synonyms) > 3:
            bad("synonyms: a list of 0-3")
            synonyms = []
        for s in synonyms:
            if not isinstance(s, str) or not SYNONYM_RE.match(s) or normalize(s) == normalize(lemma):
                bad(f"synonym must be lowercase English, not the phrase itself: {s!r}")
        variants = item.get("variants", [])
        if not isinstance(variants, list) or len(variants) > 3:
            bad("variants: a list of 0-3")
            variants = []
        for v in variants:
            if not isinstance(v, str) or not LEMMA_RE.match(v) or normalize(v) == normalize(lemma):
                bad(f"variant must be another way to write the same phrase: {v!r}")
        definition = item.get("definition")
        if not isinstance(definition, str) or not ENGLISH_RE.match(definition) or len(definition) > 90:
            bad(f"definition must be short easy English (<= 90 chars): {definition!r}")
    else:
        full = item.get("full")
        if not isinstance(full, list) or not 1 <= len(full) <= 5:
            bad("full: 1-5 full forms, main first")
            full = []
        for f in full:
            if not isinstance(f, str) or not LEMMA_RE.match(f) or normalize(f) == normalize(lemma):
                bad(f"full form must be English words: {f!r}")
        forms = [normalize(lemma)]

    note = item.get("note")
    if note is not None and not is_russian(note, allow_latin=True, limit=200):
        bad(f"note must be Russian, <= 200 chars: {note!r}")
    if kind == "contraction" and note is None:
        bad("a contraction needs a Russian note")

    examples = item.get("examples")
    if not isinstance(examples, list) or len(examples) != 2:
        bad("examples: exactly 2 required")
        examples = []
    own = set(tokens(" ".join(forms)))
    seen = set()
    for e in examples:
        if not isinstance(e, dict) or set(e) != {"en", "ru"}:
            bad("example needs exactly 'en' and 'ru'")
            continue
        en = e["en"]
        if not isinstance(en, str) or not ENGLISH_RE.match(en) or not en[:1].isupper():
            bad(f"example en must be an English sentence with straight apostrophes: {en!r}")
            continue
        if len(en.split()) > MAX_EXAMPLE_WORDS:
            bad(f"example has more than {MAX_EXAMPLE_WORDS} words: {en!r}")
        if en.rstrip()[-1:] not in ".?!":
            bad(f"example must end with . ? or !: {en!r}")
        if find_form(en, forms) is None:
            bad(f"example must contain the item (one of {forms}) as whole words: {en!r}")
        raw = en.split()
        names = {w.strip(".,?!:;\"()").lower() for i, w in enumerate(raw) if i > 0 and w[:1].isupper()}
        unknown = [t for t in tokens(en) if t not in known and t not in own and t not in names]
        if len(unknown) > MAX_UNKNOWN_PER_EXAMPLE:
            bad(f"example uses rare words {unknown}; use simpler words: {en!r}")
        if not is_russian(e["ru"]):
            bad(f"example ru must be Russian without Latin letters: {e['ru']!r}")
        key = normalize(en)
        if key in seen:
            bad("the two examples are the same")
        seen.add(key)
    return problems


def check_file(data, kind, known):
    """Problems of a whole generated file."""
    categories = PHRASE_CATEGORIES if kind == "phrase" else CONTRACTION_CATEGORIES
    if not isinstance(data, dict) or data.get("category") not in categories or not isinstance(data.get("items"), list):
        return [f'top level must be {{"category": one of {sorted(categories)}, "items": [...]}}']
    problems = []
    lemmas = set()
    for item in data["items"]:
        problems.extend(check_item(item, kind, data["category"], known))
        if isinstance(item, dict) and isinstance(item.get("lemma"), str):
            key = normalize(item["lemma"])
            if key in lemmas:
                problems.append(f"{item['lemma']}: duplicate in this file")
            lemmas.add(key)
    return problems
