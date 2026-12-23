# Decisions

A log of technical and product decisions. Newest at the bottom. Each entry: what, why, and how to revisit.

## Phase 1 — Foundation (2026-12-06)

**D-001 · XcodeGen from Homebrew.** `brew install xcodegen` (2.49.0, a development tool, not an app
dependency). `project.yml` is the source of truth; `Wordwalk.xcodeproj` is generated and gitignored.
Run `xcodegen generate` (the check and install scripts do it) after adding or removing files.

**D-002 · GRDB.swift 7.12.1, pinned with `exactVersion`.** The only runtime dependency, fixed by SPEC §4.
Upgrade only on purpose, with the tests green.

**D-003 · Two code targets.** `WordwalkKit` (framework: database, event log, settings, backups,
export/import, study days) has no UI and nonisolated defaults, so its unit tests run without
launching the app and data work never touches the main actor. `Wordwalk` (app) holds the SwiftUI
code with `SWIFT_DEFAULT_ACTOR_ISOLATION = MainActor`. Swift 6 language mode everywhere; warnings
are errors in our targets.

**D-004 · Event log format.** Table `events`: `seq` (local insert order, never exported), `uuid`
(canonical upper-case, unique), `ts` (ms since 1970 UTC), `tz` (UTC offset in seconds at that moment),
`type`, `payload` (compact JSON, sorted keys), `device`. SQLite triggers reject every `UPDATE` and
`DELETE` on `events`. Derived state always replays events ordered by `(ts, uuid)`, so it is independent
of insert and merge order. `EventFactory` makes timestamps strictly increasing per device.
Unknown event types and settings keys are kept and ignored, so data from a newer version survives.

**D-005 · Signing.** Ad-hoc ("Sign to Run Locally") until the owner adds his Apple ID in Xcode; then
`DEVELOPMENT_TEAM` goes into `project.yml` so microphone and speech permissions survive rebuilds.
Bundle ID `app.wordwalk.Wordwalk`. Not sandboxed, no hardened runtime.

**D-006 · Settings are events.** Each change is a `settings.changed` event `{key, value}`; the last one
wins. Invalid values are ignored on replay. Device-only preferences (the second backup folder) live in
`UserDefaults` and are not exported, because a path on one Mac means nothing on another.

**D-007 · Default interface language: Russian.** SPEC only asks for a toggle; the owner reads Russian
best. Switching is instant: SwiftUI views get `.environment(\.locale)`, and `Loc.string` covers places
that need a `String` (menus, panels, window title). Keys are semantic (`section.today`).
`scripts/check_strings.py` fails the build check if a key used in code is missing, if a value is not
translated, if Russian has no Cyrillic, or if format specifiers differ.

**D-008 · Dark only for now.** `NSApp.appearance = .darkAqua` plus `preferredColorScheme(.dark)`.
The light theme is phase 8 and ships only if bug-free (SPEC §16).

**D-009 · Accent color.** The corgi orange (`DS.Palette.biscuit`) is applied explicitly, including
sidebar icons, instead of the macOS system accent, so the app keeps one warm accent (SPEC §16).
Five more accents exist for chests (phase 5/7).

**D-010 · Backups.**
- Names: `wordwalk-YYYY-MM-DD-HHmmss-<kind>.sqlite` in local time; kinds `daily`, `manual`,
  `before-restore`, `before-import`.
- Retention: the newest 30 `daily` (SPEC) plus the newest 10 of the other kinds, so manual backups never
  push out daily ones. Pruning only deletes files that match the naming pattern.
- The daily backup runs at launch and when the app becomes active, once per study day, and is skipped
  while there are no events yet.
- Each backup is written to a temporary file, switched to a single-file journal, checked with
  `quick_check`, then moved into place.
- The second folder gets a copy; if it is unavailable, the main backup still succeeds and the app shows
  a notice.
- Restore copies the chosen file to a staging area, verifies it, migrates it to the current schema,
  saves the current data as `before-restore`, then replaces the data. Files from a newer app version are
  refused.
