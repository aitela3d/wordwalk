"""Shared helpers for the content pipeline (Python 3 standard library only)."""

import json
import os
import re

ROOT = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
RAW = os.path.join(ROOT, "data", "raw")
BUILD = os.path.join(ROOT, "data", "build")
GENERATED = os.path.join(ROOT, "data", "generated")
CONTENT = os.path.join(ROOT, "content")

TOKEN_RE = re.compile(r"[a-z]+")
CYRILLIC_RE = re.compile(r"[а-яё]", re.IGNORECASE)
LATIN_RE = re.compile(r"[a-z]", re.IGNORECASE)


def tokens(text):
    """Lowercase letter runs. "Don't go!" -> ["don", "t", "go"] (matches the NGSL form lists)."""
    return TOKEN_RE.findall(text.lower().replace("’", "'"))


def word_id(lemma):
    return "w." + lemma.lower()


def read_json(path):
    with open(path, encoding="utf-8") as f:
        return json.load(f)


def write_json(path, value, compact=False):
    os.makedirs(os.path.dirname(path), exist_ok=True)
    with open(path, "w", encoding="utf-8") as f:
        if compact:
            json.dump(value, f, ensure_ascii=False, separators=(",", ":"), sort_keys=True)
        else:
            json.dump(value, f, ensure_ascii=False, indent=1, sort_keys=True)
        f.write("\n")


def band_for_rank(rank):
    """SPEC §6.4 bands, numbered 1...7."""
    for number, upper in enumerate((100, 300, 500, 1000, 1500, 2000, 2809), start=1):
        if rank <= upper:
            return number
    return 7


def level_for_rank(rank):
    """SPEC §6.5 level mapping."""
    if rank <= 500:
        return "A1"
    if rank <= 1200:
        return "A2"
    if rank <= 2000:
        return "B1"
    return "B2"
