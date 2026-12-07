# Writing contractions for Wordwalk

Wordwalk is a macOS app that teaches English to a **native Russian speaker** going from A1 to a
confident B2. Its Contractions section teaches standard contractions (I'm, don't, won't…) and
informal spoken reductions (gonna, wanna, gotta…). The same file is the app's **only source of
equivalences for answer checking**: "I'm" typed for "I am" is always right; "wanna" typed for
"want to" is right with a note. So the full forms must be exact and complete.

## Your job

1. Write two files with the Write tool (do not print them in chat):
   - `data/generated/contractions/standard.json`, about 70 standard contractions;
   - `data/generated/contractions/reduction.json`, about 40 informal reductions.
   List the most common first.
2. Run `python3 -I scripts/content/check_items.py data/generated/contractions/standard.json data/generated/contractions/reduction.json`
   and fix every problem until both print `OK`.
3. Touch no other files.

## What to include

**standard** (register always `neutral`, always with an apostrophe): pronoun + be/will/would/had/
have (I'm, you're, he's, she's, it's, we're, they're, I'll … they'll, I'd … they'd, I've, you've,
we've, they've), negatives (isn't, aren't, wasn't, weren't, don't, doesn't, didn't, haven't,
hasn't, hadn't, won't, wouldn't, can't, couldn't, shouldn't, mustn't), question words and others
(what's, who's, where's, when's, how's, why's, that's, there's, here's, that'll, there'll, who'd,
what'd, let's), modal + have (would've, could've, should've, might've, must've), and similar common
ones. Not possessives (Tom's) and not `o'clock`.

**reduction** (register `informal` or `very-informal`): gonna, wanna, gotta, hafta, kinda, sorta,
lemme, gimme, dunno, 'cause, ain't, y'all, outta, gotcha, c'mon, 'em, tryna, lotta, whatcha,
ya, yep, nope, sup, didja, etc. — about 40 that a learner
really hears in American films, songs and chats. `very-informal` = sounds sloppy or slangy; never
write it to a client (ain't, tryna, whatcha, sup, didja…).

## File format

```json
{
 "category": "reduction",
 "items": [
  {
   "lemma": "gonna",
   "full": ["going to"],
   "meanings": [{"ru": "собираться", "hint": "о планах: I'm gonna = я собираюсь"}],
   "register": "informal",
   "note": "Только в речи и в чатах. Не заменяет going to в значении «идти куда-то»: I'm going to school.",
   "examples": [
    {"en": "I'm gonna call you later.", "ru": "Я позвоню тебе позже."},
    {"en": "It's gonna rain soon.", "ru": "Скоро пойдёт дождь."}
   ]
  }
 ]
}
```

All six keys are required; no other keys.

## Fields

**lemma** — the contraction as it is written, straight apostrophe `'`: `I'm`, `don't`, `'cause`,
`y'all`, `gonna`. Capital only for `I` (`I'm`, `I'd`). Always **one word** (no spaces): answer
checking replaces word by word. Not words that are already ordinary dictionary words (yeah, okay).

**full** — every full form it can stand for, **main first**, exactly as it would be typed:
`he's` → `["he is", "he has"]`, `I'd` → `["I would", "I had"]`, `can't` → `["cannot", "can not"]`,
`ain't` → `["am not", "is not", "are not", "has not", "have not"]`, `gotta` → `["got to", "got a"]`,
`wanna` → `["want to", "want a"]`, `dunno` → `["don't know"]`, `'em` → `["them"]`. A full form may
itself contain a standard contraction only when that is how people write it (`don't know`).

**meanings** — exactly one: `ru` is the natural Russian equivalent of the whole thing, at most 48
characters, no Latin letters (`won't` → "не буду, не будет"; `let's` → "давай, давайте"; `I'm` →
"я (есть), я — …"; `y'all` → "вы все"). `hint` is 2–8 Russian words at most 60 characters and may
quote a tiny English pattern: "I'm tired = я устал".

**register** — `neutral` for every standard contraction; `informal` or `very-informal` for
reductions.

**note** — Russian, at most 200 characters: when to use it, what to watch for, a typical mistake of
Russian speakers ("he's может быть и he is, и he has: he's got = he has got"; "won't — не willn't";
"ain't звучит небрежно, в письме не используй").

**examples** — exactly 2, each with a natural Russian translation.
- The English sentence contains the lemma exactly as written (whole word; case may differ at the
  start of the sentence). At most 14 words; capital first letter; ends with `.`, `?` or `!`;
  straight apostrophes only.
- Simple everyday words (mostly the 1,000–2,000 most common English words); the check rejects a
  sentence with more than one rare word.
- Neutral everyday topics; no death, violence, crime, war, politics, religion, alcohol or drugs.
- For ambiguous ones, the two examples may show the two readings (he's happy / he's got a car).

## Russian quality

Natural modern Russian; correct punctuation; «» for quotes. Hints and notes may quote short English
in their text; `ru` fields and example translations must not contain Latin letters.

## American English only

apartment, vacation, fall, cell phone, color, center, mom, store.