- If the database cannot be opened at all, the startup screen offers recovery: the broken file is
  moved aside (never deleted) and a verified backup takes its place.

**D-011 · Export/import format v1.** JSON with `format: "wordwalk-export"`, `version`, all events
(payload as a JSON object), plus readable snapshots of settings and My words that import ignores.
Import parses and validates the whole file first; one broken event rejects the file. Then one
transaction inserts by uuid with `INSERT OR IGNORE`. A `before-import` backup is made first.

**D-012 · Mascot pipeline.** `scripts/mascot/mascot.swift` (run it directly). Vision foreground
instance masks; mask alpha ≤ 40 is cleared, which removes the floor shadow. All moods share one
863×846 canvas with the same scale, centered, feet on the bottom edge. Corrections: `joy` (dog
mid-jump, drawn smaller) is scaled ×1.15 and lifted 5% to keep the jump. The app icon is rendered
from `neutral` on a deep blue gradient. Outputs go to `Assets.xcassets/Mascot` and `AppIcon`.

**D-013 · Debug-only launch options** (`WORDWALK_DEBUG_SECTION`, `WORDWALK_DEBUG_TAB`,
`WORDWALK_DEBUG_LANGUAGE`, `WORDWALK_DEBUG_SHORTCUTS`) open a given screen for `screencapture`
checks. `WORDWALK_DATA_DIR` points any build at a temporary data folder (tests, screenshots).

**D-014 · Menu commands are never disabled.** The menu bar did not reliably refresh disabled states
from the model, which left ⌘1–⌘6 dead after launch. Every action guards itself instead.

**D-015 · UI test.** `WordwalkUITests` has its own scheme and is not part of the pre-commit gate
(CLAUDE.md requires unit tests). Synthesized ⌘, depends on the keyboard layout, so the test opens
Settings by clicking the sidebar.

**D-016 · FSRS choice deferred to phase 2,** when scheduling is built (SPEC §4: Swift package from
open-spaced-repetition if current, otherwise a port of ts-fsrs verified against its test vectors).

