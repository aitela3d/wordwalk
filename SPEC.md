# Wordwalk — Product Specification v1.2 (native macOS, with a phone version)

**Wordwalk** is a personal, non-commercial app. The owner is a native Russian speaker whose English is about A1–A2. The mascot is **Biscuit (Бисквит)**, a corgi. A study session is called a **"walk"**: a dog needs a walk every day, and so do your words.

## 1. Goal
The app is free and works offline. It takes one learner from A1 to a **confident B2** in American English over months or years. Typical study time is 20–30 minutes a day, anywhere from 10 to 120 minutes.

The owner wants English in order to:
- understand foreign videos, news and texts;
- talk with foreigners and freelance clients;
- understand common slang;
- travel or relocate later.

The app's core is built from four parts:
- vocabulary in frequency order (NGSL) with spaced repetition;
- a linear, Duolingo-style path from simple to complex structures;
- a grammar reference;
- graded reading.

Light gamification and the corgi mascot sit on top of that core.

## 2. Non-negotiable principles
1. **Zero runtime cost and no network.** No AI calls, no backend of ours, no accounts, no analytics, no ads, no subscriptions. Everything ships inside the app. The only exception is sync with the phone, which is off until the owner turns it on (§21).
2. **Reliability like a calculator.** No data loss, no crashes. A few features done perfectly beat many features done roughly.
3. **Effectiveness first, game second.** The method rests on active recall, spaced repetition (FSRS), words in context and comprehensible reading. Gamification wraps the learning and never replaces it.
4. **One click to study.** No artificial limits, no hearts or lives, no punishment for mistakes, no interstitial screens.
5. **Minimal, premium, native macOS look.** The dark theme comes first. The interface language is Russian or English (a toggle).
6. **The Mac comes first.** The Mac app is native and keyboard-first. The phone version (§21) is its companion with the same content and the same rules.

## 3. Platform & distribution
- **App:** a native macOS app in SwiftUI for Apple silicon. Deployment target: macOS 26.0.
- **Install:** the app is built locally and installed to `/Applications` by `scripts/install.sh`, then launched from the Dock or Launchpad.
- **No distribution channels:** no App Store, no notarization, no updater.
- **Size:** all content lives in the app bundle; app size is not a concern.
- **Window:** a single window with `NavigationSplitView`. The minimum size is about 900×620, and the window remembers its size and position.
- **Sandbox:** the app is not sandboxed. `Info.plist` includes usage descriptions for the microphone and speech recognition.

## 4. Tech stack (fixed)
- **Language:** Swift 6 language mode, SwiftUI, Swift Concurrency.
- **Persistence:** SQLite via **GRDB.swift** (SPM, pinned) in WAL mode, with versioned migrations (`DatabaseMigrator`).
- **Scheduling:** **FSRS**. Use the Swift package from open-spaced-repetition if it is current and maintained. Otherwise port the current FSRS from ts-fsrs and verify the port against its reference test vectors.
- **Audio:** `AVSpeechSynthesizer` for TTS and `AVAudioPlayer` for UI sounds.
- **Speech:** the Speech framework, on-device recognition only. Use `SpeechAnalyzer`/`SpeechTranscriber` if available, otherwise `SFSpeechRecognizer` with `requiresOnDeviceRecognition`.
- **Phone version:** TypeScript, React and Vite as an installable web app; Vitest and Playwright (WebKit) for tests (§21).
- **Tests:** Swift Testing for unit tests, XCUITest for one smoke test.
- **Formatting:** `swift format`.
- **Localization:** a String Catalog (ru, en).
- **Content pipeline:** Python 3 with the standard library only, or Swift scripts.

## 5. Information architecture
Sidebar: **Today · Path · Words · Grammar · Reading · Stats**. At the bottom of the sidebar: Profile & Achievements, and Settings (which includes Backup and About).

### Today
- Shows the mascot, the streak and a ring for the daily goal.
- One primary button, **Start walk**, runs a session in this order: due reviews, then new items, then the next path step.
- Secondary buttons: "Reviews only", "Continue path" and "Weak words".

### Path
A vertical, linear map of units from A1 to B2, with level checkpoints and chests.

