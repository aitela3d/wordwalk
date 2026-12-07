"""Graded stories (SPEC §10): the plan, the schema of generated parts and their checks.

The plan has one story per Path unit (the unit of grammar topic g.<level>.<slug> is u.<level>.<slug>,
its story is s.<level>.<slug>) and one level story at the end of each level (s.<level>.level).

Used by story_plan.py, check_stories.py, build_stories.py and scripts/validate_content.py.
"""

import os
import re

from common import CYRILLIC_RE, LATIN_RE, TOKEN_RE, read_json

SYLLABUS = os.path.join(os.path.dirname(os.path.abspath(__file__)), "grammar_syllabus.json")

LEVELS = ("A1", "A2", "B1", "B2")
# NGSL ranks of each level (SPEC §6.5): (last rank of the previous level, last rank of this one).
LEVEL_RANKS = {"A1": (0, 500), "A2": (500, 1200), "B1": (1200, 2000), "B2": (2000, 2809)}
# SPEC §10: story length in words.
LENGTH = {"A1": (60, 120), "A2": (120, 200), "B1": (200, 350), "B2": (350, 500)}
# Every A1 story may use the whole A1 range: no natural text fits in the first units' words (D-036).
RANK_FLOOR = 500
# Everyday words that the NGSL lists rank low or leave out (D-036). They need no gloss.
BASIC = {
    "monday", "tuesday", "wednesday", "thursday", "friday", "saturday", "sunday",
    "january", "february", "march", "april", "may", "june", "july", "august", "september",
    "october", "november", "december", "hi", "hello", "bye", "goodbye", "okay", "ok", "yeah",
    "mom", "dad", "thanks", "sorry", "please", "yes", "no",
}
MAX_EXCEPTIONS = 0.05
MAX_GLOSSARY = 12
KINDS = {"story", "dialogue", "news", "message"}
FRAGMENTS = {"s", "t", "m", "re", "ll", "d", "ve"}
STORY_KEYS = {"id", "title", "kind", "names", "paragraphs", "glossary", "questions"}
ENGLISH_RE = re.compile(r"^[A-Za-z0-9 ,.'?!\-;:\"()$%&]+$")
NAME_RE = re.compile(r"^[A-Z][a-zA-Z'\-]*( [A-Z][a-zA-Z'\-]*)*$")


def syllabus_topics():
    """[(topic id, level, title en, title ru, part)] in syllabus order."""
    result = []
    for part, topics in read_json(SYLLABUS)["parts"].items():
        for topic_id, level, title_en, title_ru in topics:
            result.append((topic_id, level, title_en, title_ru, part))
    return result


def unit_limits(index, count, level):
    """(lowest rank, highest rank) of the words a unit introduces, by its place in the level."""
    lo, hi = LEVEL_RANKS[level]
    start = lo + (hi - lo) * index // count
    end = lo + (hi - lo) * (index + 1) // count
    return start, end


def story_plan(lemma_of_rank):
    """The stories to write, in order. `lemma_of_rank` maps NGSL ranks to lemmas."""
    topics = syllabus_topics()
    plan = []
    for level in LEVELS:
        level_topics = [t for t in topics if t[1] == level]
        count = len(level_topics)
        for index, (topic_id, _, title_en, title_ru, part) in enumerate(level_topics):
            slug = topic_id.split(".", 2)[2]
            start, end = unit_limits(index, count, level)
            featured = [lemma_of_rank[r] for r in range(start + 1, end + 1) if r in lemma_of_rank]
            plan.append({
                "id": f"s.{level.lower()}.{slug}",
                "unit": f"u.{level.lower()}.{slug}",
                "topic": topic_id,
                "topicTitle": {"en": title_en, "ru": title_ru},
                "level": level,
                "part": part,
                "order": index + 1,
                "limit": max(RANK_FLOOR, end),
                "length": list(LENGTH[level]),
                "featured": featured,
                "kind": suggested_kind(level, index),
            })
        last_part = level_topics[-1][4]
        plan.append({
            "id": f"s.{level.lower()}.level",
            "unit": None,
            "topic": None,
            "topicTitle": None,
            "level": level,
            "part": last_part,
            "order": count + 1,
            "limit": LEVEL_RANKS[level][1],
            "length": list(LENGTH[level]),
            "featured": [],
            "kind": "story",
        })
    return plan


