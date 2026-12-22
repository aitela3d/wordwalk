import { makeCloze } from './answers'
import { inList, type Library, type WordList } from './library'
import { TO_LEARN, type Learner } from './learner'
import { LEARNED_STABILITY, dueDay, isWeak } from './memory'
import type { Word } from './types'

/** Stored in `review.graded` events: never change these names. */
export type ExerciseKind = 'intro' | 'chooseMeaning' | 'typeEnglish' | 'listenType' | 'cloze'
export type Mode = { kind: 'walk' } | { kind: 'reviews' } | { kind: 'weak' } | { kind: 'learn'; list: WordList | null }
/** A due review; a new item; or a new item started earlier today. */
export type Planned = { id: string; stage: 'review' | 'fresh' } | { id: string; stage: 'continuing'; correct: number; lastCorrect: boolean }

const WEAK_SIZE = 20
const LEARN_MIN = 5
const GAP = 3

/** The items of a session, as WordwalkKit/Learning/Session.swift chooses them. */
export function plan(mode: Mode, lib: Library, state: Learner, today: number): Planned[] {
  const { desiredRetention, newItemsPerDay } = state.settings
  if (mode.kind === 'weak') {
    return [...state.cards].filter(([id, c]) => lib.word(id) && c.reps > 0 && c.firstDay !== today)
      .sort(([a, x], [b, y]) => Number(isWeak(y)) - Number(isWeak(x)) || x.stability - y.stability || (a < b ? -1 : 1))
      .filter(([, c]) => isWeak(c) || c.lapses > 0 || c.stability < LEARNED_STABILITY).slice(0, WEAK_SIZE).map(([id]) => ({ id, stage: 'review' }))
  }
  const due: { id: string; due: number; stability: number; rank: number }[] = []
  const going: { item: Planned; rank: number }[] = []
  for (const [id, c] of state.cards) {
    const w = lib.word(id)
    if (!w) continue
    if (c.firstDay === today) {
      if (!state.learnedToday(id, today)) {
        const d = state.itemDay(id, today)
        going.push({ item: { id, stage: 'continuing', correct: d?.correct ?? 0, lastCorrect: d?.lastCorrect ?? false }, rank: w.rank })
      }
      continue
    }
    const day = dueDay(c, desiredRetention)
    if (day <= today) due.push({ id, due: day, stability: c.stability, rank: w.rank })
  }
  due.sort((a, b) => a.due - b.due || a.stability - b.stability || a.rank - b.rank || (a.id < b.id ? -1 : 1))
  going.sort((a, b) => a.rank - b.rank || (a.item.id < b.item.id ? -1 : 1))
  const reviews = due.map<Planned>(({ id }) => ({ id, stage: 'review' }))
  const continuing = going.map((x) => x.item)
  const quota = Math.max(0, newItemsPerDay - state.introduced(today))
  switch (mode.kind) {
    case 'walk': return [...reviews, ...continuing, ...fresh(lib, state, quota, null)]
    case 'reviews': return [...reviews, ...continuing]
    case 'learn': return [...continuing, ...fresh(lib, state, Math.max(quota, LEARN_MIN), mode.list)]
  }
}
/** Words asked for in a text, then the learner's own words, then the shared queue. */
function fresh(lib: Library, state: Learner, count: number, list: WordList | null): Planned[] {
  const ids = new Set<string>()
  const take = (all: Iterable<string>) => { for (const id of all) { if (ids.size >= count) return; if (!state.cards.has(id) && lib.word(id)) ids.add(id) } }
  if (!list) { take(state.queued); take(state.myWords.map((w) => w.id)) }
  if (ids.size < count) for (const w of lib.words) { if (ids.size >= count) break; if (!state.cards.has(w.id) && (!list || inList(list, w))) ids.add(w.id) }
  return [...ids].map((id) => ({ id, stage: 'fresh' }))
}

export interface Step { n: number; id: string; kind: ExerciseKind; isNew: boolean }
interface Going { isNew: boolean; correct: number; lastCorrect: boolean; answers: number; done: boolean }

/** The order of exercises with relearning inside the session (SPEC §7.1, §7.4). */
export class SessionEngine {
  queue: Step[] = []
  readonly itemCount: number
  doneCount = 0
  correctCount = 0
  answerCount = 0
  newLearned: string[] = []
  private going = new Map<string, Going>()
  private reps = new Map<string, number>()
  private n = 0

  constructor(items: readonly Planned[], private lib: Library, state: Learner) {
    this.itemCount = items.length
    for (const i of items) this.reps.set(i.id, state.cards.get(i.id)?.reps ?? 0)
    for (const i of items) {
      this.going.set(i.id, { isNew: i.stage !== 'review', correct: i.stage === 'continuing' ? i.correct : 0, lastCorrect: i.stage === 'continuing' && i.lastCorrect, answers: 0, done: false })
      if (i.stage === 'review') this.queue.push(this.step(i.id, this.reviewKind(i.id), false))
      else if (i.stage === 'continuing') this.queue.push(this.step(i.id, 'typeEnglish', true))
      else this.queue.push(this.step(i.id, 'intro', true), this.step(i.id, 'chooseMeaning', true))
    }
  }
  private step(id: string, kind: ExerciseKind, isNew: boolean): Step { return { n: this.n++, id, kind, isNew } }
  get current(): Step | undefined { return this.queue[0] }
  get finished() { return !this.queue.length }
  get fraction() { return this.itemCount ? this.doneCount / this.itemCount : 1 }

  introSeen() { if (this.current?.kind === 'intro') this.queue.shift() }
  /** "I know this": the item leaves the session. */
  markKnown() {
    const id = this.current?.id
    if (id === undefined) return
    this.queue = this.queue.filter((s) => s.id !== id)
    this.finish(id)
  }
  answer(correct: boolean) {
    const s = this.current
    const g = s && this.going.get(s.id)
    if (!s || !g || s.kind === 'intro') return
    this.queue.shift()
    g.answers++
    g.lastCorrect = correct
    this.answerCount++
    if (correct) { g.correct++; this.correctCount++ }
    const again = (kind: ExerciseKind) => this.queue.splice(Math.min(GAP, this.queue.length), 0, this.step(s.id, kind, g.isNew))
    if (!g.isNew) { if (correct) this.finish(s.id); else again('typeEnglish') }
    else if (correct && g.correct >= TO_LEARN) { this.newLearned.push(s.id); this.finish(s.id) }
    else again(correct ? this.pick(s.id, ['typeEnglish', 'cloze', 'listenType'], g.answers) : 'typeEnglish')
  }
  private finish(id: string) { const g = this.going.get(id); if (g && !g.done) { g.done = true; this.doneCount++ } }
  /** Reviews rotate between typing, cloze and dictation; typing is the main exercise. */
  private reviewKind(id: string) { return this.pick(id, ['typeEnglish', 'cloze', 'typeEnglish', 'listenType'], this.reps.get(id) ?? 0) }
  private pick(id: string, kinds: ExerciseKind[], shift: number): ExerciseKind {
    const w = this.lib.word(id)
    if (!w) return 'typeEnglish'
    const kind = kinds[(w.rank + shift) % kinds.length]!
    return kind === 'cloze' && !makeCloze(w) ? 'typeEnglish' : kind
  }
}
export type { Word }
