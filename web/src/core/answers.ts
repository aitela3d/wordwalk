import type { Contraction, Library } from './library'
import type { Word } from './types'

export type Diff = { kind: 'same' | 'extra' | 'missing'; text: string }[]
export type Verdict =
  | { kind: 'correct' }
  /** An informal reduction for its full form ("wanna"): right, with a note about the written form. */
  | { kind: 'informal'; written: string }
  | { kind: 'synonym'; target: string }
  | { kind: 'layout' }
  | { kind: 'wrong'; expected: string; diff: Diff }

/** Only letters decide (SPEC §7.3): case, spaces, curly apostrophes and punctuation do not. */
export function normalize(text: string): string {
  return text.toLowerCase().replace(/[’‘`]/gu, "'").replace(/[^\p{L}\p{M}\p{Nd}'-]/gu, ' ')
    .split(' ').map((w) => w.replace(/^['-]+|['-]+$/g, '')).filter(Boolean).join(' ')
}
type Table = Map<string, string[]>
/** All readings of a text after replacing contractions by their full forms. */
function readings(text: string, tables: readonly Table[]): Set<string> {
  let out: string[][] = [[]]
  for (const word of text.split(' ').filter(Boolean)) {
    const options = tables.map((t) => t.get(word)).find((x) => x) ?? [word]
    out = out.flatMap((p) => options.map((o) => [...p, o])).slice(0, 32)
  }
  return new Set(out.map((x) => x.join(' ')))
}
const meet = (a: Set<string>, b: Set<string>) => { for (const x of a) if (b.has(x)) return true; return false }

export class AnswerChecker {
  private standard: Table = new Map()
  private informal: Table = new Map()
  constructor(contractions: readonly Contraction[] = []) {
    for (const c of contractions) if (c.standard) this.standard.set(normalize(c.short), c.full.map(normalize))
    // "dunno" → "don't know" also means "do not know".
    for (const c of contractions) if (!c.standard) this.informal.set(normalize(c.short), [...new Set(c.full.map(normalize).flatMap((f) => [f, ...[...readings(f, [this.standard])].sort()]))])
  }
  /** The first accepted answer is the main one. */
  check(answer: string, accepted: readonly string[], synonyms: readonly string[] = []): Verdict {
    if (/[\u0400-\u04FF]/.test(answer)) return { kind: 'layout' }
    const typed = normalize(answer)
    const pairs = accepted.map((a) => ({ shown: a, text: normalize(a) })).filter((p) => p.text)
    if (!pairs.length) return { kind: 'wrong', expected: '', diff: [] }
    const target = new Set(pairs.flatMap((p) => [...readings(p.text, [this.standard])]))
    if (meet(readings(typed, [this.standard]), target)) return { kind: 'correct' }
    if (this.informal.size && meet(readings(typed, [this.standard, this.informal]), target)) return { kind: 'informal', written: accepted[0]! }
    if (!target.has(typed) && synonyms.some((s) => normalize(s) === typed)) return { kind: 'synonym', target: accepted[0]! }
    let best = pairs[0]!, least = Infinity
    for (const p of pairs) { const d = distance(typed, p.text); if (d < least) { least = d; best = p } }
    return { kind: 'wrong', expected: best.shown, diff: diff(typed, best.text) }
  }
}

function distance(x: string, y: string): number {
  const a = [...x], b = [...y]
  let prev = Array.from({ length: b.length + 1 }, (_, i) => i)
  for (let i = 1; i <= a.length; i++) {
    const cur = [i]
    for (let j = 1; j <= b.length; j++) cur[j] = Math.min(prev[j]! + 1, cur[j - 1]! + 1, prev[j - 1]! + (a[i - 1] === b[j - 1] ? 0 : 1))
    prev = cur
  }
  return prev[b.length]!
}
/** Letter by letter: what is the same, what was typed in excess and what is missing. */
export function diff(typed: string, expected: string): Diff {
  const a = [...typed], b = [...expected]
  const lcs = Array.from({ length: a.length + 1 }, () => new Array<number>(b.length + 1).fill(0))
  for (let i = a.length - 1; i >= 0; i--) for (let j = b.length - 1; j >= 0; j--) lcs[i]![j] = a[i] === b[j] ? lcs[i + 1]![j + 1]! + 1 : Math.max(lcs[i + 1]![j]!, lcs[i]![j + 1]!)
  const out: Diff = []
  const push = (kind: Diff[number]['kind'], text: string) => { const last = out.at(-1); if (last?.kind === kind) last.text += text; else out.push({ kind, text }) }
  let i = 0, j = 0
  while (i < a.length || j < b.length) {
    if (i < a.length && j < b.length && a[i] === b[j]) { push('same', a[i]!); i++; j++ }
    else if (j < b.length && (i === a.length || lcs[i]![j + 1]! >= lcs[i + 1]![j]!)) push('missing', b[j++]!)
    else push('extra', a[i++]!)
  }
  return out
}

/* ---- Cloze ---- */

export const BLANK = '_____'
export interface Cloze { sentence: string; answer: string; translation: string }
const isWordChar = (c: string) => c === "'" || /[\p{L}\p{M}]/u.test(c)
const fold = (c: string) => { if (c === '’' || c === '‘') return "'"; const l = c.toLowerCase(); return [...l].length === 1 ? l : c }
/** The first example with a form of the item as whole words; the earliest place wins, then the longest form. */
export function makeCloze(w: Word): Cloze | null {
  const forms = w.forms.map((f) => [...f.toLowerCase()]).filter((f) => f.length)
  for (const ex of w.examples) {
    const text = [...ex.en]
    const low = text.map(fold)
    let best: { start: number; length: number } | null = null
    for (const f of forms) {
      const start = find(f, low)
      if (start < 0 || (best && (best.start < start || (best.start === start && best.length >= f.length)))) continue
      best = { start, length: f.length }
    }
    if (best) {
      const end = best.start + best.length
      return { sentence: text.slice(0, best.start).join('') + BLANK + text.slice(end).join(''), answer: text.slice(best.start, end).join(''), translation: ex.ru }
    }
  }
  return null
}
function find(form: string[], text: string[]): number {
  for (let s = 0; s + form.length <= text.length; s++) {
    if (form.some((c, i) => text[s + i] !== c)) continue
    if (!isWordChar(text[s - 1] ?? ' ') && !isWordChar(text[s + form.length] ?? ' ')) return s
  }
  return -1
}

/* ---- Choices: the same seed always gives the same options ---- */

const M64 = (1n << 64n) - 1n
const step = (s: bigint) => (s * 6_364_136_223_846_793_005n + 1_442_695_040_888_963_407n) & M64
export function shuffled<T>(items: readonly T[], seed: number): T[] {
  let state = step(BigInt.asUintN(64, BigInt(seed)))
  const out = [...items]
  for (let i = out.length - 1; i > 0; i--) {
    state = step(state)
    const j = Number((state >> 33n) % BigInt(i + 1))
    ;[out[i], out[j]] = [out[j]!, out[i]!]
  }
  return out
}
const ruWords = (s: string) => s.toLowerCase().split(/[^\p{L}\p{M}]+/u).filter((w) => [...w.normalize('NFC')].length > 2)
export interface Choice { options: string[]; correct: number }

/** The right meaning and three from nearby words with a shared part of speech and a different meaning. */
export function meaningChoice(w: Word, lib: Library, seed: number): Choice {
  if (w.kind === 'contraction') return fullForms(w, lib, seed)
  const right = w.meanings[0]?.ru
  if (right === undefined) return { options: [], correct: 0 }
  const used = new Set(ruWords(right))
  const near = (x: Word) => Math.abs(x.rank - w.rank)
  const pool = lib.words.filter((x) => x.id !== w.id && x.kind !== 'contraction' && (x.kind === 'phrase') === (w.kind === 'phrase')).sort((a, b) => near(a) - near(b) || a.rank - b.rank)
  const picked: string[] = []
  for (const samePos of [true, false]) {
    let skip = Math.abs(seed) % 7
    for (const other of pool) {
      const meaning = other.meanings[0]?.ru
      if (picked.length >= 3) break
      if (meaning === undefined || (samePos && !other.pos.some((p) => w.pos.includes(p)))) continue
      const words = ruWords(meaning)
      if (words.some((x) => used.has(x)) || picked.includes(meaning)) continue
      if (skip > 0) { skip--; continue }
      picked.push(meaning)
      for (const x of words) used.add(x)
    }
  }
  return arrange(picked, right, seed)
}
function fullForms(w: Word, lib: Library, seed: number): Choice {
  const right = w.full?.[0]
  if (right === undefined) return { options: [], correct: 0 }
  const used = new Set(w.full!.map((f) => f.toLowerCase()))
  const near = (x: Word) => Math.abs(x.rank - w.rank)
  const candidates: string[] = []
  for (const x of lib.words.filter((x) => x.kind === 'contraction' && x.id !== w.id).sort((a, b) => near(a) - near(b) || (a.id < b.id ? -1 : 1))) {
    const full = x.full?.[0]
    if (full !== undefined && !used.has(full.toLowerCase()) && !candidates.includes(full)) candidates.push(full)
  }
  const offset = candidates.length > 3 ? Math.abs(seed) % Math.min(5, candidates.length - 2) : 0
  return arrange(candidates.slice(offset, offset + 3), right, seed)
}
function arrange(picked: string[], right: string, seed: number): Choice {
  const options = shuffled([...picked, right], seed)
  return { options, correct: options.indexOf(right) }
}

/* ---- Words that sound the same: in dictation the learner is asked again ---- */

const HOMOPHONES = "know no|knew new|right write|there their they're|to too two|for four|hear here|buy by bye|son sun|week weak|one won|sea see|meet meat|road rode|whole hole|piece peace|eight ate|hour our|its it's|your you're|whose who's|wait weight|wear where|weather whether|break brake|mail male|plain plane|sale sail|tail tale|flour flower|pair pear|fair fare|steal steel|board bored|blue blew|through threw|way weigh|role roll|site sight cite|principal principle|band banned|allowed aloud|cell sell|red read|passed past|higher hire|die dye|not knot|night knight|dear deer|seen scene".split('|').map((g) => g.split(' '))
export const HOMOPHONE_GROUPS = HOMOPHONES
export function areHomophones(a: string, b: string): boolean {
  const x = a.toLowerCase(), y = b.toLowerCase()
  return x !== y && HOMOPHONES.some((g) => g.includes(x) && g.includes(y))
}

/** Accepted typed answers for "Russian → English": the word, its variants, and "to …" for verbs. */
export function typedAnswers(w: Word): string[] {
  const all = [w.lemma, ...(w.accepted ?? [])]
  return w.pos.includes('verb') ? [...all, ...all.map((x) => `to ${x}`)] : all
}