def suggested_kind(level, index):
    if level == "A1":
        return ("story", "message", "story", "dialogue")[index % 4]
    return ("story", "dialogue", "news", "story", "message")[index % 5]


def rank_table(items):
    """Single-word forms of content items -> lowest rank (words, spoken extras, reductions)."""
    rank_of = {}
    for item in items:
        for form in item.get("forms", []):
            key = form.lower().replace("’", "'")
            if TOKEN_RE.fullmatch(key):
                rank_of[key] = min(rank_of.get(key, 10**6), item.get("rank", 10**6))
    return rank_of


def lemma_table(items):
    """Single-word forms of NGSL words -> lemma (to count the unit's featured words)."""
    lemma_of = {}
    for item in items:
        if item.get("kind") != "word":
            continue
        for form in item.get("forms", []):
            if TOKEN_RE.fullmatch(form):
                lemma_of.setdefault(form, item["lemma"])
    return lemma_of


def english_text(story):
    return " ".join(s.get("en", "") for p in story.get("paragraphs", []) for s in p if isinstance(s, dict))


def word_count(story):
    return len(english_text(story).split())


def vocabulary(story, limit, rank_of):
    """(token count, [(token, rank)] for every token above the limit), names and fragments skipped."""
    names = set()
    for name in story.get("names", []):
        names.update(TOKEN_RE.findall(name.lower()))
    tokens = [t for t in TOKEN_RE.findall(english_text(story).lower().replace("’", "'"))]
    counted = [t for t in tokens if t not in FRAGMENTS and t not in names and t not in BASIC and t != "i"]
    above = [(t, rank_of.get(t, 10**6)) for t in counted if rank_of.get(t, 10**6) > limit]
    return len(counted), above


def english(text, limit):
    return (
        isinstance(text, str)
        and bool(ENGLISH_RE.match(text))
        and (text[:1].isupper() or text[:1].isdigit() or text[:1] == '"')
        and text.rstrip('"')[-1:] in ".?!"
        and len(text.split()) <= limit
    )


def russian(text, limit):
    return isinstance(text, str) and bool(text.strip()) and bool(CYRILLIC_RE.search(text)) and len(text) <= limit


