"""The schema of generated grammar topics (data/generated/grammar/<part>.json) and its checks.

Used by check_grammar.py (while generating) and build_grammar.py (before building content/grammar/).
"""

import os
import re

from common import BUILD, CONTENT, CYRILLIC_RE, LATIN_RE, read_json, tokens

SYLLABUS = os.path.join(os.path.dirname(os.path.abspath(__file__)), "grammar_syllabus.json")
GAP = "___"
FRAGMENTS = {"s", "t", "m", "re", "ll", "d", "ve"}
# SPEC §6.5: sentence vocabulary within the level, at most 5% exceptions per topic.
LEVEL_CEILING = {"A1": 1000, "A2": 1800, "B1": 2809, "B2": 2809}
MAX_EXCEPTIONS = 0.05
ENGLISH_RE = re.compile(r"^[A-Za-z0-9 ,.'?!\-;:\"()$%]+$")
TOPIC_KEYS = {"id", "title", "summary", "explanation", "table", "examples", "mistakes", "exercises"}


def syllabus_parts():
    return read_json(SYLLABUS)["parts"]


def vocabulary_ranks():
    words = read_json(os.path.join(BUILD, "ngsl_base.json"))
    spoken_path = os.path.join(BUILD, "spoken_base.json")
    if os.path.exists(spoken_path):
        words += read_json(spoken_path)
    rank_of = {}
    for w in words:
        for form in w["forms"]:
            rank_of[form] = min(rank_of.get(form, 10**6), w["rank"])
    return rank_of


def contraction_table():
    """Standard contractions from the content: normalized short -> normalized full forms."""
    path = os.path.join(CONTENT, "contractions", "contractions.json")
    table = {}
    if os.path.exists(path):
        for item in read_json(path)["words"]:
            if item["category"] == "standard":
                table[normalize(item["lemma"])] = [normalize(f) for f in item["full"]]
    return table


def normalize(text):
    """Like the app's AnswerChecker.normalize: case, quotes, punctuation, spaces."""
    text = text.lower().replace("’", "'").replace("‘", "'").replace("`", "'")
    kept = "".join(c if c.isalnum() or c in "'-" else " " for c in text)
    return " ".join(w.strip("'-") for w in kept.split() if w.strip("'-"))


def readings(text, table):
    results = [[]]
    for word in normalize(text).split():
        options = table.get(word, [word])
        results = [prefix + [o] for prefix in results for o in options][:32]
    return {" ".join(r) for r in results}


def russian(text, limit, allow_latin=True):
    if not isinstance(text, str) or not text.strip() or not CYRILLIC_RE.search(text) or len(text) > limit:
        return False
    return allow_latin or not LATIN_RE.search(text)


def english(text, limit=16):
    return (
        isinstance(text, str)
        and bool(ENGLISH_RE.match(text))
        and text[:1].isupper()
        and text.rstrip()[-1:] in ".?!"
        and len(text.split()) <= limit
        and "’" not in text
    )


def sentence_tokens(text):
    raw = text.split()
    names = {w.strip(".,?!:;\"()").lower() for i, w in enumerate(raw) if i > 0 and w[:1].isupper()}
    return [t for t in tokens(text) if t not in FRAGMENTS and t not in names and t != "i"]