**D-017 · GitHub only at the very end (owner's decision, 2026-12-06).** Work stays in local git.
Pushing to a private GitHub repo happens once, when the app is complete, not during development.

## Phase 2 — Vocabulary core (2026-12-07)

**D-018 · FSRS-6 is ported to Swift, not added as a package.** No maintained Swift package fit the
fixed stack, so `WordwalkKit/Learning/FSRS.swift` implements the published FSRS-6 formulas with the
21 default weights (credited in CREDITS.md and About). Unit tests check it against values computed
from the reference formulas. Scheduling is day-based (study day starts at 04:00); a second review on
the same day uses the short-term stability formula. The due day is not stored: it is derived from
stability and the *current* desired-retention setting, so changing retention reschedules everything
without new events. Interval fuzz is deterministic, seeded from the event UUID, so a replay of the
log always gives the same schedule.

**D-019 · "I know this" and placement.** "I know this" on a new word records `item.known` and gives
the card stability 10 days. Words the placement test marks as known get stability 10 × (1 + 2·fuzz),
i.e. spread over 10–30 days, so hundreds of them never come due on the same day.

**D-020 · Placement test design.** 8 words per frequency band, easiest band first. Every third "Know"
is checked with a 4-option meaning question; a failed check counts the word as unknown. A band with
≥ 85 % known is marked known as a whole; the test stops at the first band below 50 %. The owner can
skip it and retake it from Today.

**D-021 · Grading and XP.** Choose-the-meaning answers are graded like typed ones (they are the
first exposure of a new word). XP: +2 per correct answer, +5 when a new word reaches its second
correct answer on its first day. A wrong answer brings the card back after 3 other cards in the same
session. A session can be left at any moment: every answer is an event, so nothing is lost and the
next session simply continues from the log.

**D-022 · Word content pipeline.** NGSL 1.2 gives the 2,809 words, ranks and English definitions;
Tatoeba gives candidate example sentences (3–12 words, at most one word outside the learner's
range). Russian meanings, hints, collocations and missing examples were written by Sonnet subagents
in 57 batches of 50 words from `scripts/content/WORDS_GUIDE.md`, checked by `check_batch.py`, then
spot-checked by hand. Generated batches are committed in `data/generated/words/`; `build_words.py`
builds `content/words/ngsl.json` deterministically. American English only: British-only senses
(e.g. *flat* = apartment) are removed.

**D-023 · UI test hooks (Debug builds only).** Synthesized typing follows the current keyboard
layout, and the owner's Mac uses a Russian layout. With `WORDWALK_DEBUG_EXPOSE_ANSWERS=1` a session
shows its current answer to the accessibility tree and ⌥⌘9 / ⌃⌥⌘9 fill in the right answer or a near
miss. `WORDWALK_DEBUG_PANEL_FILE` replaces the export/import file panels; `WORDWALK_DEBUG_MUTE`
silences speech. Release builds compile these out. ⌥⌘8 must not be used: it toggles the system Zoom.
The UI tests attach screenshots of every screen, used for the visual check.

**D-024 · Known words count as learned.** A word marked "I know this" (in a session or by the
placement test) counts as learned in Words and Stats until an Again answer shows it was forgotten.
Before this, the placement test said "you know about 100 words" while Words showed 45/100, because
only words with stability ≥ 21 days counted. Their review schedule is unchanged (D-019).

**D-025 · Session and placement keep the window buttons.** Hiding the window toolbar during a
session also hid the close/minimize/zoom buttons and the title bar (the window could not be dragged).
Now only the title and the sidebar button are removed and the toolbar background is hidden.

**D-026 · Signed with the owner's personal team (2026-12-07).** The owner added his Apple ID in
Xcode. `project.yml` now uses `DEVELOPMENT_TEAM` of his free personal team with automatic signing
("Apple Development"); `scripts/check.sh` and `scripts/install.sh` pass `-allowProvisioningUpdates`
so Xcode can create or renew the development certificate on its own. A stable signature keeps
macOS privacy permissions (microphone, speech recognition) across rebuilds.

## Phase 3 — Spoken extras, phrases and contractions

**D-027 · Spoken extras and the overlap.** NGSL-Spoken 1.2 has 721 lemmas: 697 are NGSL words and
get a `spoken` tag plus their spoken rank; the other 24 (all number words: two … ninety, hundred,
thousand, million) become Spoken extras with full word cards. The stats file lost the numbers of
"true" (a spreadsheet turned it into TRUE); it is still tagged. An extra enters the shared queue at
the median NGSL rank of the overlap words within 25 spoken ranks of it, so "two" comes at about 68
and "million" at about 650.

**D-028 · One item schema and one queue for every kind.** Words, Spoken extras, phrases and
contractions use the same JSON item schema (`kind`, plus `category`, `register`, `full`, `note`,
`accepted` where they apply) and the same memory, sessions and word card. `rank` is the place in the
single shared queue (SPEC §6.5). For phrases and contractions it is computed by
`build_items.py` as the largest of: the NGSL rank of the item's hardest word, a category floor
(standard contractions 1, conversation 101, phrasal verbs 301, reductions 501, idioms 1201) and a
usefulness slot (floor + list position × spacing), so they are spread over the course instead of
arriving at once. At the same rank a word comes before a contraction, a contraction before a phrase.
Bands, placement and text coverage stay NGSL-only.

**D-029 · Contraction exercises and answer checking.** The Contractions file is the only source of
answer-checking equivalences: the app builds its `AnswerChecker` from it. A contraction is learned
by choosing its full form (won't → will not), typing the short form from the full form, dictation
and fill-the-gap; for these items the check is strict ("I am" is not "I'm"). Reductions whose full
form contains a contraction (dunno → don't know) also match the fully expanded form (do not know).
Contractions are one word each, because checking replaces word by word.

**D-030 · Phrase content.** 150 phrasal verbs, 239 conversational chunks and discourse markers, 98
idioms, 68 standard contractions and 39 reductions were written by Sonnet subagents from
`scripts/content/PHRASES_GUIDE.md` and `CONTRACTIONS_GUIDE.md`, checked by `check_items.py`
(examples must contain the phrase as whole words, at most one word outside NGSL + Spoken) and
spot-checked by hand. Where a phrase was in two lists, phrasal verbs keep it (they have all verb
forms); idioms give way to conversation. "My words" (SPEC §5) is deferred to the polish phase.


## Phase 4

**D-031 · Grammar practice and XP.** A grammar answer is a `grammar.answered` event
`{topic, exercise, correct}`. It counts toward accuracy and the daily goal like a review. XP (+2,
SPEC §12 "correct review") is given once per exercise per study day, so repeating a practice cannot
farm XP. A topic is done when 80% of its exercises were answered correctly at least once. A practice
shows every exercise once in a random order; a wrong answer is asked once more at the end.

**D-032 · Grammar content.** The syllabus (`scripts/content/grammar_syllabus.json`, 64 topics:
A1 17, A2 17, B1 15, B2 15) follows SPEC §6.7. Eight Sonnet subagents wrote the topics from
`scripts/content/GRAMMAR_GUIDE.md`. `check_grammar.py` enforces the shape and the rules:
- Russian explanation, pattern table, 6–10 examples, 2–5 typical mistakes;
- 8–12 exercises: at least 4 "choose" and 3 "fix";
- a fix exercise must not accept its own wrong sentence, even after contractions are expanded;
- sentence vocabulary stays within the level (A1 ≤ NGSL 1000, A2 ≤ 1800), with at most 5% exceptions.

`build_grammar.py` writes `content/grammar/<level>.json`, and the content validator runs the same
checks. Before building, British words were replaced with American ones (store, movie, theater, on
the weekend). The "have got" topic adds that American English usually says "Do you have…?" and
"I don't have…".

**D-033 · Practice screens.** "Choose": number keys 1–4. "Fix": the field starts with the wrong
sentence, so it can be edited instead of retyped. Return checks; the answer is compared with the
contraction-aware checker, and a wrong answer gets a diff against the closest accepted sentence.
After every answer the app speaks the right sentence and shows its translation and a one-line
Russian reason. At A1–A2 the Russian translation is visible during the question; from B1 it appears
only after the answer (SPEC §6.6). The Grammar section opens on the first topic that is not done.


## Phase 5

**D-034 · Path units.** The Path is built at launch from the content; no unit file is shipped.
- One unit per grammar topic, in syllabus order: 64 units (A1 17, A2 17, B1 15, B2 15).
- A unit id is `u.` plus the topic slug (`g.a1.to-be` → `u.a1.to-be`), so ids stay stable while the
  content does not change order.
- The items of a level are taken from the shared queue in queue order (`Word.level`), then split
  evenly over that level's units: about 40–55 words, phrases and contractions per unit.
- Steps of a unit: learn its words, practice its grammar topic, a story (phase 6), then the unit
  review. The review opens when every item has been introduced and the topic is done (80%).
- A chest follows every third unit and every checkpoint.

**D-035 · Path progress and tests.** All of it is derived from events, like the rest of the app.
- `unit.tested {unit, score, passed, perfect}`, `checkpoint.tested {level, score, passed}`,
  `chest.opened {chest}`. The pass mark is 80%.
- XP from SPEC §12, each one only once: unit completed 50, perfect +20, checkpoint 200, chest 30.
- Unit review: a "match the pairs" warm-up (not scored), then 12 scored questions (4 type English,
  2 cloze, 2 build the sentence, 3 choose, 1 fix). Checkpoint: 30 questions from the whole level
  (10, 5, 5, 7, 3). Tiles get 2 distractors from A2 on. There is no feedback during a test; the
  summary lists the mistakes with the right answers. Tests do not grade FSRS cards, so a test never
  moves a review date.
- The current unit is the first unit not completed. Units before it are skipped when at least 85%
  of their items are already learned or marked known (for example after placement). Passing a
  level checkpoint skips the rest of that level. A checkpoint can be taken once its level is
  reached; it is suggested, but not required to go on.
- The first five chests unlock the five extra accent colors in order (honey, berry, mint, sky,
  lavender); later chests give XP only. Leaving a test asks first once an answer was given, because
  nothing is saved until the end.


## Phase 6

**D-036 · Stories and their vocabulary.** 68 stories: one per Path unit (id `s.` + the topic slug,
like units) and one level story at the end of each level (`s.<level>.level`). Lengths follow SPEC
§10. The plan is computed from the syllabus and the content (`scripts/content/story_schema.py`), so
the validator needs nothing from `data/build/`.
- Vocabulary limit of a unit story: the NGSL rank where the unit's new words end
  (`level start + level size × unit / units in level`). A level story may use the whole level.
- A1 stories may use the whole A1 range (the 500 most frequent words): no natural story fits in the
  30–100 words of the first units.
- Always allowed: days, months, hi/hello/bye/okay/yeah/thanks/sorry/please/yes/no/mom/dad (the NGSL
  ranks them low or leaves them out), the story's declared proper names, and contraction fragments.
- At most 5% of the words above the limit, and every one of them glossed in Russian (SPEC §6.5).
- A unit story uses at least 5 of the unit's new words and practices the unit's grammar topic.
- Dialogues: one paragraph per turn with a speaker. From B1 they use informal speech.
- Eight Sonnet subagents wrote the stories from `scripts/content/STORIES_GUIDE.md`. They were
  checked with `check_stories.py` and spot-checked by hand (direct speech got its quotation marks).

**D-037 · Reader.** Reading shows the stories by level; the reader follows the translation policy
(SPEC §6.6).
- A1–A2: the Russian translation is under every sentence.
- B1–B2: the text flows like a book. The translation is shown on click: the word card shows the
  sentence's Russian, and the Translation toggle (⌘T) shows it under every sentence.
- Clicking a word opens a card with its meaning (or the story's gloss), the base form, the easy
  English definition from B1, a sound button and "Add to reviews". That button records `item.queued`;
  the next session introduces queued items first, before the queue order. Specific lists ignore the
  queue.
- Listen (⌘R) reads the story sentence by sentence and highlights the spoken sentence and word,
  using the speech synthesizer's callbacks. It starts from the clicked word's sentence.
- The questions give immediate feedback. When all are answered, `story.read {story, correct,
  total}` is recorded; the first read gives 20 XP (SPEC §12), and later reads keep the best score.
- On the Path, the story is step 3. "Continue Path" suggests it before the unit review, but the
  story does not lock the review.

## Phase 7

**D-038 · Achievements and the player level.** 25 achievements (SPEC §12: word milestones Top-100 …
Full NGSL, Spoken / Phrases / Contractions complete, streaks 7 / 30 / 100 / 365, the four checkpoints,
100 / 1,000 / 10,000 answers, 1 / 10 / 50 stories, the first unit, a perfect unit, the first week = 7
different study days). The goals are measured from the derived state (`AchievementMeter`), but an
unlock is recorded as an `achievement.unlocked` event the first time a goal is met. So an award stays
even if a learned word is later forgotten (stability can drop after a lapse), it has a date, and merge
stays idempotent (duplicates collapse; the earliest day wins). The check runs after every recorded
event and after launch, import and restore. Achievements give no XP. Player level: level n starts at
25·(n−1)² XP (level 5 at 400, level 10 at 2,025, level 30 at 21,025), so at about 100 XP a day the owner
reaches level 20 in about three months and level 30–40 in a year.

**D-039 · Biscuit's lines, reactions and UI sounds.** 50 lines (en + ru, at most 8 words) in the String
Catalog as `mascot.<moment>.<n>`, shown in the app language; a line is picked by the study day (or a
celebration counter), so it does not change on every redraw. Today and Profile show a celebration
(unit, checkpoint, chest, achievement) for 15 minutes, then the usual moods. In word sessions and
grammar practice a small Biscuit sits in the top bar: thinking while waiting, oops on the 1st, 4th, 7th…
wrong answer, joy (with a spring bounce) on every 5th right answer in a row, each with a short line.
The level checkpoint and unit reviews give no per-answer feedback, so they have no reactions. UI sounds:
four soft bell tones made by `scripts/make_sounds.py` (sine partials, deterministic) and bundled as WAV;
played only for correct, wrong, unit/checkpoint passed and chest, with the Settings toggle and volume.
`check_strings.py` also checks keys built at run time (achievements, profile groups, Biscuit's lines).

**D-040 · Shadowing.** "Repeat aloud" opens from the reader (⇧⌘R, from the selected sentence) and from
a session summary (the first examples of up to six of the session's items). It records nothing and never
changes a word's memory, so it cannot block progress; "Got it" / "Not yet" (1 / 2) are always there.
Microphone and speech-recognition permission are asked only when shadowing opens for the first time;
if either is denied, or no on-device English model exists, the screen says so and works with self-check
only. Recognition: `SpeechTranscriber` + `SpeechAnalyzer` when the en-US model is already installed
(checked with `installedLocales`), otherwise `SFSpeechRecognizer` with `requiresOnDeviceRecognition`.
The app never asks the system to download a model, so it stays offline. Matching (`ShadowingMatch`)
counts each heard word once, in any order; digits 0–20 match number words and unambiguous contractions
match their parts. Listening stops when every word was heard, on Return, or after 12 seconds. Checked
on this Mac: the en-US transcriber model is installed and recognized a synthesized sentence exactly.

**D-041 · My words.** Own words are `myword.added {id, en, ru, example?}` / `myword.removed {id}` events,
so export, import and merge carry them like everything else. The id is `my.` + the lowercased English
(spaces → dashes), so the same word added on two Macs merges into one item, and adding it again updates
it. They become items of kind `mine` (rank 100,000+, no level) joined to the bundled library off the main
actor. In walk sessions they come right after "Add to reviews" words and before the NGSL queue, because
the learner chose them; the daily new-item limit still applies. CSV import (`en,ru,example?`) accepts a
header line, quotes, a BOM, CRLF, and `;` or tab separators; bad lines are skipped and listed by number.

**D-042 · Light theme as an option.** The light theme was checked screen by screen (Today, Path, Words,
Grammar, Reading, Stats, Profile, Settings and a study session) and showed no layout or contrast bugs,
so it ships as a choice in Settings → Interface → Theme: Dark (default), Light, or As in macOS. The
choice is a normal `setting.changed` event, so it syncs with backups like the other settings. Dark is
applied before the first window appears, so there is no flash of the wrong theme at launch.

**D-043 · Window frame.** SwiftUI brings the window back through macOS window restoration, which is
skipped after "Quit and Close All Windows" or when "Close windows when quitting an app" is on; the window
then opened at the default size. `WindowFrameKeeper` gives the main window the AppKit autosave name
`Wordwalk.main`, so AppKit saves the frame on every move or resize and the app applies it at launch.
UI tests pass `WORDWALK_DEBUG_FRESH_WINDOW=1` and `-ApplePersistenceIgnoreState YES`, so they always start
with the default window size: a smaller remembered window once pushed a button below the visible area.

**D-044 · Cornflower accent (owner's choice, 2026-12-07).** The owner chose cornflower blue #5A9BE0 over
the warm corgi orange of SPEC §16, from a palette of pastel and mid blues shown on the real controls. It
keeps white button labels as readable as the orange did (paler pastels did not). Cornflower (the `sky`
choice, so stored settings stay valid) is the default and the app's asset accent; Biscuit orange stays
free as the second color, and the first four chests unlock honey, berry, mint and lavender. A learner
who picked an accent before keeps it, because the choice is a `settings.changed` event.

**D-045 · Build folder hidden from Spotlight.** Spotlight listed every build copy of the app (Debug,
Release, the UI-test runner) next to `/Applications/Wordwalk.app`, which confused the owner. The scripts
now build into `build/DerivedData.noindex`; Spotlight skips folders ending in `.noindex`. The old
`build/DerivedData` (only regenerable build output) went to the Trash after its apps were unregistered
from Launch Services.

**D-046 · Public repository with split licenses (owner's decision, 2026-12-07).** This replaces the
private-repo plan of D-017. The repo `aitela3d/wordwalk` is public, with an English README and
screenshots in `docs/screenshots/` taken from a demo history (never the owner's data). Code is MIT
(`LICENSE`). Learning content is CC BY-SA 4.0, as the NGSL requires for adaptations; Tatoeba sentences
stay CC BY 2.0 FR. The Biscuit artwork is all rights reserved and only included so the app builds.
The public repo gets one clean commit (local branch `public`, author `aitela3d`) without `CLAUDE.md`
and `PROGRESS.md`, which hold the owner's personal notes (owner's choice); the full history stays local.
To publish an update, commit to `main`, then rebuild the `public` commit from `main` without those two
files and push it.
Percentages now follow the app language rather than the macOS region, so the English interface shows
"70.3%" on a Russian Mac. Debug builds accept `WORDWALK_DEBUG_WINDOW_SIZE=WxH` for screenshots of a
fixed size.

**D-047 · Downloadable build on GitHub Releases (owner's decision, 2026-12-07).** Visitors from the
posts are learners, not developers, so the repo now offers `Wordwalk.dmg` on GitHub Releases next to
the build-from-source steps. `scripts/release.sh` builds it from the published source. The release
build is ad-hoc signed, not with the owner's personal team: a free team cannot notarize anyway, and an
Apple Development certificate would put the owner's account details into a public file. Without
notarization macOS blocks the first launch, so the README explains the one-time
Privacy & Security → Open Anyway step. Apple silicon only, as before. The asset name stays
`Wordwalk.dmg` so `releases/latest/download/Wordwalk.dmg` keeps working for later versions. From now on
the public repo gets normal commits on top of "Wordwalk 1.0" (same changes as `main`, without CLAUDE.md
and PROGRESS.md), so its published history is never rewritten.

**D-048 · Open about how the app was made (owner's decision, 2026-12-07).** The README now says
plainly that the owner designed Wordwalk (idea, spec, product decisions) and Claude Code built it, and
links an English "interesting facts" PDF (`docs/wordwalk-facts.pdf`, also attached to the v1.0.0
release) with the time, cost, code and content numbers. The same framing goes into the social posts.
The app itself still has no AI and makes no network calls.

**D-049 · A big Biscuit beside the exercise (owner's request, 2026-12-12).** The 48 pt Biscuit in the top
bar (D-039) was too small to notice. In word sessions and grammar practice he is now up to 360 pt tall
(about 8 cm on the owner's screen, smaller only in a small window) and stands beside the exercise; the
pair is centered in the window (`ExerciseStage`). He is beside and not above the exercise, because at
this size the options or the answer card would not fit under him. He keeps his place between the question
and the answer and while a long card scrolls; his lines appear over his head. Reactions did not change.
Tests (unit review, checkpoint, placement) still have no Biscuit during the questions.

**D-050 · Only natural voices, and a way to get better ones (owner's report, 2026-12-22).** With no
downloaded voice, "Best installed" sorted equal voices by name and picked Albert, a macOS joke voice.
`SpeechVoice` in WordwalkKit now ranks the voices: joke and old robotic ones (`com.apple.speech.synthesis.voice.*`,
`com.apple.eloquence.*`) are never offered, a stored choice of one falls back to the best voice, and a
poorer copy of the same voice is hidden. macOS 26 renamed Spoken Content to Read & Speak, so the old
path in About led nowhere; Settings and About now show the right path and a button that opens the page.
The list updates by itself after a download. The owner's Mac has Ava and Zoe (Premium).

**D-051 · Phone version and sync through a private GitHub repository (owner's request, 2026-12-22).** The
owner asked for Wordwalk on the phone "exactly like Latent": an installable web app and free sync through
GitHub. This replaces "Mac only" and "no network at all" (SPEC §2, §3, §19; CLAUDE.md rule 1).
- *Phone version:* `web/` (Vite + React + TypeScript, the versions Latent uses, pinned exactly), published to
  GitHub Pages from the branch `gh-pages`. A native iPhone app would need a paid Apple account or a new
  install every 7 days. It works offline after the first visit. The content is the same `content/` folder, the
  texts come from the String Catalog, and the study rules are a TypeScript port of WordwalkKit; fixtures made
  by the Swift code (`scripts/make_fixtures.sh`) prove that both count the same.
- *Sync:* off until the owner pastes a key; without it the app makes no network calls, as before. The only
  address is `api.github.com`, the only repository is the owner's private `wordwalk-data`; a public one is
  refused. The key lives in the Mac keychain and in the phone's browser storage, never in backups or exports.
- *Format:* the event log is already append-only with unique ids and derived state does not depend on the
  order of merging (SPEC §15), so sync is a union of events. Files are
  `devices/<device of the events>/<Monday, UTC>.json`; a week keeps uploads small and the file count low.
  After reading, a device always knows at least what the file holds, so it writes a file only when it has more
  events of that device and week than the file does. No event can be lost, also after a restore or an import.
- *Shared:* everything that is an event, and the study settings (new items, goal, retention). The look, the
  language, the voice and the sounds of the phone stay on the phone.
- *Mac only:* shadowing (Safari would send the voice to Apple's servers), CSV import, SQLite backups.
- *When:* at launch, on returning to the app, 60 s after the last change, 1.5 s after a session or a test, on
  leaving, on quitting (the Mac waits up to 5 s) and every 5 minutes while open. Failures are repeated with
  growing pauses, up to 30 minutes. Without the internet nothing is shown as an error.
- *Safety:* the Mac makes a backup before sync is turned on. A file is written only over the version that was
  read, so a simultaneous write by the other device makes this one read again. A file of a newer format stops
  the exchange instead of being guessed at.
- *Restoring an old backup* with sync on brings the newer events back from GitHub, because they still exist
  there. To really go back, turn sync off first. The restore screen says so.
- *Tests:* `scripts/check.sh` runs the phone version's types, unit tests, build and browser tests as well.
  `scripts/e2e_sync.sh` lets the real Mac code and the real phone app exchange progress through a local server
  that behaves like GitHub.
- *One copy of the app:* `scripts/clean_builds.sh` removes the copies that builds leave in `build/`, so macOS
  shows only the installed one.
- *A fix found on the way:* reviews with the same due day, stability and rank (a word and a contraction can
  share a rank) came in a random order that changed from run to run. The id now settles ties on both sides.

**D-052 · No local paths in the downloadable app (2026-12-22).** The debug symbols in the released binaries named
the source files on the build Mac, and with them its user account. `scripts/release.sh` now strips the debug
symbols, maps the remaining paths to the repository root, and stops if a local path is still inside.

**D-053 · The iPhone speaks with the voice chosen in its settings (2026-12-23).** Safari lists only the built-in
voices to web pages, so a downloaded Enhanced or Premium voice never appears in Wordwalk's own list, and naming a
voice always meant the plain Samantha. An utterance without a voice is spoken by the voice chosen for English in
Settings → Accessibility → Spoken Content → Voices. So the phone version names no voice on the iPhone, shows no list
there, and explains where to choose. Other browsers keep the list. The owner chose this over audio recorded in
advance (Ava in the private repository, or a free model) and over a native iPhone app.