def check_story(story, entry, rank_of, lemma_of):
    """Problems of one story against its plan entry."""
    sid = entry["id"]
    problems = []

    def bad(message):
        problems.append(f"{sid}: {message}")

    if not isinstance(story, dict):
        return [f"{sid}: story must be an object"]
    if story.get("id") != sid:
        bad(f"id must be {sid!r}")
    missing = STORY_KEYS - set(story)
    extra = set(story) - STORY_KEYS
    if missing:
        bad(f"missing keys {sorted(missing)}")
    if extra:
        bad(f"unknown keys {sorted(extra)}")
    if missing:
        return problems

    title = story["title"]
    if not isinstance(title, dict) or not english(title.get("en", "") + ".", 8) or not russian(title.get("ru"), 60):
        bad("title needs a short English 'en' (no final period) and a Russian 'ru'")
    elif title["en"].rstrip()[-1:] in ".?!":
        bad("the English title must not end with punctuation")

    kind = story["kind"]
    if kind not in KINDS:
        bad(f"kind must be one of {sorted(KINDS)}")

    names = story["names"]
    if not isinstance(names, list) or len(names) > 12 or not all(isinstance(n, str) and NAME_RE.match(n) for n in names):
        bad("names must be a list of at most 12 capitalized proper names")
        names = []
    text = english_text(story)
    for name in names:
        if not re.search(r"\b" + re.escape(name) + r"\b", text):
            bad(f"name {name!r} does not appear in the text")

    paragraphs = story["paragraphs"]
    if not isinstance(paragraphs, list) or not 2 <= len(paragraphs) <= 40:
        bad("paragraphs must be a list of 2-40 paragraphs")
        return problems
    for p_index, paragraph in enumerate(paragraphs, 1):
        if not isinstance(paragraph, list) or not 1 <= len(paragraph) <= 10:
            bad(f"paragraph {p_index} must be a list of 1-10 sentences")
            continue
        speakers = set()
        for s_index, sentence in enumerate(paragraph, 1):
            where = f"paragraph {p_index} sentence {s_index}"
            if not isinstance(sentence, dict):
                bad(f"{where} must be an object")
                continue
            keys = set(sentence)
            allowed = {"en", "ru", "speaker"} if kind == "dialogue" else {"en", "ru"}
            if not {"en", "ru"} <= keys or not keys <= allowed:
                bad(f"{where} needs 'en' and 'ru'" + (" and 'speaker'" if kind == "dialogue" else " only"))
            if not english(sentence.get("en"), 30):
                bad(f"{where}: English must be plain ASCII, start with a capital, end with . ? ! and have ≤ 30 words")
            if not russian(sentence.get("ru"), 400) or LATIN_RE.search(sentence.get("ru", "")) and not _latin_ok(
                sentence.get("ru", ""), names
            ):
                bad(f"{where}: Russian must be Cyrillic (Latin only for names)")
            if kind == "dialogue":
                speaker = sentence.get("speaker")
                if not isinstance(speaker, str) or speaker not in names:
                    bad(f"{where}: speaker must be one of names")
                speakers.add(speaker)
        if kind == "dialogue" and len(speakers) > 1:
            bad(f"paragraph {p_index}: one speaker per paragraph (one turn)")

    count = word_count(story)
    low, high = entry["length"]
    if not low <= count <= high:
        bad(f"{count} words; must be {low}-{high}")

    glossary = story["glossary"]
    glossed = set()
    if not isinstance(glossary, list) or len(glossary) > MAX_GLOSSARY:
        bad(f"glossary must be a list of at most {MAX_GLOSSARY} entries")
        glossary = []
    text_tokens = set(TOKEN_RE.findall(text.lower()))
    for entry_g in glossary:
        if not isinstance(entry_g, dict) or set(entry_g) != {"word", "ru"}:
            bad("a glossary entry needs exactly 'word' and 'ru'")
            continue
        word = entry_g["word"]
        if not isinstance(word, str) or not TOKEN_RE.fullmatch(word):
            bad(f"glossary word {word!r} must be one lowercase word as it appears in the text")
            continue
        if word not in text_tokens:
            bad(f"glossary word {word!r} does not appear in the text")
        if not russian(entry_g["ru"], 60):
            bad(f"glossary word {word!r} needs a short Russian 'ru'")
        glossed.add(word)

    total, above = vocabulary(story, entry["limit"], rank_of)
    if total and len(above) / total > MAX_EXCEPTIONS:
        bad(
            f"{len(above)} of {total} words are above rank {entry['limit']} (max 5%): "
            + ", ".join(sorted({f"{t}({r if r < 10**6 else 'not NGSL'})" for t, r in above}))
        )
    unglossed = sorted({t for t, _ in above if t not in glossed})
    if unglossed:
        bad(f"words above rank {entry['limit']} must be in the glossary: {', '.join(unglossed)}")

    if entry["featured"]:
        featured = set(entry["featured"])
        used = {lemma_of.get(t) for t in TOKEN_RE.findall(text.lower())} & featured
        need = min(5, len(featured))
        if len(used) < need:
            bad(f"uses {len(used)} of the unit's new words; needs at least {need} of: {', '.join(entry['featured'])}")

    questions = story["questions"]
    if not isinstance(questions, list) or not 3 <= len(questions) <= 5:
        bad("questions must be a list of 3-5 questions")
        return problems
    for q_index, question in enumerate(questions, 1):
        where = f"question {q_index}"
        if not isinstance(question, dict) or set(question) != {"prompt", "options", "answer"}:
            bad(f"{where} needs exactly 'prompt', 'options' and 'answer'")
            continue
        prompt = question["prompt"]
        if not isinstance(prompt, dict) or not english(prompt.get("en"), 20) or not russian(prompt.get("ru"), 200):
            bad(f"{where}: prompt needs English 'en' and Russian 'ru'")
        options = question["options"]
        if (
            not isinstance(options, list)
            or not 3 <= len(options) <= 4
            or not all(isinstance(o, str) and o.strip() and ENGLISH_RE.match(o) and len(o.split()) <= 12 for o in options)
            or len({o.strip().lower() for o in options}) != len(options)
        ):
            bad(f"{where}: options must be 3-4 different short English answers")
        answer = question["answer"]
        if not isinstance(answer, int) or isinstance(answer, bool) or not 0 <= answer < len(options or []):
            bad(f"{where}: answer must be the index of the right option")
    return problems


def _latin_ok(russian_text, names):
    """Latin letters in Russian are allowed only inside the story's names (e.g. "Tom" kept as is)."""
    rest = russian_text
    for name in names:
        rest = rest.replace(name, "")
    return not LATIN_RE.search(rest)
