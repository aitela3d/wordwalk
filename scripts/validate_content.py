#!/usr/bin/env python3
"""Content validator (SPEC §17). Runs before every commit.

Checks the manifest, the files it lists, and each content type:
- words: every NGSL lemma exactly once (ranks 1...2809, unique lemmas, matching the NGSL stats file
  when data/raw is present), unique IDs, required fields, Russian fields in Cyrillic, each example
  and collocation contains a form of its headword, examples of at most 12 words; the `spoken` tag on
  exactly the NGSL-Spoken overlap, and the Spoken extras exactly the rest of NGSL-Spoken.
- phrases and contractions (same item schema): kind, category, register, examples that contain the
  phrase, full forms for contractions (the answer-checking equivalences).
- grammar: one file per level with topics in syllabus order; each topic passes the generation checks
  (scripts/content/grammar_schema.py): Russian explanation, pattern table, 6-10 examples, mistakes,
  8-12 exercises where every choose exercise has a valid answer and no fix exercise accepts its own
  wrong sentence (contraction-aware), and sentence vocabulary within the level (at most 5% above).
- stories: one file per level, one story per Path unit plus a level story, in plan order; each
  story passes the generation checks (scripts/content/story_schema.py): length per level, every
  sentence translated, at most 5% of the words above the unit's rank limit and all of them glossed,
  the unit's new words used, 3-5 questions with a valid answer.

Exit code 1 on any problem. Standard library only.
"""

import csv
import json
import pathlib
import re
import sys

sys.path.insert(0, str(pathlib.Path(__file__).resolve().parent / "content"))
from grammar_schema import check_topic, normalize, syllabus_parts  # noqa: E402
from story_schema import check_story, lemma_table, rank_table, story_plan  # noqa: E402

ROOT = pathlib.Path(__file__).resolve().parent.parent
CONTENT = ROOT / "content"
MANIFEST = CONTENT / "manifest.json"
NGSL_STATS = ROOT / "data" / "raw" / "ngsl" / "NGSL_12_stats.csv"
SPOKEN_STATS = ROOT / "data" / "raw" / "ngsl-spoken" / "NGSL-Spoken_12_stats.csv"
SUPPORTED_SCHEMA = 1
NGSL_SIZE = 2809

TOKEN_RE = re.compile(r"[a-z]+")
CYRILLIC_RE = re.compile(r"[а-яё]", re.IGNORECASE)
LATIN_RE = re.compile(r"[a-z]", re.IGNORECASE)
ITEM_ID_RE = re.compile(r"^[wpc]\.[a-z'][a-z\-']*$")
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
WORD_TAGS = {"spoken", "informal"}
MAX_EXAMPLE_WORDS = 12


def tokens(text):
    return TOKEN_RE.findall(text.lower().replace("’", "'"))


def russian(text, allow_latin=False):
    return (
        isinstance(text, str)
        and bool(text.strip())
        and bool(CYRILLIC_RE.search(text))
        and (allow_latin or not LATIN_RE.search(text))
    )


def text(value):
    return isinstance(value, str) and bool(value.strip())


KINDS_BY_FILE = {"words": {"word", "spoken"}, "phrases": {"phrase"}, "contractions": {"contraction"}}
ID_PREFIX = {"word": "w.", "spoken": "w.", "phrase": "p.", "contraction": "c."}
CATEGORIES = {"phrase": {"phrasal", "chunk", "idiom"}, "contraction": {"standard", "reduction"}}
REGISTERS = {"neutral", "formal", "informal", "very-informal"}
MAX_ITEM_EXAMPLE_WORDS = 14


def expected_id(kind, lemma):
    key = lemma.lower()
    return ID_PREFIX[kind] + (key.replace(" ", "-") if kind == "phrase" else key)


def contains_phrase(sentence, forms):
    low = sentence.lower().replace("’", "'")
    return any(re.search(r"(?<![a-z'])" + re.escape(f) + r"(?![a-z'])", low) for f in forms)


