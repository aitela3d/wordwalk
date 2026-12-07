# Writing graded stories for Wordwalk

Wordwalk is a macOS app that teaches English to a **native Russian speaker** going from A1 to a
confident B2. Its Reading section has short graded stories: one for every unit of the learning path,
plus one longer "level story" at the end of each level. Each story has a natural Russian translation
of every sentence, a small glossary and 3–5 comprehension questions. Your text ships inside the app,
so it must be correct, natural, kind and interesting to read.

## Your job

1. Your brief names one part (e.g. `a1-2`). Its stories are the entries of
   `data/build/story_plan.json` whose `part` is that part. Write them **all, in that order**.
2. Write `data/generated/stories/<part>.json` with the Write tool (do not print it in chat). For a
   long part, write the first stories, check, then add the rest.
3. Run `python3 -I scripts/content/check_stories.py <part>` and fix every problem until it prints
   `OK`. The checker also lists, for each story, the words above its rank limit: use that list to
   replace rare words with common ones.
4. Touch no other files.

## What each plan entry tells you

- `id`: the story id to use.
- `topicTitle`: the grammar topic of the unit. **Use this grammar naturally and often** in the story
  (for "Past Simple" tell a past event; for "will" make plans and promises; for "there is / there are"
  describe a place). The level story (`topic: null`) mixes the grammar of the whole level.
- `length`: the allowed number of English words (all sentences together).
- `limit`: the vocabulary limit. Every word should be among the `limit` most frequent English words
  (NGSL). At most 5% of the words may be above it, and **every** such word must be in the glossary.
  Days of the week, months, hi/hello/bye/okay/yeah/thanks/sorry/please/mom/dad are always allowed.
  Names of people, cities and countries listed in `names` do not count.
- `featured`: the new words of this unit. Use **at least 5 different ones** (any form: go, goes, went).
- `kind`: the suggested type: `story` (a short narrative), `dialogue` (a conversation), `news` (a
  short, calm, news-style report about everyday life: a new park, a school event, the weather — never
  politics, crime, war, disasters or real people), `message` (an email, a note, a diary entry or a
  text message). You may change it if another kind fits the topic much better.

## Content rules

- American English and American life: apartment, store, vacation, soccer, cell phone, $ and miles.
- Neutral, everyday, adult topics: daily life, family, work, study, food, shopping, travel, hobbies,
  health, neighbors, weather, apps and technology. Warm and lightly funny is good. No politics,
  religion, violence, romance, alcohol, brands or real people.
- Every story has a clear little plot or point, a beginning and an end. Vary the characters, places
  and situations across your part; do not reuse the same names in every story.
- From B1 on, dialogues sound like real speech: contractions (I'm, don't, gonna, wanna, kinda) and
  common informal chunks (no way, for real, my bad). Keep A1–A2 dialogues simple but natural.
- Sentences: plain ASCII only (straight quotes ' and "), start with a capital letter or a digit,
  end with . ? or !, at most 30 words. A1–A2 sentences should mostly be under 12 words.
  No em dashes, no semicolons at A1–A2.
- Russian (`ru`): a natural translation of the sentence, not word for word. Use «ёлочки» for quotes.
  Names are written in Russian letters (Anna → Анна, Boston → Бостон).
- Dialogues (`kind: "dialogue"`): one paragraph = one turn, and every sentence has `"speaker"`,
  which must be one of `names`.
- Glossary: the words above the limit, in the form used in the text (lowercase), with a short
  Russian meaning that fits this text. At most 12 entries. A story can also gloss a word that is
  inside the limit but rare for a learner, if it helps.
- Questions (3–5): check understanding of the story, not grammar. The prompt is in English with a
  Russian translation. 3 or 4 short English options, exactly one clearly right according to the
  text, the others plausible but clearly wrong. Vary the position of the right answer (`answer` is
  its 0-based index). Use only words from the story or within the limit.

## File format

```json
{
 "part": "a1-1",
 "stories": [
  {
   "id": "s.a1.to-be",
   "title": {"en": "A New Friend", "ru": "Новый друг"},
   "kind": "story",
   "names": ["Anna", "Leo", "Brazil", "Boston"],
   "paragraphs": [
    [
     {"en": "Hi! My name is Anna.", "ru": "Привет! Меня зовут Анна."},
     {"en": "I am a student, and I am new in Boston.", "ru": "Я студентка, и я недавно в Бостоне."},
     {"en": "My room is small, but it is very good.", "ru": "Моя комната маленькая, но очень хорошая."}
    ],
    [
     {"en": "Leo is in my class.", "ru": "Лео учится в моём классе."},
     {"en": "He is from Brazil, and he is very kind.", "ru": "Он из Бразилии, и он очень добрый."},
     {"en": "We are friends now.", "ru": "Теперь мы друзья."}
    ],
    [
     {"en": "Today is Friday, and we are not at school.", "ru": "Сегодня пятница, и мы не в школе."},
     {"en": "We are in a small coffee shop near my house.", "ru": "Мы в маленькой кофейне рядом с моим домом."},
     {"en": "Is the coffee good? Yes, it is!", "ru": "Кофе хороший? Да!"},
     {"en": "Boston is a big city, but I am not alone here.", "ru": "Бостон — большой город, но я здесь не одна."}
    ]
   ],
   "glossary": [
    {"word": "coffee", "ru": "кофе"},
    {"word": "alone", "ru": "один, одна"}
   ],
   "questions": [
    {"prompt": {"en": "Where is Anna now?", "ru": "Где сейчас Анна?"},
     "options": ["In Boston", "In Brazil", "At home with her family"], "answer": 0},
    {"prompt": {"en": "Who is Leo?", "ru": "Кто такой Лео?"},
     "options": ["Her teacher", "A student in her class", "Her brother"], "answer": 1},
    {"prompt": {"en": "Where are Anna and Leo on Friday?", "ru": "Где Анна и Лео в пятницу?"},
     "options": ["At school", "In a coffee shop", "In Brazil"], "answer": 1}
   ]
  }
 ]
}
```

A dialogue sentence looks like `{"speaker": "Maya", "en": "Are you gonna eat that?", "ru": "Ты это будешь есть?"}`.

The example story above is already written: the `a1-1` part starts with it; keep it as it is and
write the rest of the part after it.
