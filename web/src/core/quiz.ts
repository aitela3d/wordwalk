import { makeCloze, shuffled, type Cloze } from './answers'
import type { Library } from './library'
import type { PathPlan, Unit } from './path'
import type { Level, Pair, Topic, Word } from './types'

export interface Tiles { id: string; en: string; ru: string; tiles: string[] }
export type Question =
  | { kind: 'type'; id: string } | { kind: 'cloze'; id: string; cloze: Cloze } | { kind: 'tiles'; tiles: Tiles }
  | { kind: 'grammar'; topic: string; exercise: number }
  /** A warm-up that is not scored. */
  | { kind: 'pairs'; ids: string[] }
interface Mix { type: number; cloze: number; tiles: number; choose: number; fix: number }
export const UNIT_MIX: Mix = { type: 4, cloze: 2, tiles: 2, choose: 3, fix: 1 }
export const CHECKPOINT_MIX: Mix = { type: 10, cloze: 5, tiles: 5, choose: 7, fix: 3 }
export const total = (m: Mix) => m.type + m.cloze + m.tiles + m.choose + m.fix

const mix = <T>(list: readonly T[]): T[] => {
  const out = [...list]
  for (let i = out.length - 1; i > 0; i--) { const j = Math.floor(Math.random() * (i + 1)); [out[i], out[j]] = [out[j]!, out[i]!] }
  return out
}
/** The words of a sentence (3 to 10) and up to two others, shuffled. */
export function makeTiles(id: string, ex: Pair, others: readonly string[], seed: number): Tiles | null {
  const words = ex.en.split(' ').map((w) => w.replace(/^[.,!?;:"()…]+|[.,!?;:"()…]+$/g, '')).filter(Boolean)
  if (words.length < 3 || words.length > 10) return null
  const present = new Set(words.map((w) => w.toLowerCase()))
  const extra = [...new Set(others.filter((w) => !present.has(w.toLowerCase())))].slice(0, 2)
  return { id, en: ex.en, ru: ex.ru, tiles: shuffled([...words, ...extra], seed) }
}
function build(items: Word[], topics: Topic[], m: Mix, level: Level): Question[] {
  const pool = mix(items)
  const used = new Set<string>()
  const out: Question[] = []
  const take = (count: number, make: (w: Word) => Question | null) => {
    let n = 0
    for (const w of pool) {
      if (n >= count) return
      const q = used.has(w.id) ? null : make(w)
      if (q) { used.add(w.id); out.push(q); n++ }
    }
  }
  take(m.type, (w) => (w.kind !== 'contraction' && w.meanings.length ? { kind: 'type', id: w.id } : null))
  take(m.cloze, (w) => { const cloze = makeCloze(w); return cloze && { kind: 'cloze', id: w.id, cloze } })
  // Two extra tiles from A2 on.
  const others = level > 'A1' ? pool.filter((w) => !w.lemma.includes(' ') && w.kind !== 'contraction').map((w) => w.lemma) : []
  take(m.tiles, (w) => {
    for (const [i, ex] of w.examples.entries()) { const tiles = makeTiles(w.id, ex, mix(others.filter((x) => x !== w.lemma)), w.rank + i); if (tiles) return { kind: 'tiles', tiles } }
    return null
  })
  const grammar = (type: 'choose' | 'fix', n: number) => mix(topics.flatMap((t) => t.exercises.flatMap((e, exercise): Question[] => (e.type === type ? [{ kind: 'grammar', topic: t.id, exercise }] : [])))).slice(0, n)
  return mix([...out, ...grammar('choose', m.choose), ...grammar('fix', m.fix)])
}
const wordsOf = (ids: readonly string[], lib: Library) => ids.flatMap((id) => lib.word(id) ?? [])
export function unitReview(u: Unit, lib: Library): Question[] {
  const items = wordsOf(u.items, lib)
  const questions = build(items, lib.topic(u.topic) ? [lib.topic(u.topic)!] : [], UNIT_MIX, u.level)
  const meanings = new Set<string>()
  const ids = mix(items).filter((w) => { const m = w.kind === 'contraction' ? undefined : w.meanings[0]?.ru.toLowerCase(); if (m === undefined || meanings.has(m)) return false; meanings.add(m); return true }).slice(0, 5).map((w) => w.id)
  return ids.length === 5 ? [{ kind: 'pairs', ids }, ...questions] : questions
}
export function checkpoint(level: Level, path: PathPlan, lib: Library): Question[] {
  const units = path.at(level)
  return build(wordsOf(units.flatMap((u) => u.items), lib), units.flatMap((u) => lib.topic(u.topic) ?? []), CHECKPOINT_MIX, level)
}

/** Every exercise of a topic once, then each mistake once more. */
export class GrammarPractice {
  queue: number[]
  position = 0
  firstTry = 0
  answered = 0
  private missed = new Set<number>()
  constructor(readonly topic: Topic) { this.queue = mix(topic.exercises.map((_, i) => i)) }
  get current(): number | undefined { return this.queue[this.position] }
  answer(correct: boolean) {
    const i = this.current
    if (i === undefined || this.missed.has(i)) return
    this.answered++
    if (correct) this.firstTry++
    else { this.missed.add(i); this.queue.push(i) }
  }
  next() { if (this.current !== undefined) this.position++ }
}