def check_words(name, data, problems, seen_ids, stats, file_kind="words", spoken_stats=None):
    def bad(message):
        problems.append(f"{name}: {message}")

    if data.get("schema") != SUPPORTED_SCHEMA or not isinstance(data.get("words"), list):
        bad("needs schema 1 and a 'words' list")
        return
    words = data["words"]
    lemmas = set()
    ranks = []
    tagged_spoken = set()
    for w in words:
        wid = w.get("id", "?")

        def wbad(message, wid=wid):
            bad(f"{wid}: {message}")

        kind = w.get("kind")
        if kind not in KINDS_BY_FILE[file_kind]:
            wbad(f"kind must be one of {sorted(KINDS_BY_FILE[file_kind])} in a {file_kind} file")
            continue
        if not isinstance(wid, str) or not ITEM_ID_RE.match(wid):
            wbad("bad id")
        if wid in seen_ids:
            wbad("duplicate id")
        seen_ids.add(wid)
        lemma = w.get("lemma")
        if not text(lemma) or wid != expected_id(kind, lemma):
            wbad("lemma must match the id")
            continue
        if lemma.lower() in lemmas:
            wbad("duplicate lemma")
        lemmas.add(lemma.lower())
        if not isinstance(w.get("rank"), int) or w["rank"] < 1 or not isinstance(w.get("freq"), int):
            wbad("rank (>= 1) and freq must be integers")
        else:
            ranks.append(w["rank"])
        is_word = kind in ("word", "spoken")
        forms = w.get("forms")
        if not isinstance(forms, list) or lemma.lower() not in forms:
            wbad("forms must include the lemma")
            forms = [lemma.lower()]
        forms = set(forms)
        pos = w.get("pos")
        if not isinstance(pos, list) or (is_word and not pos) or any(p not in POS for p in pos):
            wbad(f"bad pos {pos!r}")
        meanings = w.get("meanings")
        most = 1 if kind == "contraction" else 3
        if not isinstance(meanings, list) or not 1 <= len(meanings) <= most:
            wbad(f"needs 1-{most} meanings")
            meanings = []
        for m in meanings:
            if not russian(m.get("ru")) or not russian(m.get("hint"), allow_latin=True):
                wbad(f"meaning must be Russian: {m!r}")
        collocations = w.get("collocations")
        allowed = (2, 3) if is_word else (0, 0)
        if not isinstance(collocations, list) or not allowed[0] <= len(collocations) <= allowed[1]:
            wbad(f"needs {allowed[0]}-{allowed[1]} collocations")
            collocations = []
        for c in collocations:
            if not text(c.get("en")) or not forms.intersection(tokens(c["en"])):
                wbad(f"collocation without a form of the headword: {c.get('en')!r}")
            if not russian(c.get("ru")):
                wbad(f"collocation ru must be Russian: {c.get('ru')!r}")
        synonyms = w.get("synonyms")
        if not isinstance(synonyms, list) or len(synonyms) > 3 or not all(text(s) for s in synonyms):
            wbad("synonyms must be a list of 0-3 strings")
        examples = w.get("examples")
        if not isinstance(examples, list) or len(examples) != 2:
            wbad("needs exactly 2 examples")
            examples = []
        limit = MAX_EXAMPLE_WORDS if is_word else MAX_ITEM_EXAMPLE_WORDS
        for e in examples:
            en = e.get("en")
            found = text(en) and (forms.intersection(tokens(en)) if is_word else contains_phrase(en, forms))
            if not found:
                wbad(f"example without a form of the headword: {en!r}")
            elif len(en.split()) > limit:
                wbad(f"example longer than {limit} words: {en!r}")
            if not russian(e.get("ru")):
                wbad(f"example ru must be Russian: {e.get('ru')!r}")
            for key in ("enTatoeba", "ruTatoeba"):
                if key in e and not isinstance(e[key], int):
                    wbad(f"{key} must be an integer id")
        if not text(w.get("definition")):
            wbad("empty definition")
        tags = w.get("tags")
        if not isinstance(tags, list) or any(t not in WORD_TAGS for t in tags):
            wbad(f"bad tags {tags!r}")
        elif "spoken" in tags:
            tagged_spoken.add(lemma.lower())
        verb = w.get("verb")
        if verb is not None:
            if not isinstance(verb.get("past"), list) or not verb["past"] or not isinstance(verb.get("participle"), list):
                wbad("verb forms need past and participle lists")
            if not isinstance(verb.get("irregular"), bool):
                wbad("verb.irregular must be a boolean")
        if kind == "spoken" and not isinstance(w.get("spokenRank"), int):
            wbad("a Spoken extra needs its spokenRank")
        if "spokenRank" in w and not isinstance(w["spokenRank"], int):
            wbad("spokenRank must be an integer")
        if kind in CATEGORIES:
            if w.get("category") not in CATEGORIES[kind]:
                wbad(f"category must be one of {sorted(CATEGORIES[kind])}")
            if w.get("register") not in REGISTERS:
                wbad(f"register must be one of {sorted(REGISTERS)}")
        elif any(key in w for key in ("category", "register", "full")):
            wbad("category, register and full are for phrases and contractions")
        if kind == "contraction":
            full = w.get("full")
            if not isinstance(full, list) or not full or not all(text(f) for f in full):
                wbad("a contraction needs its full forms")
            if " " in lemma:
                wbad("a contraction is one word")
            if (w.get("category") == "standard") != (w.get("register") == "neutral"):
                wbad("standard contractions, and only they, are neutral")
            if not russian(w.get("note"), allow_latin=True):
                wbad("a contraction needs a Russian note")
        elif "full" in w:
            wbad("only contractions have full forms")
        if "note" in w and not russian(w["note"], allow_latin=True):
            wbad("note must be Russian")
        accepted = w.get("accepted", [])
        if not isinstance(accepted, list) or not all(text(a) for a in accepted):
            wbad("accepted must be a list of strings")
    if data.get("list") == "ngsl":
        if sorted(ranks) != list(range(1, NGSL_SIZE + 1)):
            bad(f"NGSL ranks must be exactly 1...{NGSL_SIZE} (got {len(ranks)} words)")
        if stats is not None and lemmas != stats:
            bad(
                f"lemmas differ from the NGSL stats file: missing {sorted(stats - lemmas)[:5]}, "
                f"extra {sorted(lemmas - stats)[:5]}"
            )
        if spoken_stats is not None and tagged_spoken != spoken_stats & lemmas:
            wrong = tagged_spoken ^ (spoken_stats & lemmas)
            bad(f"the spoken tag must be on exactly the NGSL-Spoken overlap; differs for {sorted(wrong)[:5]}")
    if data.get("list") == "spoken" and spoken_stats is not None:
        if lemmas != spoken_stats - (stats or set()) and stats is not None:
            bad("Spoken extras must be exactly the NGSL-Spoken lemmas that are not in the NGSL")


