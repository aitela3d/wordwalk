<p align="center">
  <img src="docs/icon.png" width="128" height="128" alt="Wordwalk app icon: Biscuit the corgi">
</p>

<h1 align="center">Wordwalk</h1>

<p align="center">
  <b>A native macOS app and a phone web app for learning English, from A1 to a confident B2.</b><br>
  Built for Russian speakers. Free, works offline, no account. With Biscuit the corgi.<br>
  <sub>Designed by me, built with Claude Code · <a href="#how-it-was-made">how it was made</a> ·
  <a href="docs/wordwalk-facts.pdf">interesting facts about version 1.0 (PDF)</a></sub>
</p>

<p align="center">
  <img alt="macOS 26+" src="https://img.shields.io/badge/macOS-26%2B-111827?logo=apple&logoColor=white">
  <img alt="Apple silicon" src="https://img.shields.io/badge/Apple%20silicon-arm64-111827">
  <img alt="Swift 6" src="https://img.shields.io/badge/Swift-6-F05138?logo=swift&logoColor=white">
  <img alt="SwiftUI" src="https://img.shields.io/badge/UI-SwiftUI-5A9BE0">
  <img alt="Works offline" src="https://img.shields.io/badge/works-offline-2EA043">
  <img alt="Phone version: React and TypeScript" src="https://img.shields.io/badge/phone-React%20%2B%20TypeScript-3178C6?logo=typescript&logoColor=white">
  <img alt="Tests" src="https://img.shields.io/badge/tests-210%20passing-2EA043">
  <a href="LICENSE"><img alt="MIT license" src="https://img.shields.io/badge/code-MIT-blue"></a>
  <a href="#license"><img alt="Content CC BY-SA 4.0" src="https://img.shields.io/badge/content-CC%20BY--SA%204.0-blue"></a>
</p>

<p align="center">
  <a href="https://github.com/aitela3d/wordwalk/releases/latest/download/Wordwalk.dmg"><img alt="Download Wordwalk for Mac" src="https://img.shields.io/badge/Download-Wordwalk%20for%20Mac-2EA043?style=for-the-badge&logo=apple&logoColor=white"></a><br>
  <sub>Free · 11 MB · macOS 26+ on Apple silicon · <a href="#install">first launch steps</a></sub>
</p>

<p align="center">
  <a href="https://aitela3d.github.io/wordwalk/"><img alt="Open Wordwalk on a phone" src="https://img.shields.io/badge/Open-Wordwalk%20on%20a%20phone-5A9BE0?style=for-the-badge&logo=safari&logoColor=white"></a><br>
  <sub>Any phone browser · works offline · <a href="#on-the-phone">about the phone version</a></sub>
</p>

<p align="center">
  <img src="docs/hero.png" alt="Wordwalk Today screen with Biscuit the corgi, a 49-day streak and the Start Walk button">
</p>

---

## Why Wordwalk

Most language apps want an account, a subscription and a network connection, and most of them
teach isolated words with little grammar or reading. Wordwalk is the opposite:

- **One app for the whole route.** Vocabulary, grammar, graded reading, listening and speaking
  practice live on one path, from A1 to B2.
- **Real memory science.** Every word is scheduled with **FSRS-6**, a modern spaced-repetition
  algorithm. The main exercise is active recall: you type the English, you don't just tap a card.
- **Private by design.** No account, no analytics, no ads, no AI services. Your progress lives in a
  local SQLite file with automatic daily backups. The Mac app makes **zero network calls** unless you
  turn on sync with your phone, and then it talks only to your own private GitHub repository.
- **Native and fast.** SwiftUI, dark-first, full keyboard control, Russian and English interface.

## Features

