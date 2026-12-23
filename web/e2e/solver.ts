import { expect, type Page } from '@playwright/test'
import { BLANK, makeCloze, rightTyped } from './lib'
import { library } from '../tests/content'
import { GAP, rightSentence } from '../src/core/types'

/** A voice that says nothing but remembers what it was asked to say. */
export const fakeVoice = (page: Page) => page.addInitScript(() => {
  const voice = { voiceURI: 'com.apple.voice.compact.en-US.Samantha', name: 'Samantha', lang: 'en-US', localService: true, default: true }
  class Utterance { text: string; voice = null; lang = ''; rate = 1; onstart: (() => void) | null = null; onend: (() => void) | null = null; onboundary: ((e: object) => void) | null = null; constructor(t: string) { this.text = t } }
  const said: string[] = []
  const voices: (string | null)[] = []
  let queue: Utterance[] = []
  let timer = 0
  const next = () => { const u = queue[0]; if (!u) return; u.onstart?.(); u.onboundary?.({ name: 'word', charIndex: 0 }); timer = window.setTimeout(() => { queue.shift(); u.onend?.(); next() }, 400) }
  const synth = { speaking: false, pending: false, getVoices: () => [voice], speak: (u: Utterance) => { said.push(u.text); voices.push((u.voice as { name: string } | null)?.name ?? null); queue.push(u); if (queue.length === 1) next() }, cancel: () => { queue = []; clearTimeout(timer) }, resume() {}, pause() {}, addEventListener() {} }
  Object.assign(window, { SpeechSynthesisUtterance: Utterance, __said: said, __voices: voices })
  Object.defineProperty(window, 'speechSynthesis', { value: synth, configurable: true })
})
/** The voice named for every phrase, null when the choice is left to the phone. */
export const namedVoices = (page: Page) => page.evaluate(() => (window as unknown as { __voices: (string | null)[] }).__voices)
export const said = (page: Page) => page.evaluate(() => (window as unknown as { __said: string[] }).__said)

const fixes = new Map(library.grammar.flatMap((t) => t.exercises.map((e) => [e.type === 'fix' ? e.wrong : e.prompt.replaceAll(GAP, BLANK), e] as const)))
const clozes = new Map(library.words.flatMap((w) => { const c = makeCloze(w); return c ? [[c.sentence, c.answer] as const] : [] }))

/** The right answers for the question on the screen: texts to type or the option to press. */
async function answers(page: Page): Promise<{ type?: string[]; pick?: string }> {
  const body = page.locator('.study-body')
  const ask = await body.locator('.ask').innerText()
  const listen = await body.locator('.listen').count()
  if (listen) return { type: [(await said(page)).at(-1)!] }
  const sentence = (await body.locator('.sentence').count()) ? await body.locator('.sentence').innerText() : null
  const options = await body.locator('.options').count()
  if (sentence !== null) {
    const e = fixes.get(sentence)
    // One sentence can be both a gap to type and a grammar choice.
    if (e && (e.type === 'fix' || options)) return e.type === 'fix' ? { type: [rightSentence(e)] } : { pick: e.options[e.answer]! }
    const c = clozes.get(sentence)
    if (c) return { type: [c] }
    const ex = library.words.flatMap((w) => w.examples).find((x) => x.ru === sentence)
    if (ex) return { type: library.words.flatMap((w) => w.examples).filter((x) => x.ru === sentence).map((x) => x.en) }
    throw new Error(`unknown sentence: ${sentence}`)
  }
  const lemma = await body.locator('.lemma').first().innerText()
  if (options) { const w = library.words.find((x) => x.lemma === lemma)!; return { pick: w.kind === 'contraction' ? w.full![0]! : w.meanings[0]!.ru } }
  const hint = await body.locator('.lemma + .muted').innerText()
  const words = library.words.filter((w) => (w.kind === 'contraction' ? w.full![0] === lemma : w.meanings[0]!.ru === lemma && w.meanings[0]!.hint === hint))
  if (!words.length) throw new Error(`unknown prompt: ${ask} ${lemma}`)
  return { type: words.map(rightTyped) }
}
export async function solve(page: Page, wrong = false) {
  const a = await answers(page)
  if (a.pick !== undefined) {
    const all = page.locator('.option')
    const texts = await all.locator('.grow').allInnerTexts()
    const i = texts.indexOf(a.pick)
    expect(i, a.pick).toBeGreaterThanOrEqual(0)
    await all.nth(wrong ? (i + 1) % texts.length : i).click()
    return
  }
  const field = page.locator('.answer')
  if (wrong) { await field.fill('xyz'); await field.press('Enter'); return }
  for (const t of a.type!) { await field.fill(t); await field.press('Enter'); if (!(await page.locator('.note').count())) return }
  throw new Error(`no answer fits: ${a.type}`)
}