def read_ngsl_stats(path=NGSL_STATS):
    if not path.exists():
        return None
    with path.open(encoding="utf-8-sig", newline="") as f:
        return {row["Lemma"].strip().lower() for row in csv.DictReader(f)}


def check_contraction_table(items, problems):
    """The Contractions file is the single source of answer-checking equivalences (SPEC §7.3)."""
    for item in items:
        for full in item.get("full", []):
            if item["lemma"].lower() in full.lower().split():
                problems.append(f"{item['id']}: a full form must not contain the contraction itself")


GRAMMAR_ID_RE = re.compile(r"^g\.(a1|a2|b1|b2)\.[a-z0-9][a-z0-9\-]*$")
GRAMMAR_LEVELS = {"A1", "A2", "B1", "B2"}


def check_grammar(name, data, problems, seen_ids, rank_of, table, syllabus, orders):
    level = data.get("level") if isinstance(data, dict) else None
    if not isinstance(data, dict) or data.get("schema") != SUPPORTED_SCHEMA or level not in GRAMMAR_LEVELS:
        problems.append(f"{name}: needs schema {SUPPORTED_SCHEMA}, a level and topics")
        return 0
    if name != f"grammar/{level.lower()}.json":
        problems.append(f"{name}: file name must match its level {level}")
    topics = data.get("topics")
    if not isinstance(topics, list) or not topics:
        problems.append(f"{name}: topics must be a non-empty list")
        return 0
    last = 0
    for topic in topics:
        if not isinstance(topic, dict):
            problems.append(f"{name}: a topic must be an object")
            continue
        topic_id = topic.get("id")
        if not isinstance(topic_id, str) or not GRAMMAR_ID_RE.match(topic_id):
            problems.append(f"{name}: bad topic id {topic_id!r}")
            continue
        if topic_id in seen_ids:
            problems.append(f"{topic_id}: duplicate id")
        seen_ids.add(topic_id)
        spec = syllabus.get(topic_id)
        if spec is None:
            problems.append(f"{topic_id}: not in the grammar syllabus")
        elif topic.get("title") != {"en": spec[2], "ru": spec[3]} or spec[1] != level:
            problems.append(f"{topic_id}: title and level must match the syllabus")
        if topic.get("level") != level:
            problems.append(f"{topic_id}: level must be {level}")
        order = topic.get("order")
        if not isinstance(order, int) or order <= last or order in orders:
            problems.append(f"{topic_id}: order must be a unique, increasing number")
        else:
            last = order
            orders.add(order)
        body = {k: v for k, v in topic.items() if k not in ("level", "order")}
        problems.extend(check_topic(body, topic_id, level, rank_of, table))
    return len(topics)


def word_ranks(word_files):
    rank_of = {}
    for data in word_files:
        for word in data.get("words", []):
            for form in word.get("forms", []):
                rank_of[form] = min(rank_of.get(form, 10**6), word.get("rank", 10**6))
    return rank_of


def contraction_readings(contraction_files):
    table = {}
    for data in contraction_files:
        for item in data.get("words", []):
            if item.get("category") == "standard":
                table[normalize(item["lemma"])] = [normalize(f) for f in item.get("full", [])]
    return table