### Words
- Sub-sections: NGSL (by band), Spoken extras, Phrases, **Contractions**, Weak words, My words.
- Search, and a word card for each item.
- A "Learn new" button for each list.

### Grammar
- A reference organized by level, then by topic.
- Each topic page has:
  - a short explanation in Russian;
  - a table of the pattern;
  - 6–10 English examples with Russian translations and audio;
  - typical mistakes of Russian speakers;
  - a **Practice** button.

### Reading
Graded stories organized by level (§10).

### Stats
See §11.

## 6. Content

### 6.1 Sources
All sources are free. Attribute them in `CREDITS.md` and on the About screen.
- **NGSL 1.2** (newgeneralservicelist.com, CC BY-SA 4.0).
  - 2,809 lemmas.
  - Use the stats file for frequency ranks and frequencies.
  - Use the "definitions in easy English" file for the English definitions.
- **NGSL-Spoken 1.2** (CC BY-SA 4.0).
  - 721 lemmas.
  - Compute the overlap with the NGSL. Overlapping words are **not duplicated**: they get a `spoken` tag on their NGSL item.
  - Only words that are not in the NGSL become **Spoken extras**, placed by spoken frequency.
- **Tatoeba** (CC BY 2.0 FR).
  - English–Russian sentence pairs used as examples.
  - Use the per-language exports plus the links file, and keep the sentence IDs.
- **Generated by Claude during development** and stored as static JSON (never generated at runtime): Russian meanings, part of speech, verb forms, collocations, synonyms, phrases, contractions, grammar lessons, exercises, stories and tests.

