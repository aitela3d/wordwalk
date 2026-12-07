#!/usr/bin/env python3 -I
"""Step 1 of the word pipeline: NGSL 1.2 stats + forms + easy-English definitions -> data/build/ngsl_base.json.

Inputs (downloaded by hand into data/raw/ngsl/, see PROGRESS.md):
  NGSL_12_stats.csv, NGSL_12_lemmatized_for_teaching.csv, NGSL_12_with_English_definitions.xlsx
"""

import csv
import os
import re
import sys
import zipfile
import xml.etree.ElementTree as ET

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from common import BUILD, RAW, word_id, write_json  # noqa: E402

# The definitions file spells a few headwords differently.
DEFINITION_ALIASES = {"email": "e-mail"}

NS = {"m": "http://schemas.openxmlformats.org/spreadsheetml/2006/main"}


def read_stats(path):
    rows = []
    with open(path, encoding="utf-8-sig", newline="") as f:
        for row in csv.DictReader(f):
            rows.append(
                {
                    "lemma": row["Lemma"].strip(),
                    "rank": int(row["SFI Rank"]),
                    "freq": int(row["Adjusted Frequency per Million (U)"]),
                }
            )
    return rows


def read_forms(path):
    forms = {}
    with open(path, encoding="utf-8-sig") as f:
        for line in f:
            line = line.strip()
            if not line or line.startswith("##"):
                continue
            parts = [p.strip().lower() for p in line.split(",") if p.strip()]
            forms[parts[0]] = parts
    return forms


def read_definitions(path):
    """Minimal .xlsx reader: first sheet, columns A (word) and B (definition)."""
    with zipfile.ZipFile(path) as z:
        shared = []
        root = ET.fromstring(z.read("xl/sharedStrings.xml"))
        for si in root.findall("m:si", NS):
            shared.append("".join(t.text or "" for t in si.iter("{%s}t" % NS["m"])))
        sheet = ET.fromstring(z.read("xl/worksheets/sheet1.xml"))
    result = {}
    for row in sheet.find("m:sheetData", NS).findall("m:row", NS):
        cells = {}
        for c in row.findall("m:c", NS):
            col = re.match(r"[A-Z]+", c.get("r")).group(0)
            v = c.find("m:v", NS)
            if v is None:
                isv = c.find("m:is", NS)
                text = "".join(t.text or "" for t in isv.iter("{%s}t" % NS["m"])) if isv is not None else ""
            elif c.get("t") == "s":
                text = shared[int(v.text)]
            else:
                text = v.text or ""
            cells[col] = " ".join(text.split())
        if row.get("r") == "1":
            continue
        word = cells.get("A", "").strip()
        if word:
            result[word.lower()] = cells.get("B", "").strip()
    return result


def main():
    src = os.path.join(RAW, "ngsl")
    stats = read_stats(os.path.join(src, "NGSL_12_stats.csv"))
    forms = read_forms(os.path.join(src, "NGSL_12_lemmatized_for_teaching.csv"))
    definitions = read_definitions(os.path.join(src, "NGSL_12_with_English_definitions.xlsx"))

    words = []
    missing_def = []
    for row in sorted(stats, key=lambda r: r["rank"]):
        lemma = row["lemma"]
        key = lemma.lower()
        word_forms = forms.get(key)
        if word_forms is None:
            sys.exit(f"no forms for {lemma}")
        definition = definitions.get(key) or definitions.get(DEFINITION_ALIASES.get(key, ""), "")
        if not definition:
            missing_def.append(lemma)
        words.append(
            {
                "id": word_id(lemma),
                "lemma": lemma,
                "rank": row["rank"],
                "freq": row["freq"],
                "forms": word_forms,
                "definition": definition,
            }
        )
    if len(words) != 2809 or len({w["id"] for w in words}) != len(words):
        sys.exit("unexpected NGSL size or duplicate ids")
    write_json(os.path.join(BUILD, "ngsl_base.json"), words)
    print(f"ngsl_base: {len(words)} lemmas, {len(missing_def)} without a definition: {missing_def[:20]}")


if __name__ == "__main__":
    main()