def check_stories(loaded, problems, seen_ids):
    """Stories against the plan computed from the content (the same checks as the pipeline)."""
    items = [w for _, data in loaded.get("words", []) + loaded.get("contractions", []) for w in data.get("words", [])]
    rank_of, lemma_of = rank_table(items), lemma_table(items)
    plan = story_plan({w["rank"]: w["lemma"] for w in items if w.get("kind") == "word"})
    expected = {}
    for entry in plan:
        expected.setdefault(entry["level"], []).append(entry)
    count = 0
    files = {data.get("level"): (name, data) for name, data in loaded["stories"] if isinstance(data, dict)}
    for level, entries in expected.items():
        if level not in files:
            problems.append(f"stories/{level.lower()}.json: missing")
            continue
        name, data = files[level]
        if data.get("schema") != SUPPORTED_SCHEMA or name != f"stories/{level.lower()}.json":
            problems.append(f"{name}: needs schema {SUPPORTED_SCHEMA} and a matching level")
        stories = data.get("stories") if isinstance(data.get("stories"), list) else []
        if [s.get("id") for s in stories if isinstance(s, dict)] != [e["id"] for e in entries]:
            problems.append(f"{name}: stories must follow the plan: {len(entries)} stories in unit order")
        by_id = {s.get("id"): s for s in stories if isinstance(s, dict)}
        for entry in entries:
            story = by_id.get(entry["id"])
            if story is None:
                continue
            meta = {k: story.get(k) for k in ("unit", "level", "order", "words")}
            body = {k: v for k, v in story.items() if k not in meta}
            problems += check_story(body, entry, rank_of, lemma_of)
            if meta != {"unit": entry["unit"], "level": level, "order": entry["order"], "words": len(
                " ".join(x.get("en", "") for p in story.get("paragraphs", []) for x in p).split()
            )}:
                problems.append(f"{entry['id']}: unit, level, order and words must match the plan")
            if entry["id"] in seen_ids:
                problems.append(f"{entry['id']}: duplicate id")
            seen_ids.add(entry["id"])
            count += 1
    return count


CHECKERS = {
    "words": check_words, "phrases": check_words, "contractions": check_words, "grammar": None, "stories": None,
}


def main():
    problems = []
    try:
        manifest = json.loads(MANIFEST.read_text(encoding="utf-8"))
    except (OSError, json.JSONDecodeError) as error:
        print(f"Cannot read {MANIFEST.relative_to(ROOT)}: {error}")
        return 1

    if manifest.get("schema") != SUPPORTED_SCHEMA:
        problems.append(f"manifest schema must be {SUPPORTED_SCHEMA}")
    files = manifest.get("files")
    if not isinstance(files, list):
        problems.append("manifest 'files' must be a list")
        files = []

    stats = read_ngsl_stats()
    spoken_stats = read_ngsl_stats(SPOKEN_STATS)
    seen_ids = set()
    listed = set()
    counts = {}
    loaded = {}
    for entry in files:
        name = entry.get("path") if isinstance(entry, dict) else None
        if not name:
            problems.append(f"manifest entry without a path: {entry!r}")
            continue
        if name in listed:
            problems.append(f"{name}: listed twice")
        listed.add(name)
        kind = entry.get("kind")
        if kind not in CHECKERS:
            problems.append(f"{name}: unknown kind {kind!r}")
        try:
            data = json.loads((CONTENT / name).read_text(encoding="utf-8"))
        except (OSError, json.JSONDecodeError) as error:
            problems.append(f"{name}: {error}")
            continue
        loaded.setdefault(kind, []).append((name, data))
        if CHECKERS.get(kind):
            before = len(seen_ids)
            CHECKERS[kind](name, data, problems, seen_ids, stats, kind, spoken_stats)
            if kind == "contractions":
                check_contraction_table(data.get("words", []), problems)
            counts[kind] = counts.get(kind, 0) + len(seen_ids) - before

    if loaded.get("grammar"):
        rank_of = word_ranks([data for _, data in loaded.get("words", [])])
        table = contraction_readings([data for _, data in loaded.get("contractions", [])])
        syllabus = {spec[0]: spec for specs in syllabus_parts().values() for spec in specs}
        orders = set()
        for name, data in sorted(loaded["grammar"], key=lambda pair: pair[0]):
            n = check_grammar(name, data, problems, seen_ids, rank_of, table, syllabus, orders)
            counts["grammar topics"] = counts.get("grammar topics", 0) + n

    if loaded.get("stories"):
        counts["stories"] = check_stories(loaded, problems, seen_ids)

    for path in sorted(CONTENT.rglob("*.json")):
        relative = path.relative_to(CONTENT).as_posix()
        if path != MANIFEST and relative not in listed:
            problems.append(f"{relative}: not listed in manifest.json")

    if problems:
        print(f"Content problems ({len(problems)}):")
        for problem in problems[:100]:
            print(f"  - {problem}")
        return 1
    summary = ", ".join(f"{n} {kind}" for kind, n in sorted(counts.items())) or "no items"
    print(f"Content OK: {len(listed)} content files ({summary}).")
    return 0


if __name__ == "__main__":
    sys.exit(main())
