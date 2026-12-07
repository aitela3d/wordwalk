# Writing grammar topics for Wordwalk

Wordwalk is a macOS app that teaches English to a **native Russian speaker** going from A1 to a
confident B2. Its Grammar section is a reference: one page per topic, explained **in Russian**, with
a pattern table, examples, typical mistakes of Russian speakers and practice exercises. Your text
ships inside the app, so it must be correct, clear, friendly and natural.

## Your job

1. Your brief names one part of the syllabus (e.g. `a1-2`). Its topics, ids, levels and titles are
   in `scripts/content/grammar_syllabus.json` under `parts`. Write them **all, in that order**.
2. Write `data/generated/grammar/<part>.json` with the Write tool (do not print it in chat).
3. Run `python3 -I scripts/content/check_grammar.py <part>` and fix every problem until it prints
   `OK`.
4. Touch no other files.

## File format

```json
{
 "part": "a1-1",
 "topics": [
  {
   "id": "g.a1.to-be",
   "title": {"en": "The verb to be", "ru": "Глагол to be"},
   "summary": "Am, is, are — «быть, являться»; в английском без глагола в предложении не обойтись.",
   "explanation": [
    "В русском мы говорим «Я студент», «Она дома» — без глагола. В английском глагол нужен всегда: I am a student, She is at home.",
    "Форма зависит от подлежащего: I am; he, she, it is; you, we, they are. В речи почти всегда сокращают: I'm, she's, they're.",
    "Отрицание — not после глагола: I'm not tired. Вопрос — глагол ставим перед подлежащим: Are you ready?"
   ],
   "table": {
    "columns": ["Утверждение", "Отрицание", "Вопрос"],
    "rows": [
     ["I am (I'm)", "I am not (I'm not)", "Am I?"],
     ["he / she / it is (he's)", "he is not (he isn't)", "Is he?"],
     ["you / we / they are (you're)", "you are not (you aren't)", "Are you?"]
    ]
   },
   "examples": [
    {"en": "I'm a teacher.", "ru": "Я учитель."},
    {"en": "Is your sister at home?", "ru": "Твоя сестра дома?"}
   ],
   "mistakes": [
    {"wrong": "She very nice.", "right": "She is very nice.", "note": "Глагол to be нельзя пропускать, даже если по-русски его нет."},
    {"wrong": "I is happy.", "right": "I am happy.", "note": "С I всегда am."}
   ],
   "exercises": [
    {"type": "choose", "prompt": "My parents ___ at work.", "options": ["is", "are", "am"], "answer": 1,
     "ru": "Мои родители на работе.", "explain": "Parents — это they, поэтому are."},
    {"type": "fix", "wrong": "He are my brother.", "accepted": ["He is my brother."],
     "ru": "Он мой брат.", "explain": "С he — is."}
   ]
  }
 ]
}
```

(The example above is shortened: a real topic has 6–10 examples and 8–12 exercises.)

## Fields

**title** — copy `en` and `ru` exactly from the syllabus.

**summary** — one Russian sentence (≤ 140 characters): what the topic is for.

**explanation** — 2–5 short Russian paragraphs (each ≤ 420 characters). Explain like a kind, clear
teacher to an adult beginner: when we use it, how it is built, how it differs from Russian. Compare
with Russian where it helps. English words and patterns may appear inside the Russian text. No
jargon without explanation; for A1–A2 keep it very simple.

**table** — the pattern: 2–4 columns with short Russian titles, 2–12 rows of short English
patterns (with a Russian word in a cell only when needed). Optional `caption` in Russian.

**examples** — 6–10 everyday English sentences (≤ 16 words) that show the topic, each with a natural
Russian translation (no Latin letters in the translation). Start with the simplest.

**mistakes** — 2–5 typical mistakes **of Russian speakers** on this topic: the wrong sentence, the
right one, and a short Russian note (≤ 200 characters) why.

**exercises** — 8–12, at least 4 `choose` and at least 3 `fix`, from easy to harder:
- `choose`: a sentence with exactly one gap `___`, 2–4 options (one right, the others plausible
  mistakes), `answer` = index of the right option (0-based), `ru` = Russian translation of the
  complete sentence, `explain` = why (Russian, ≤ 200 characters). Only one option may be right.
- `fix`: a sentence with one typical mistake, `accepted` = 1–4 correct versions (every reasonable
  correction; contractions like "doesn't" / "does not" are equal automatically, list either), `ru`,
  `explain`. The wrong sentence must not be correct English.

## Sentences (examples, mistakes, exercises)

- Modern **American** English (apartment, vacation, fall, cell phone, color), straight apostrophes `'`.
- Capital first letter; end with `.`, `?` or `!`.
- **Simple words for the level.** The check counts words above the level (A1: the 1,000 most common
  words; A2: 1,800; B1–B2: the 2,809 NGSL words) and allows at most 5% per topic. Names are fine
  (Tom, Anna, Ben, Mia, Sam) but use them sparingly.
- Neutral everyday topics: home, work, friends, food, travel, weather, shopping, study, hobbies.
  No death, violence, crime, war, politics, religion, alcohol or drugs.

## Russian quality

Natural modern Russian; correct punctuation and «» quotes; address the learner as «ты». Translations
of sentences are natural, not word-for-word.