| | |
|---|---|
| **Today** — one button starts a "walk": due reviews first, then new words. A daily XP goal, a streak and Biscuit cheering you on. | **Path** — 64 units from A1 to B2. Each unit is words → grammar → a story → a unit test. Level checkpoints and chests along the way. |
| <img src="docs/screenshots/today.png" alt="Today screen"> | <img src="docs/screenshots/path.png" alt="Path screen"> |
| **Words** — 3,400+ items: the NGSL core list, spoken extras, phrasal verbs, chunks, idioms and contractions. Every card has natural Russian meanings, examples, collocations and audio. | **Grammar** — 64 topics written for Russian speakers, with patterns, common mistakes and 634 practice exercises. |
| <img src="docs/screenshots/words.png" alt="Words screen with a word card"> | <img src="docs/screenshots/grammar.png" alt="Grammar topic"> |
| **Reading** — 68 graded stories (A1–B2) with line-by-line translation, tap-to-translate, read-along audio, shadowing and comprehension questions. | **Practice** — typed recall, dictation, cloze, sentence building, match pairs and shadowing with on-device speech recognition. |
| <img src="docs/screenshots/reading.png" alt="Reading a story with a word translation"> | <img src="docs/screenshots/session.png" alt="A typed recall exercise"> |
| **Stats** — words learned (recalled three weeks later), text coverage, accuracy, streaks and level checkpoints. | **Profile & awards** — player level, 25 awards and accent colors you unlock by opening chests. |
| <img src="docs/screenshots/stats.png" alt="Stats screen"> | <img src="docs/screenshots/profile.png" alt="Profile and awards"> |
| **Settings** — interface language, theme, accent color, daily goal, target retention, voice and backups. | **Light theme** — dark by default; light and system themes are one click away. |
| <img src="docs/screenshots/settings.png" alt="Settings"> | <img src="docs/screenshots/light-theme.png" alt="Reading in the light theme"> |

<p align="center">
  <img src="docs/screenshots/russian.png" width="70%" alt="The Today screen in Russian"><br>
  <sub>The whole interface is available in Russian and English.</sub>
</p>

## On the phone

