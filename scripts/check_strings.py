#!/usr/bin/env python3
"""Checks the String Catalog (CLAUDE.md: every user-facing string exists in Russian and English).

- every entry has translated English and Russian values (plural forms included);
- Russian values contain Cyrillic, except a short allowlist;
- format specifiers match between the two languages;
- every localization key used in the app's Swift code exists in the catalog;
- keys built at run time exist: achievement titles and details, profile groups, Biscuit's lines.

Exit code 1 on any problem. Standard library only.
"""

import json
import pathlib
import re
import sys

ROOT = pathlib.Path(__file__).resolve().parent.parent
CATALOG = ROOT / "Wordwalk" / "Resources" / "Localizable.xcstrings"
APP_SOURCES = ROOT / "Wordwalk"

# First segments of our dotted keys. A string literal starting with one of these is a key.
NAMESPACES = {
    "about", "backup", "common", "error", "failure", "mascot", "menu", "notice", "panel",
    "section", "settings", "shortcuts", "soon", "today", "session", "placement", "words", "word", "stats",
    "pos", "tag", "category", "register", "grammar", "quiz", "path", "accent", "reading", "achievement",
    "profile", "shadowing", "phone", "sync",
}
ACHIEVEMENTS = ROOT / "WordwalkKit" / "Gamification" / "Achievements.swift"
MASCOT_LINES = APP_SOURCES / "UI" / "Mascot" / "MascotLines.swift"
# Keys whose Russian text legitimately has no Cyrillic letters.
ALLOW_NO_CYRILLIC = {"settings.xpValue %lld", "session.done.xp"}
LANGUAGES = ("en", "ru")
RU_PLURAL_FORMS = {"one", "few", "many", "other"}
EN_PLURAL_FORMS = {"one", "other"}

CYRILLIC = re.compile(r"[А-Яа-яЁё]")
SPECIFIER = re.compile(r"%(?:\d+\$)?(?:lld|ld|d|@|f|\.\d+f)")
STRING_LITERAL = re.compile(r'"((?:[^"\\\n]|\\.)*)"')


def values_of(localization):
    """Returns {form: value} for a localization: {"": value} or the plural forms."""
    if "stringUnit" in localization:
        unit = localization["stringUnit"]
        return {"": unit}
    plural = localization.get("variations", {}).get("plural")
    if plural:
        return {form: entry.get("stringUnit", {}) for form, entry in plural.items()}
    return {}


def check_catalog(catalog, problems):
    for key, entry in catalog["strings"].items():
        localizations = entry.get("localizations", {})
        specifiers = {}
        for language in LANGUAGES:
            if language not in localizations:
                problems.append(f"{key}: missing {language}")
                continue
            forms = values_of(localizations[language])
            if not forms:
                problems.append(f"{key}: {language} has no value")
                continue
            if "" not in forms:
                required = RU_PLURAL_FORMS if language == "ru" else EN_PLURAL_FORMS
                missing = required - forms.keys()
                if missing:
                    problems.append(f"{key}: {language} plural forms missing: {sorted(missing)}")
            for form, unit in forms.items():
                value = unit.get("value", "")
                if unit.get("state") != "translated" or not value.strip():
                    problems.append(f"{key}: {language} {form or 'value'} is not translated")
                    continue
                if language == "ru" and key not in ALLOW_NO_CYRILLIC and not CYRILLIC.search(value):
                    problems.append(f"{key}: Russian value has no Cyrillic: {value!r}")
                found = sorted(SPECIFIER.findall(value))
                specifiers.setdefault(language, found)
                if found != specifiers[language]:
                    problems.append(f"{key}: {language} plural forms use different format specifiers")
        if len(specifiers) == 2 and specifiers["en"] != specifiers["ru"]:
            problems.append(f"{key}: format specifiers differ: en {specifiers['en']} ru {specifiers['ru']}")


def literal_to_pattern(literal):
    """Turns a Swift literal with interpolations into a regex over catalog keys."""
    pattern = ""
    index = 0
    while index < len(literal):
        if literal.startswith("\\(", index):
            depth = 0
            index += 1
            while index < len(literal):
                if literal[index] == "(":
                    depth += 1
                elif literal[index] == ")":
                    depth -= 1
                    if depth == 0:
                        break
                index += 1
            # A format argument, or one dotted segment of a key built at run time.
            pattern += f"(?:{SPECIFIER.pattern}|[A-Za-z0-9_]+)"
        else:
            pattern += re.escape(literal[index])
        index += 1
    return re.compile(pattern + r"\Z")


def check_code(catalog, problems):
    keys = set(catalog["strings"])
    used = set()
    for path in sorted(APP_SOURCES.rglob("*.swift")):
        text = path.read_text(encoding="utf-8")
        for match in STRING_LITERAL.finditer(text):
            literal = match.group(1)
            head = literal.split(".", 1)[0]
            if "." not in literal or head not in NAMESPACES:
                continue
            pattern = literal_to_pattern(literal)
            matches = [key for key in keys if pattern.match(key)]
            if not matches:
                line = text.count("\n", 0, match.start()) + 1
                problems.append(f"{path.relative_to(ROOT)}:{line}: key not in catalog: {literal!r}")
            used.update(matches)
    unused = sorted(keys - used)
    for key in unused:
        print(f"note: catalog key not referenced directly in code: {key}")


def check_dynamic(catalog, problems):
    """Keys the app builds from ids: they must all exist, since the code check only needs one match."""
    keys = set(catalog["strings"])
    required = []
    source = ACHIEVEMENTS.read_text(encoding="utf-8")
    ids = re.findall(r'Achievement\(\s*id: "([^"]+)"', source)
    if not ids:
        problems.append("no achievements found in Achievements.swift")
    for achievement in ids:
        required += [f"achievement.{achievement}", f"achievement.{achievement}.detail"]
    groups = re.search(r"enum Group[^{]*\{\s*case ([\w, ]+)", source)
    for group in (groups.group(1).split(",") if groups else []):
        required.append(f"profile.group.{group.strip()}")
    lines = MASCOT_LINES.read_text(encoding="utf-8")
    block = re.search(r"var lineCount: Int \{(.*?)\n    \}", lines, re.S)
    counts = {}
    for names, count in re.findall(r"case ([.\w, ]+): (\d+)", block.group(1) if block else ""):
        for name in names.split(","):
            counts[name.strip().lstrip(".")] = int(count)
    if not counts:
        problems.append("no mascot line counts found in MascotLines.swift")
    for moment, count in counts.items():
        required += [f"mascot.{moment}.{index}" for index in range(1, count + 1)]
        if f"mascot.{moment}.{count + 1}" in keys:
            problems.append(f"mascot.{moment}: more lines in the catalog than lineCount ({count})")
    for key in required:
        if key not in keys:
            problems.append(f"key built at run time is not in the catalog: {key}")


def main():
    catalog = json.loads(CATALOG.read_text(encoding="utf-8"))
    problems = []
    check_catalog(catalog, problems)
    check_code(catalog, problems)
    check_dynamic(catalog, problems)
    if problems:
        print("String Catalog problems:")
        for problem in problems:
            print(f"  - {problem}")
        return 1
    print(f"Strings OK: {len(catalog['strings'])} keys, en + ru.")
    return 0


if __name__ == "__main__":
    sys.exit(main())