### 6.2 Item types
- **Word:** from NGSL, or a Spoken extra.
- **Phrase:**
  - (a) about 150 of the most frequent phrasal verbs;
  - (b) about 250 discourse markers and conversational chunks (by the way, actually, it makes sense, spot on, no way, my bad, I'm down…);
  - (c) about 100 common idioms.
  - Each phrase has a Russian meaning, a register tag and 2 examples.
- **Contraction** (its own section):
  - (a) about 70 standard contractions: I'm, you're, isn't, don't, won't, can't, I'd, I'll, I've, should've, let's, that's, there's…
  - (b) about 40 informal spoken reductions: gonna, wanna, gotta, kinda, sorta, lemme, gimme, dunno, 'cause, ain't, y'all, outta, gotcha, c'mon, 'em, tryna…
  - Each one has:
    - the full form;
    - a Russian note;
    - a register: neutral / informal / very informal, where very informal means "don't write it to clients";
    - 2 examples;
    - audio.
  - Contractions are learnable in the SRS. **This file is also the single source for the equivalences used in answer checking** (§7.3).
- **My word:** added by hand or imported from CSV with the columns `en,ru,example?`. Kept for future use.

### 6.3 Word card
- headword, rank, band, part of speech;
- 1–3 Russian meanings, main meaning first, each with a short context hint for disambiguation;
- US audio (TTS);
- verb forms, with irregular forms highlighted;
- 2–3 collocations with Russian translations;
- 1–3 simple synonyms;
- 2 examples in English and Russian:
  - Tatoeba is preferred;
  - at most 12 words;
  - made mostly of higher-frequency words;
- an easy English definition (shown from B1);
- tags: `spoken`, `informal`, `weak`.

**There are no pictures or emoji on word cards.**

### 6.4 Bands
- Bands: Top 100 · 101–300 · 301–500 · 501–1000 · 1001–1500 · 1501–2000 · 2001–2809.
- Milestones are shown as Top-100, Top-500, Top-1000, Top-2000 and Full NGSL.

### 6.5 Level mapping and vocabulary control
| Level | NGSL ranks |
|---|---|
| A1 | 1–500 |
| A2 | 501–1200 |
| B1 | 1201–2000 |
| B2 | 2001–2809, plus phrases |

- New words enter in frequency order from a **single shared queue**. A word learned in the Words section counts as already introduced in the Path.
- Sentences in exercises and stories use only words introduced by that point, plus proper names.
- The validator allows at most 5% exceptions, and each exception must be glossed.

### 6.6 Translation policy
| Level | What the learner sees |
|---|---|
| A1–A2 | The Russian translation is always visible. |
| B1 | English examples first, Russian on click, plus the easy English definition. |
| B2 | English first everywhere, Russian on click. |

Grammar is always explained in Russian.

### 6.7 Grammar syllabus
Roughly one topic per unit, about 60 topics in total.

**A1**
- to be
- pronouns and possessives
- a/an/the basics and plurals
- this/that/these/those
- there is/are
- have / have got
- Present Simple (affirmative, then negatives and questions)
- adverbs of frequency
- can/can't
- imperatives
- prepositions of place
- prepositions of time (in/on/at)
- question words
- Present Continuous
- Present Simple vs Present Continuous
- countable/uncountable with some/any

**A2**
- Past Simple of be
- Past Simple, regular verbs
- Past Simple, irregular verbs
- Past Continuous
- going to
- will
- comparatives
- superlatives
- much/many/a lot of/a few/a little
- Present Perfect (ever/never/just/already/yet)
- must/have to/should
- too/enough
- possessive 's and whose
- first conditional
- somebody/anything/nowhere…
- relative clauses with who/which/that
- verb + to / verb + -ing (basic)

**B1**
- Present Perfect vs Past Simple
- for/since and Present Perfect Continuous
- Past Perfect
- used to / would
- future forms compared
- zero and second conditionals
- passive (present and past)
- reported statements
- modals of deduction (must/might/can't)
- gerund vs infinitive
- defining vs non-defining relative clauses
- question tags
- so/such
- phrasal verbs (separable and inseparable)
- articles in general statements

**B2**
- third conditional
- mixed conditionals
- wish / if only
- passive in all tenses; have/get something done
- reported questions and requests
- Future Continuous and Future Perfect
- past modals (should/might/must/could have)
- used to vs be used to vs get used to
- contrast linkers (although, despite, however, whereas)
- purpose and result (so that, in order to, so…that)
- participle clauses
- cleft sentences
- quantifiers (each/every/either/neither/both/all)
- dependent prepositions
- narrative tenses together

## 7. Learning engine

### 7.1 Scheduling
- **Algorithm:** FSRS with desired retention 0.90 (a setting from 0.85 to 0.95).
- **One memory state per item,** shared by every section.
- **Grading from exercises:**

  | Result | Grade |
  |---|---|
  | Wrong | Again |
  | Correct after a hint or replay, or after more than 15 s of hesitation | Hard |
  | Correct | Good |
  | User clicks "Too easy" | Easy |

- **Relearning:** a forgotten item reappears in the same session after a few other cards, then gets shorter intervals. Items the learner fails often are shown more often.
- **Leech:** after 6 or more lapses, the item gets the `weak` tag. It is then shown with an extra example or collocation and listed under Words → Weak words.
- **Weak-words session:** "Practice weak words" runs a session over items tagged `weak` and items with low stability. Grading is normal.
- **New items per day:** the user picks 5/10/15/20/30, default 10.
- **Reviews:** never capped, and due reviews always come first.
- **Day boundary:** 04:00 local time.
- **"I know this":** this button on a new card schedules the item as known with an initial interval of about 10 days. Normal reviews verify it later.

### 7.2 Placement test
The test runs on first launch, takes about 5 minutes, and can be skipped or retaken.
- It adapts across bands. It shows an English word, and the learner answers "Know" or "Don't know".
- About 1 in 3 "Know" answers is verified: the learner picks the Russian meaning from 4 options.
- Results by band:
  - **85% or more verified known:** all the band's words become known, with an initial interval of about 10 days.
  - **Partially known band:** only the correctly answered words become known.
- The Path starts at the first unit whose band is not mostly known. A level checkpoint can be taken to skip ahead.

### 7.3 Answer checking
- **Normalization:**
  - case;
  - leading and trailing spaces, and repeated spaces;
  - final punctuation;
  - curly apostrophes become straight ones.
- **Equivalences, from the Contractions file:**
  - A standard contraction and its full form are always equal.
  - An informal reduction (wanna) typed for its full form (want to) is accepted with a soft note: "Верно, но в письме лучше: want to".
- After normalization, **any letter difference is an error**, so typos count.
- Show a character-level diff of the learner's answer against the correct one.
- **Synonyms:** a valid synonym that is not the target word (big or huge when the target is large) is **not an error**. Show "Верно, но здесь учим: large" and ask again.
- **Keyboard layout:** if an English answer contains Cyrillic letters, do not grade it. Show "Переключи раскладку" and keep the input.
- **Sentence answers:**
  - Store every accepted variant.
  - Ask for a typed full-sentence translation only where the variants can be listed.
  - Otherwise use the word-bank (tiles) format.

### 7.4 Lesson length
Lesson length is adaptive, with no fixed number of exercises.
- A step ends when every new item has been recalled correctly at least twice, with the last attempt correct.
- The learner can stop at any moment and resume exactly there.

## 8. Exercise types
All exercises work offline. Active recall is preferred, and the list is in order of use.
1. Russian → English, typed (word or phrase). This is the main SRS exercise.
2. Listen → type (dictation of a word or a short sentence).
3. Cloze: type the missing word in an English sentence. The Russian translation is shown at A1–A2.
4. English → Russian, choose the meaning from 4 options. Used only on the first exposure to a new item.
5. Build the sentence from tiles (Russian → English). Distractor tiles are added from A2.
6. Grammar: pick the correct form, or fix the error.
7. Match pairs. A warm-up, at most once per session.
8. **Shadowing:** listen, then say it aloud.
   - On-device speech recognition shows which words matched the target. This checks recognizability, not pronunciation scoring.
   - The self-check buttons "Got it" / "Not yet" are always available.
   - Never block progress on this exercise.
   - Microphone permission is requested only the first time this exercise opens. If it is denied, the app works fully with self-check only.
9. Story comprehension questions (Reading).
10. Checkpoint test: mixed, scored, no hints.

## 9. Path
- About 60 units across 4 levels.
- **Contents of one unit:**
  - 1 grammar topic, linked to its reference page;
  - the next 25–45 words in frequency order;
  - 3–8 phrases or contractions;
  - exercises;
  - 1 short story;
  - a unit review.
- Units unlock linearly.
- **Level checkpoints** come at the end of A1, A2, B1 and B2:
  - the pass mark is 80%;
  - they can be retaken at any time;
  - a list of mistakes is shown afterwards.
- A **chest** comes after every 3 units and after every checkpoint.

## 10. Reading
- About 60 stories (one per unit) plus level stories.

  | Level | Story length |
  |---|---|
  | A1 | 60–120 words |
  | A2 | 120–200 words |
  | B1 | 200–350 words |
  | B2 | 350–500 words |

- At least 95% of the words in each story are known at that point.
- Topics are neutral and everyday: daily life, travel, work, news-style texts, and dialogues with slang from B1.
- Clicking any word opens a mini card with "Add to reviews".
- Each story has 3–5 comprehension questions.
- TTS can read the story aloud, highlighting the current word or sentence (through the `AVSpeechSynthesizer` delegate).

## 11. Stats
- **NGSL progress:**
  - learned X of 2809, where "learned" means FSRS stability of at least 21 days;
  - in progress;
  - **estimated text coverage %**: the sum of frequencies of learned words divided by the total, from the NGSL stats file.
- The same figures for Spoken extras, Phrases and Contractions.
- Accuracy over 7 and 30 days.
- The Weak words list.
- A review forecast for the next 7 days.
- Current streak and best streak.
- Current level and checkpoint results.

## 12. Gamification
- **XP:**

  | Action | XP |
  |---|---|
  | Correct review | 2 |
  | New item learned | 5 |
  | Story read | 20 |
  | Unit completed | 50 |
  | Perfect unit | +20 |
  | Checkpoint passed | 200 |

- **Daily goal:** 30/50/100 XP, default 50. A streak day counts when the goal is met.
- **Streak:**
  - a missed day resets it to 0 (the owner's choice, with no freezes);
  - **the best streak is kept forever**;
  - Biscuit is sad on the next launch.
- **Player level:** follows a smooth curve over total XP and is shown in Profile.
- **Achievements (about 25):**
  - Top-100, Top-500, Top-1000, Top-2000 and Full NGSL;
  - Spoken complete, Phrases complete, Contractions complete;
  - streak 7, 30, 100 and 365;
  - each level checkpoint;
  - 100, 1,000 and 10,000 reviews;
  - 10 and 50 stories;
  - a perfect unit;
  - the first week.
- **Chests:** give bonus XP and unlock interface accent colors (6 in total). Nothing in a chest affects learning.
- **Not included:** leagues, hearts, ads, paywalls.

## 13. Mascot
- **Biscuit (Бисквит):** a semi-realistic red-and-white corgi, playful and kind.
- **Source images:** `pics/` (owner-provided, final; never modify): `neutral`, `greeting`, `joy`, `pride`, `surprise`, `thinking`, `oops`, `sad`, `sleeping`. They are 1000×1000 on a light-gray studio background with a floor shadow.
- **Pipeline:** `scripts/mascot` is a Swift script that must be re-runnable with one command, because the owner may replace some images later. It:
  1. removes the background and the floor shadow with Apple Vision foreground-instance masking;
  2. trims to the subject;
  3. normalizes scale and the ground baseline, so the dog does not jump between moods;
  4. exports into the asset catalog.

  A soft shadow is drawn by the UI.
- **Animation:** SwiftUI only, and subtle:
  - idle breathing (scale ≤ 1.5%, about 4 s);
  - a small spring bounce on joy;
  - a ±4° tilt on thinking;
  - a 200 ms crossfade between moods.

  Respect Reduce Motion. No fake blinking, no frame-by-frame animation and no warping: anything beyond transform animations on a still image looks cheap.
- **Speech bubbles:** short lines in Russian and English (at most 8 words, about 50 lines in total), kind and playful.
- **Mood triggers:**

  | Moment | Mood |
  |---|---|
  | App opened | greeting |
  | After 18:00 with no study yet today | sleeping |
  | Streak lost | sad |
  | Wrong answer (at most once per 3 errors) | oops |
  | 5 correct answers in a row | joy |
  | Unit or checkpoint done | pride |
  | Chest or achievement | surprise |
  | Waiting for an answer | thinking |

## 14. Audio & sound
- **Voice:** TTS through `AVSpeechSynthesizer`, en-US only.
  - Settings: a voice picker (installed en-US voices, recommending a Premium or Enhanced one) and a speed (normal, or slow at about 0.75).
  - About explains how to download a better voice: System Settings → Accessibility → Read & Speak → ⓘ next to System voice → English → Voice.
- **UI sounds:** 4 short, soft, premium sounds, generated once by a script and bundled.
  - Only for: correct, wrong, unit complete, chest.
  - A toggle and a volume setting.
- **No haptics.**

## 15. Data & backup
- **Database:** SQLite (GRDB) at `~/Library/Application Support/Wordwalk/`.
- **Event sourcing.** The table `events` is append-only. Each event has `uuid`, `ts`, `type` and `payload`. Event types include review/grade, item introduced, step completed, story read, checkpoint result and settings change.
- **Derived state.** Everything else is computed from the events and cached: FSRS card states, XP, streak, achievements and stats. The caches can always be rebuilt.
- **Migrations.** The schema is versioned, and migrations never delete user data.
- **Automatic backups.**
  - Once a day on launch, the app writes a consistent copy of the database (GRDB backup) to `Application Support/Wordwalk/Backups/` and keeps the last 30.
  - Settings can add a second backup folder (for example iCloud Drive).
- **Restore.** Settings → Backup can restore from any backup, after a confirmation.
- **Export/import.** Export writes a JSON file of events, settings and My words. Import merges by event `uuid`, then replays. This is used to move to a new Mac and as an extra safety net.

## 16. Design
- **Look:** native macOS with `NavigationSplitView`, system materials, SF Symbols and SF Pro.
- **Themes:** dark first, with one warm accent from the corgi palette. The light theme ships only if it is bug-free.
- **Layout:** generous spacing, transitions of 150–250 ms, no clutter.
- **Keyboard:**
  - Enter checks or continues.
  - 1–4 picks a choice.
  - Esc exits a session.
  - ⌘1–⌘6 switch sections.
  - The **audio replay shortcut works while a text field is focused**, so it is not Space. Space replays only when no field is focused.
  - All shortcuts are shown in a ⌘/ sheet.
- **Strings:** all copy exists in Russian and English.

## 17. Quality gates
Every commit passes: the build with no warnings in our code, the unit tests, `swift format lint`, the content validator and the checks of the phone version.

**Unit tests must cover:**
- FSRS integration and the grade mapping;
- the day boundary and the streak;
- the answer normalizer, the contraction equivalences and the diff;
- merge (idempotent and independent of order);
- derivation of XP and achievements;
- migrations;
- backup and restore.

**XCUITest smoke test:** first launch → skip placement → session → export → import with merge.

**The content validator checks:**
- every NGSL lemma is present exactly once;
- Spoken extras do not overlap the NGSL;
- required fields are not empty;
- each example contains a form of its headword;
- Russian fields are in Cyrillic;
- sentence vocabulary is within the level limits;
- IDs are unique;
- stories are within the length limits;
- every exercise has a correct answer;
- accepted variants are normalized.

**At the end of each phase:** install the app to `/Applications`, then check it by hand with Wi-Fi turned off.

## 18. Build order
These phases are the build order of v1.0, not separate products.
1. **Foundation.** Project, app shell, sidebar, design tokens, dark theme, i18n, GRDB with the event log and migrations, settings, automatic backups, export/import with merge, the install script, the mascot pipeline.
2. **Vocabulary core.**
   - The NGSL pipeline: Russian meanings, Tatoeba examples, collocations, synonyms, verb forms, easy-English definitions.
   - The validator.
   - The Words section and the word card.
   - SRS sessions and the Today screen.
   - The placement test and basic stats.

   **The owner starts studying here.**
3. **Spoken extras, Phrases and Contractions.**
4. **Grammar reference** (all topics).
5. **Path:** units, exercises, checkpoints, chests.
6. **Reading.**
7. **Gamification and polish:** achievements, full stats, mascot moods and animation, sounds, shadowing with on-device recognition.
8. **Hardening:** full QA, performance, offline checks, the light theme, About and credits.

## 19. Out of scope
- AI chat or any network API other than the sync of §21;
- accounts or servers of our own;
- a native iPhone or Android app;
- notifications or reminders;
- leagues or social features;
- hearts or lives;
- ads or paywalls;
- British audio;
- IPA or Cyrillic transcription;
- an IELTS mode;
- content at C1 or above;
- pictures or emoji on word cards;
- Apple Intelligence or Foundation Models features.

## 20. Credits
- NGSL and NGSL-Spoken © Browne, Culligan & Phillips, CC BY-SA 4.0.
- Tatoeba sentences, CC BY 2.0 FR.

List everything in `CREDITS.md` and on the About screen.

## 21. Phone version and sync
Added on the owner's request on 2026-12-22 (D-051).

**Phone version.** An installable web app (`web/`) on GitHub Pages, opened from the iPhone Home Screen. After the first visit it works offline. It has the same content, study rules, awards and texts as the Mac app. Tabs: **Today · Path · Words · Reading · More** (Grammar, Stats, Profile, Settings).
- Biscuit stays big during exercises. Above the keyboard he shrinks, so that the question, the answer field and the buttons are all visible.
- Only on the Mac: shadowing with the microphone, CSV import and SQLite backups.
- The export file is the same on both.

**Sync.**
- Off until the owner pastes a key on both devices. Without it neither version sends anything.
- The only address is `api.github.com`, the only repository is his private `wordwalk-data`. A public repository is refused.
- The key lives in the macOS Keychain and in the browser storage of the phone. It never gets into backups, exports, logs or addresses.
- What syncs: every event (§15) and the study settings. The look, the language, the voice and the sounds stay on each device.
- The result does not depend on the order of the exchange, and nothing is ever lost: not after a restored backup, not after an import, not when both devices write at once.
- A copy of the data is made before sync is turned on.
- When: at launch, on returning to the app, a minute after the last change, right after a session, on closing, and every 5 minutes while open.
- When sync needs the owner (an expired key), both versions show it outside the settings too.