**[aitela3d.github.io/wordwalk](https://aitela3d.github.io/wordwalk/)** has the same words, grammar,
stories, path and awards, made for one hand and a phone screen.

| Today | An exercise | The path | A story |
|---|---|---|---|
| <img src="docs/screenshots/phone-today.png" alt="Today on the phone"> | <img src="docs/screenshots/phone-exercise.png" alt="A typed exercise with Biscuit above the answer"> | <img src="docs/screenshots/phone-path.png" alt="The path with finished and open units"> | <img src="docs/screenshots/phone-story.png" alt="A story with a tapped word"> |

- **Install it:** open the link in Safari on the iPhone, tap **Share → Add to Home Screen**. On
  Android, choose **Install app** in the browser menu. It then opens like an app and works offline.
- **A more natural voice on the iPhone:** open **Settings → Accessibility → Spoken Content → Voices →
  English**, download a US voice marked *Enhanced* or *Premium* and select it. Wordwalk speaks with
  the voice chosen there.
- **Only on the Mac:** shadowing with the microphone, importing words from a file, and daily backups.

Without sync, progress stays in the browser of the phone. iOS may clear the storage of a page that
you don't open for a long time, so add it to the Home Screen or turn on sync.

### Sync with the Mac

Sync is optional and off by default. It shares progress between the Mac and the phone for free,
through a private GitHub repository of your own.

1. Create an empty **private** repository named `wordwalk-data` in your GitHub account.
2. In Wordwalk, open **Settings → Phone** and press **Create a key on GitHub**. Under *Repository
   access*, choose *Only select repositories → wordwalk-data*, then generate the token.
3. Paste the key in the settings on the Mac and on the phone.

Both devices then read and write the same history. It is a union of events, so two devices can study
offline for days and nothing is lost when they meet.

## How the learning works

1. **Placement.** A 5-minute adaptive test on first launch marks the words you already know, so
   you never start from "cat" and "dog" if you don't need to.
2. **Active recall first.** The main exercise is Russian → English, typed. Answer checking accepts
   contractions and synonyms, shows typos letter by letter, and notices a wrong keyboard layout.
3. **Spaced repetition.** FSRS-6 (ported to Swift and unit-tested against the reference formulas) picks
   the best day to see each word again, at a target retention you choose (85–95%).
4. **Words in context.** Each unit teaches about 50 words, then the grammar that uses them, then a
   story built from them, then a test. Weak words ("leeches") get extra attention.
5. **Comprehensible input.** Stories are written inside the learner's level, with every line
   translated and every word clickable.
6. **Speaking.** Shadowing: listen, say it aloud, and see which words the on-device recognizer
   understood. It never blocks progress.

## What's inside

| Content | Amount |
|---|---|
| Core words (NGSL 1.2) | 2,809 |
| Spoken extras (NGSL-Spoken) | 24 |
| Phrases: phrasal verbs, chunks, idioms | 487 |
| Contractions and reductions | 107 |
| Example sentences with Russian translations | 6,854 |
| Collocations | 8,460 |
| Grammar topics / exercises | 64 / 634 |
| Graded stories / comprehension questions | 68 / 251 |
| Interface strings (English + Russian) | 586 × 2 |

All content ships inside the app as static JSON. Nothing is generated or downloaded at runtime.

## Privacy

- No servers of ours, accounts, analytics, telemetry, crash reporting or remote assets.
- The Mac app goes online only after you paste a sync key, and then only to `api.github.com`, for your
  own private `wordwalk-data` repository. A public repository is refused.
- The phone version is loaded from GitHub Pages and then talks to nobody, except GitHub if you turn
  on sync.
- The Mac keeps the key in the Keychain. The phone keeps it in the browser's storage, so give the key
  access to `wordwalk-data` only. It never gets into exports or backups.
- Pronunciation uses the system voices of the Mac or the phone. Shadowing (Mac only) uses Apple's
  **on-device** speech recognition. The microphone is requested only when you first open a speaking
  exercise.
- Your progress is an append-only event log in
  `~/Library/Application Support/Wordwalk/wordwalk.sqlite`. Everything else (card states, XP,
  streaks, stats) is derived from it and can always be rebuilt.
- A backup is written once a day (the last 30 are kept). You can add a second backup folder,
  restore from any backup, and export or import all your data as JSON.

## Install

### Download

You need a Mac with Apple silicon and macOS 26 or later.

1. Download **[Wordwalk.dmg](https://github.com/aitela3d/wordwalk/releases/latest/download/Wordwalk.dmg)**
   from the [latest release](https://github.com/aitela3d/wordwalk/releases/latest).
2. Open it and drag **Wordwalk** into **Applications**.
3. Open Wordwalk. The first time, macOS says it could not verify the app, because Wordwalk is a
   free app that is not notarized by Apple. Click **Done**, then go to
   **System Settings → Privacy & Security**, scroll down and click **Open Anyway** next to the
   message about Wordwalk. Confirm with your password or Touch ID.

You only need to do this once. To update, download the new version and replace the app. Your
progress stays in `~/Library/Application Support/Wordwalk/` and is not touched.

### Build from source

Building takes a few minutes.

**Requirements:** a Mac with Apple silicon, macOS 26 or later, Xcode 27, and
[XcodeGen](https://github.com/yonaskolb/XcodeGen) (`brew install xcodegen`).

```bash
git clone https://github.com/aitela3d/wordwalk.git
cd wordwalk
```

Open `project.yml` and set `DEVELOPMENT_TEAM` to your own team ID (any free Apple ID works:
Xcode → Settings → Accounts). Signing with a real team lets macOS remember the microphone and
speech permissions between builds. Then build and install:

```bash
scripts/install.sh
```

The script generates the Xcode project, builds a Release version and copies `Wordwalk.app` to
`/Applications`.

## Keyboard

Everything works from the keyboard. `⌘1`–`⌘6` switch sections, `⌘,` opens Settings, `Return`
checks an answer, and `⌘/` shows the full list of shortcuts.

## Architecture

```
Wordwalk/            SwiftUI app: screens, study sessions, reader, audio, design system
WordwalkKit/         Pure Swift core: FSRS-6, event log, derived state, path, answer checking, sync
WordwalkKitTests/    144 unit tests (Swift Testing)
WordwalkUITests/     6 UI smoke tests (XCUITest)
web/                 Phone version: 44 unit tests (Vitest), 22 browser tests (Playwright, WebKit)
content/             Bundled learning content (JSON)
scripts/             Content pipeline (Python standard library), checks, install
docs/DECISIONS.md    The log of every design decision
```

- **Stack:** Swift 6 with strict concurrency, SwiftUI, [GRDB.swift](https://github.com/groue/GRDB.swift)
  7.12.1 (the only dependency), XcodeGen. Phone version: React 19, TypeScript, Vite, Workbox.
- **Event sourcing.** The database has one source of truth: an append-only `events` table. State is
  replayed from events, so a migration or an import can never lose progress. Import merges by event
  UUID, so it is idempotent and order-independent.
- **Two apps, one set of rules.** The phone version (React, TypeScript, Vite, an installable web app)
  repeats the study rules in TypeScript. The Swift code writes 7 weeks of example study into shared
  test files, and the web tests must get the same cards, plans, streaks and awards from it.
- **Sync without a server.** Each device keeps its weekly event files in a private GitHub repository.
  A file is written only over the version that was read, so nothing can be overwritten unseen.
- **Off the main thread.** Database and content loading run off the main actor; a 100,000-event
  history opens in well under a second.
- **Content pipeline.** Deterministic Python scripts (standard library only) parse the sources,
  merge the written content and validate every file against a strict schema.

Before every commit, `scripts/check.sh` runs the build (warnings are errors), all tests,
`swift format lint`, the content validator, the String Catalog check, and the types, tests and build of
the phone version. `scripts/e2e_sync.sh` lets the real Mac code and the real phone app exchange
progress through a local server that behaves like GitHub.

## How it was made

I designed Wordwalk: the idea, a detailed spec ([SPEC.md](SPEC.md)) and the product decisions along
the way. [Claude Code](https://claude.com/claude-code) (Claude Opus 5.5) built it phase by phase: the
code, the tests and the learning content. Claude Sonnet 5.5 helpers wrote content batches in
parallel, and a validator checked every batch before it went into the app. Every decision is logged
with its reason in [docs/DECISIONS.md](docs/DECISIONS.md).

Version 1.0 took about 5 hours of agent time and about 20 messages from me. The phone version and sync
came two weeks later, built by Claude Opus 5.6. The app itself has no AI inside:
all content was prepared during development and ships as static files.

The numbers behind it (time, cost, code and content) are in
**[Interesting facts about Wordwalk (PDF)](docs/wordwalk-facts.pdf)**. It describes version 1.0, before
the phone version and sync.

## Credits

- **NGSL 1.2** and **NGSL-Spoken 1.2** © Charles Browne, Brent Culligan, Joseph Phillips —
  [newgeneralservicelist.com](https://www.newgeneralservicelist.com), CC BY-SA 4.0.
- **Tatoeba** example sentences — [tatoeba.org](https://tatoeba.org), CC BY 2.0 FR. Sentence IDs
  are kept with every example.
- **FSRS-6** by [Open Spaced Repetition](https://github.com/open-spaced-repetition), MIT.
- **GRDB.swift** © Gwendal Roué, MIT. The phone version uses React (MIT) and Workbox (MIT).

The full list is in [CREDITS.md](CREDITS.md) and on the app's About screen.

## License

- **Code** — [MIT](LICENSE).
- **Learning content** (`content/` and `data/generated/`) — [CC BY-SA 4.0](https://creativecommons.org/licenses/by-sa/4.0/),
  because it builds on the NGSL. Tatoeba sentences stay under CC BY 2.0 FR.
- **Biscuit the corgi** (`pics/`, the app icon and the mascot images) — © the Wordwalk author,
  all rights reserved. The artwork is included so the app builds; please don't reuse it elsewhere.
