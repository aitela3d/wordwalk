// Turns the Mac app's own files into the files the phone version loads. Nothing here is written by hand:
//   items.json      words, Spoken extras, phrases and contractions (content/), without the Tatoeba ids
//   grammar.json    topics; stories.json    stories
//   strings.json    { ru, en } from the String Catalog, only the keys a phone can show
//   sounds/*.wav    the interface sounds
import { copyFileSync, mkdirSync, readFileSync, rmSync, writeFileSync } from 'node:fs'
import { join } from 'node:path'
import { fileURLToPath } from 'node:url'

const root = fileURLToPath(new URL('../../', import.meta.url))
const out = fileURLToPath(new URL('../generated/', import.meta.url))
const json = (path) => JSON.parse(readFileSync(join(root, path), 'utf8'))
const fail = (text) => { throw new Error(`content: ${text}`) }

const manifest = json('content/manifest.json')
if (manifest.schema !== 1) fail(`unknown schema ${manifest.schema}`)
const items = []
const grammar = []
const stories = []
for (const { path, kind } of manifest.files) {
  const file = json(`content/${path}`)
  if (file.schema !== 1) fail(`${path}: unknown schema`)
  if (kind === 'grammar') grammar.push(...file.topics)
  else if (kind === 'stories') stories.push(...file.stories)
  else if (['words', 'phrases', 'contractions'].includes(kind)) items.push(...file.words)
}
for (const w of items) {
  w.examples = w.examples.map(({ en, ru }) => ({ en, ru }))
  for (const k of Object.keys(w)) if (w[k] === null || (k === 'definition' && w[k] === '')) delete w[k]
}
for (const [name, list] of Object.entries({ items, grammar, stories })) {
  if (!list.length) fail(`no ${name}`)
  if (new Set(list.map((x) => x.id)).size !== list.length) fail(`two ${name} with one id`)
}

/** Mac-only screens: menus, panels, backups, shortcuts, shadowing. */
const SKIP = /^(menu|panel|shortcuts|shadowing|failure|backup)\.|^settings\.(voice\.(more|openSystem|automatic)|tab)|^about\.(voice|privacy|section\.voice|credit\.speech)|\.keysHint$|^quiz\.pairsHint|^words\.mine\.import|^today\.comingSoon|\.(help|importHelp|clickHint)$/
const KEEP = new Set(['settings.accent.help', 'settings.retention.help'])
const strings = { ru: {}, en: {} }
for (const [full, entry] of Object.entries(json('Wordwalk/Resources/Localizable.xcstrings').strings)) {
  const key = full.split(' ')[0]
  if (SKIP.test(key) && !KEEP.has(key)) continue
  for (const lang of ['ru', 'en']) {
    if (key in strings[lang]) fail(`two texts for ${key}`)
    const l = entry.localizations[lang]
    const plural = l.variations?.plural
    strings[lang][key] = plural ? Object.fromEntries(Object.entries(plural).map(([form, x]) => [form, x.stringUnit.value])) : l.stringUnit.value
  }
}

rmSync(out, { recursive: true, force: true })
mkdirSync(join(out, 'sounds'), { recursive: true })
const save = (name, value) => writeFileSync(join(out, `${name}.json`), JSON.stringify(value))
save('items', items)
save('grammar', grammar)
save('stories', stories)
save('strings', strings)
for (const s of ['correct', 'wrong', 'unit', 'chest']) copyFileSync(join(root, `Wordwalk/Resources/Sounds/${s}.wav`), join(out, `sounds/${s}.wav`))
console.log(`content: ${items.length} items, ${grammar.length} topics, ${stories.length} stories, ${Object.keys(strings.ru).length} texts`)
