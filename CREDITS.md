# Credits

Wordwalk is a personal, non-commercial app. Every source is listed here and on the About screen.

## Content
- **NGSL 1.2** and **NGSL-Spoken 1.2** — © Charles Browne, Brent Culligan, Joseph Phillips.
  [newgeneralservicelist.com](https://www.newgeneralservicelist.com). License: CC BY-SA 4.0.
  The word list, ranks and English definitions (NGSL 1.2) are in `content/words/ngsl.json`.
  NGSL-Spoken 1.2 gives the `spoken` tag and spoken ranks of NGSL words and the Spoken extras with
  their English definitions (`content/words/spoken.json`).
- **Tatoeba** example sentences — [tatoeba.org](https://tatoeba.org). License: CC BY 2.0 FR.
  Sentence IDs are kept with every example taken from Tatoeba (`enTatoeba`, `ruTatoeba`).
- Russian meanings, collocations, phrases, contractions, grammar lessons, exercises, stories and tests
  are written during development and shipped as static JSON. Nothing is generated at runtime.

## Art
- **Biscuit (Бисквит)**, the corgi mascot — artwork provided by the app's owner (`pics/`).

## Sound and speech
- UI sounds (correct, wrong, unit done, chest) are synthesized by `scripts/make_sounds.py` during
  development and ship as WAV files. No third-party audio.
- Pronunciation uses the voices built into macOS and, in the phone version, into the phone; shadowing
  (Mac only) uses Apple's on-device speech recognition. Nothing is downloaded or sent anywhere.

## Code
- **FSRS-6** spaced-repetition algorithm and its default parameters — Open Spaced Repetition
  ([github.com/open-spaced-repetition](https://github.com/open-spaced-repetition)). License: MIT.
  Ported to Swift in `WordwalkKit/Learning/FSRS.swift`.
- **GRDB.swift** 7.12.1 — © Gwendal Roué. [github.com/groue/GRDB.swift](https://github.com/groue/GRDB.swift).
  License: MIT.
- **Phone version** (`web/`): React and React DOM, © Meta Platforms, Inc. and affiliates (MIT), and
  Workbox, © Google LLC (MIT). Their license texts are in `web/public/licenses.txt`.

## Licenses
- **Code** — MIT, see [LICENSE](LICENSE).
- **Learning content** (`content/`, `data/generated/`) — CC BY-SA 4.0, because it builds on the NGSL.
  Tatoeba sentences stay under CC BY 2.0 FR.
- **Biscuit artwork** (`pics/`, the app icon and the mascot images in the app) — all rights reserved.
  It is included so the app builds; it is not covered by the licenses above.