def check_topic(topic, expected_id, level, rank_of, table):
    problems = []

    def bad(message):
        problems.append(f"{expected_id}: {message}")

    if not isinstance(topic, dict):
        return [f"{expected_id}: topic must be an object"]
    if topic.get("id") != expected_id:
        bad(f"id must be {expected_id!r}")
    missing = TOPIC_KEYS - set(topic)
    if missing:
        bad(f"missing keys {sorted(missing)}")
    extra = set(topic) - TOPIC_KEYS
    if extra:
        bad(f"unknown keys {sorted(extra)}")
    title = topic.get("title")
    if not isinstance(title, dict) or set(title) != {"en", "ru"}:
        bad("title needs en and ru (copy them from the brief)")
    if not russian(topic.get("summary"), 140):
        bad("summary: one Russian sentence, at most 140 characters")

    explanation = topic.get("explanation")
    if not isinstance(explanation, list) or not 2 <= len(explanation) <= 5:
        bad("explanation: 2-5 Russian paragraphs")
        explanation = []
    for paragraph in explanation:
        if not russian(paragraph, 420):
            bad(f"explanation paragraph must be Russian, at most 420 characters: {str(paragraph)[:60]!r}")

    table_value = topic.get("table")
    if not isinstance(table_value, dict) or not {"columns", "rows"} <= set(table_value) or set(table_value) - {
        "columns",
        "rows",
        "caption",
    }:
        bad("table needs columns and rows (caption optional)")
    else:
        columns, rows = table_value["columns"], table_value["rows"]
        if not isinstance(columns, list) or not 2 <= len(columns) <= 4 or not all(isinstance(c, str) and c for c in columns):
            bad("table: 2-4 column titles")
        elif not isinstance(rows, list) or not 2 <= len(rows) <= 12:
            bad("table: 2-12 rows")
        else:
            for row in rows:
                if not isinstance(row, list) or len(row) != len(columns) or not all(isinstance(c, str) for c in row):
                    bad(f"table row must have {len(columns)} text cells: {row!r}")
        caption = table_value.get("caption")
        if caption is not None and not russian(caption, 140):
            bad("table caption must be short Russian")

    sentences = []
    examples = topic.get("examples")
    if not isinstance(examples, list) or not 6 <= len(examples) <= 10:
        bad("examples: 6-10")
        examples = []
    for e in examples:
        if not isinstance(e, dict) or set(e) != {"en", "ru"} or not english(e["en"]) or not russian(e["ru"], 200, False):
            bad(f"example needs an English sentence (<= 16 words) and a Russian translation: {e!r}")
            continue
        sentences.append(e["en"])

    mistakes = topic.get("mistakes")
    if not isinstance(mistakes, list) or not 2 <= len(mistakes) <= 5:
        bad("mistakes: 2-5")
        mistakes = []
    for m in mistakes:
        if not isinstance(m, dict) or set(m) != {"wrong", "right", "note"}:
            bad("mistake needs wrong, right and note")
            continue
        if not english(m["wrong"]) or not english(m["right"]) or normalize(m["wrong"]) == normalize(m["right"]):
            bad(f"mistake: wrong and right must be different English sentences: {m['wrong']!r}")
        if not russian(m["note"], 200):
            bad(f"mistake note must be Russian, at most 200 characters: {m['note']!r}")
        sentences.append(m["right"])

    exercises = topic.get("exercises")
    if not isinstance(exercises, list) or not 8 <= len(exercises) <= 12:
        bad("exercises: 8-12")
        exercises = []
    kinds = {"choose": 0, "fix": 0}
    for number, x in enumerate(exercises, start=1):
        label = f"exercise {number}"
        if not isinstance(x, dict) or x.get("type") not in kinds:
            bad(f"{label}: type must be choose or fix")
            continue
        kinds[x["type"]] += 1
        if not russian(x.get("ru"), 200, False):
            bad(f"{label}: ru must be the Russian translation of the sentence")
        if not russian(x.get("explain"), 200):
            bad(f"{label}: explain must be a short Russian explanation (<= 200 characters)")
        if x["type"] == "choose":
            if set(x) != {"type", "prompt", "options", "answer", "ru", "explain"}:
                bad(f"{label}: choose needs exactly type, prompt, options, answer, ru, explain")
                continue
            prompt, options, answer = x["prompt"], x["options"], x["answer"]
            if not isinstance(prompt, str) or prompt.count(GAP) != 1:
                bad(f"{label}: prompt must contain exactly one {GAP}")
                continue
            if not isinstance(options, list) or not 2 <= len(options) <= 4 or len({normalize(o) for o in options}) != len(options):
                bad(f"{label}: 2-4 different options")
                continue
            if not isinstance(answer, int) or not 0 <= answer < len(options):
                bad(f"{label}: answer must be the index of the right option")
                continue
            filled = prompt.replace(GAP, options[answer])
            if not english(filled, 18):
                bad(f"{label}: the filled sentence must be English with end punctuation: {filled!r}")
            sentences.append(filled)
        else:
            if set(x) != {"type", "wrong", "accepted", "ru", "explain"}:
                bad(f"{label}: fix needs exactly type, wrong, accepted, ru, explain")
                continue
            wrong, accepted = x["wrong"], x["accepted"]
            if not english(wrong, 18):
                bad(f"{label}: wrong must be an English sentence: {wrong!r}")
                continue
            if not isinstance(accepted, list) or not 1 <= len(accepted) <= 4 or not all(english(a, 18) for a in accepted):
                bad(f"{label}: accepted must be 1-4 corrected English sentences")
                continue
            right = set().union(*(readings(a, table) for a in accepted))
            if readings(wrong, table) & right:
                bad(f"{label}: the wrong sentence is accepted as right: {wrong!r}")
            if len({normalize(a) for a in accepted}) != len(accepted):
                bad(f"{label}: accepted variants repeat")
            sentences.append(accepted[0])
    if kinds["choose"] < 4 or kinds["fix"] < 3:
        bad(f"exercises: at least 4 choose and 3 fix (got {kinds})")

    ceiling = LEVEL_CEILING.get(level, 2809)
    total, exceptions = 0, []
    for sentence in sentences:
        for t in sentence_tokens(sentence):
            total += 1
            if rank_of.get(t, 10**6) > ceiling:
                exceptions.append(t)
    if total and len(exceptions) > MAX_EXCEPTIONS * total:
        bad(
            f"{len(exceptions)} of {total} words are above {level} ({sorted(set(exceptions))[:12]}); "
            f"at most {int(MAX_EXCEPTIONS * 100)}% — use simpler words"
        )
    return problems


def check_part(data, part, topics_spec, rank_of, table):
    if not isinstance(data, dict) or data.get("part") != part or not isinstance(data.get("topics"), list):
        return [f'top level must be {{"part": "{part}", "topics": [...]}}']
    ids = [t[0] for t in topics_spec]
    got = [t.get("id") for t in data["topics"] if isinstance(t, dict)]
    problems = []
    if got != ids:
        problems.append(f"topic ids must be exactly, in order: {ids}")
    for topic, spec in zip(data["topics"], topics_spec):
        problems.extend(check_topic(topic, spec[0], spec[1], rank_of, table))
    return problems
