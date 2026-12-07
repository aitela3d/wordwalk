# Writing word data for Wordwalk

Wordwalk is a macOS app that teaches English vocabulary to a **native Russian speaker** going from
A1 to B2. You fill in the learning data for words from the NGSL frequency list (the 2,809 most useful
English words). Your text ships inside the app, so it must be correct, natural and simple.

## Your job for one batch

1. Read the input `data/build/batches/batch-NN.json`. Each item has `id`, `lemma`, `rank`, `level`,
   `definition` (easy English), `forms` (the word forms that count as "a form of the headword") and
   `candidates` (Tatoeba sentence pairs: English `en_id`/`en`, with 1–2 Russian translations `ru`).
2. Write the output `data/generated/words/batch-NN.json` with the Write tool: one item per input
   item, **same ids, same order**. Write the whole file at once; do not print it in chat.
3. Run `python3 -I scripts/content/check_batch.py NN` and fix every problem it lists. Repeat until it
   prints `OK`.
4. Touch no other files.

## Output format

```json
{
 "batch": 7,
 "items": [
  {
   "id": "w.abandon",
   "pos": ["verb"],
   "meanings": [
    {"ru": "бросать, покидать", "hint": "кого-то или что-то"},
    {"ru": "отказываться", "hint": "от плана, идеи"}
   ],
   "collocations": [
    {"en": "abandon a plan", "ru": "отказаться от плана"},
    {"en": "abandon a car", "ru": "бросить машину"}
   ],
   "synonyms": ["leave", "give up"],
   "examples": [
    {"en_id": 3215684, "ru_id": 3216721},
    {"en_id": 2047701, "ru": "Нам пришлось отказаться от плана."}
   ]
  }
 ]
}
```

`"tags": ["informal"]` may be added to an item (see below). No other keys.

## Rules

**pos** — parts of speech that match the meanings you give, main one first. Allowed: noun, verb,
adjective, adverb, pronoun, preposition, conjunction, determiner, article, number, interjection,
modal (can, could, may, might, must, shall, should, will, would, ought).

**meanings** — 1 to 3 Russian meanings, **the most common first**. Only senses an A1–B2 learner
needs; skip rare, technical and slang senses.
- Put the sense a learner meets most often first. The `definition` shows a sense the NGSL list
  means; always include it, usually as the first meaning. For these homographs the definition's
  sense **must** be first, because the other sense is a form of another NGSL word: `found` = основать
  (not the past of find), `left` = левый, `mine` = мой (pronoun), `rose` = роза, `wound` = рана.
- Function words (the, of, to…) may have descriptive meanings and hints that quote a short English
  pattern, e.g. `{"ru": "частица инфинитива", "hint": "перед глаголом: to go"}`.
- `ru`: what a Russian speaker would say, 1–4 words, no Latin letters. Two close Russian words may
  be joined with a comma: "бросать, покидать". Verbs in the infinitive (imperfective first, perfective
  after a comma when both are common: "решать, решить"), nouns in the nominative singular, adjectives
  in the masculine form.
- `hint`: a short Russian context hint (2–6 words) that tells this sense apart from the others and
  from close English words, for example "о времени", "кого-то или что-то", "в магазине",
  "противоположность «войти»". The learner sees `ru` + `hint` and must type the English word, so
  together they should point to this word and not to a synonym.
- Words with no Russian equivalent (articles, some function words): describe them, e.g.
  `{"ru": "определённый артикль", "hint": "тот самый, известный"}`.

**collocations** — 2 or 3 frequent, natural combinations (2–4 words) that contain the headword in any
form from `forms`, each with a natural Russian translation (not word-for-word). Prefer useful
everyday ones: "make a decision", "take a photo", "on time".

**synonyms** — 0 to 3 simple, common English words or short phrases with the same meaning as the
**first** meaning, in lowercase. Never the headword itself. They are accepted as "right, but we are
learning X" answers, so only true synonyms. Empty list `[]` for function words with no synonym.

**examples** — exactly 2, showing the first meaning (or the first and second). Each must contain a
form of the headword from `forms`. Choose in this order:
1. A Tatoeba candidate with a good Russian translation: `{"en_id": ..., "ru_id": ...}` (use the `id`
   of the Russian line you chose).
2. A Tatoeba English sentence whose Russian translations are poor: `{"en_id": ..., "ru": "your translation"}`.
3. No candidate fits: write your own `{"en": "...", "ru": "..."}`.

A good example: at most 12 words, simple everyday words (mostly the 1,000 most common English words
plus the headword), natural modern American English, a neutral everyday topic, and the right sense
of the headword. Skip candidates that are odd, old-fashioned, gloomy (death, violence, crime, war),
political, religious or about drinking; skip ones where the headword has a different sense. Avoid
two examples that are almost the same. In your own sentences use names rarely; Tom, Mary, Anna, Ben
are fine.

**Russian quality** — natural modern Russian, as a native speaker would say it; not a word-for-word
calque. Keep the meaning, the tense and the tone. Use correct punctuation. No Latin letters in Russian
fields (hints may quote an English word in «» if really needed).

**tags** — add `"tags": ["informal"]` only when the word itself is informal or spoken style
(e.g. okay, guy, yeah). Leave it out otherwise.

**American English only**: color, center, apartment, vacation, fall (autumn), cell phone.
