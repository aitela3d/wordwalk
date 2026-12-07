# Writing phrases for Wordwalk

Wordwalk is a macOS app that teaches English to a **native Russian speaker** going from A1 to a
confident B2. Besides single words it teaches phrases: phrasal verbs, discourse markers and
conversational chunks, and common idioms. Your text ships inside the app, so it must be correct,
natural, modern **American** English and natural Russian.

## Your job

1. Choose the phrases for your category (the brief tells you which and how many). Pick the ones a
   learner meets most often in everyday modern American speech, films, chats and work; skip rare,
   old-fashioned, British-only, rude and offensive ones. **List them most useful first.**
2. Write the files the brief names (`data/generated/phrases/<category>-N.json`) with the Write tool,
   about 50 items per file. Do not print them in chat.
3. Run `python3 -I scripts/content/check_items.py <all your files>` and fix every problem. Repeat
   until every file prints `OK`. The check also reports a lemma that repeats across your files.
4. Touch no other files.

## File format

```json
{
 "category": "phrasal",
 "items": [
  {
   "lemma": "give up",
   "meanings": [
    {"ru": "сдаваться", "hint": "перестать пытаться"},
    {"ru": "бросать", "hint": "привычку: курить, сладкое"}
   ],
   "forms": ["give up", "gives up", "gave up", "given up", "giving up"],
   "register": "neutral",
   "synonyms": ["quit"],
   "definition": "to stop trying to do something",
   "examples": [
    {"en": "Don't give up now!", "ru": "Не сдавайся сейчас!"},
    {"en": "He gave up sugar last year.", "ru": "В прошлом году он отказался от сахара."}
   ],
   "note": "Отделяемый: give it up — «брось это»."
  }
 ]
}
```

`note` and `variants` are optional. No other keys.

## Fields

**lemma** — the phrase in its dictionary form, lowercase (except `I`), no end punctuation:
`give up`, `by the way`, `no way`, `I'm down`, `what's up`, `a piece of cake`. Phrasal verbs without
"to" and without "someone/something" (`pick up`, not `pick sb up`).

**meanings** — 1 or 2 Russian meanings, most common first.
- `ru`: what a Russian speaker would actually say, 1–5 words, no Latin letters, at most 48
  characters. Verbs in the infinitive ("сдаваться"), set phrases as a natural Russian equivalent
  ("кстати", "ни за что", "проще простого"), not a word-for-word calque.
- `hint`: 2–6 Russian words that tell this sense apart and point to this phrase, at most 60
  characters: "перестать пытаться", "в начале нового вопроса", "реакция на удивительную новость".
  The learner sees `ru` + `hint` and must type the English phrase, so together they must point to
  this phrase and not to a single word.

**forms** — every form that counts as this phrase in a sentence, lowercase, the lemma first:
- phrasal verbs: all verb forms, `["give up", "gives up", "gave up", "given up", "giving up"]`;
- chunks and idioms that change: `["make sense", "makes sense", "made sense", "making sense"]`;
- fixed ones: just `["by the way"]`.
Only the contiguous phrase; the app finds it in sentences to make fill-the-gap exercises.

**register** — `neutral` (fine anywhere), `informal` (friends, chats, relaxed work talk),
`very-informal` (slang; never in a letter to a client), `formal` (letters, reports, speeches).

**synonyms** — 0 to 3 common English words or short phrases with the same meaning as the first
meaning, lowercase: `give up` → `quit`; `by the way` → `incidentally`. They are accepted as "right,
but here we learn: give up", so only true synonyms. Often `[]`.

**variants** — optional, 0 to 3 other ways to write the very same phrase that must also be accepted
when typed: `a piece of cake` → `["piece of cake"]`; `OK` style spellings are not needed.

**definition** — easy English, at most 90 characters, like a learner's dictionary: "to stop trying
to do something", "used to add something that is not about the main topic".

**examples** — exactly 2, each with a natural Russian translation.
- Each English sentence must contain one of `forms` **as written in `forms`**, contiguous (for
  separable phrasal verbs use the joined form: "She picked up the phone", not "picked it up").
- At most 14 words; start with a capital letter; end with `.`, `?` or `!`; straight apostrophes `'`.
- Simple everyday words (mostly the 1,000–2,000 most common English words). The check rejects a
  sentence with more than one rare word; names are fine but use them rarely (Tom, Anna, Ben, Mia).
- Show the first meaning (the second example may show the second meaning).
- Neutral everyday topics: home, work, friends, food, travel, weather, shopping, study. No death,
  violence, crime, war, politics, religion, alcohol or drugs.
- For chunks, short realistic dialogue lines are good: "Sorry I'm late. — No worries!" may be split
  into one sentence: "No worries, it happens!".

**note** — optional, Russian, at most 200 characters: a useful remark a teacher would add (separable
or not, a false friend, where it sounds rude, a typical mistake of Russian speakers). Leave it out
when there is nothing useful to say.

## Russian quality

Natural modern Russian, as a native speaker would say it; keep the meaning, tense and tone; correct
punctuation; «» for quotes inside Russian. No Latin letters in `ru` fields and example translations
(hints and notes may quote an English word in «» if really needed).

## American English only

apartment, vacation, fall, cell phone, color, center, mom, store, line (not queue).
