import { PASS_MARK, XP, type Learner, type TopicProgress } from './learner'
import type { Library } from './library'
import { isLearned } from './memory'
import { LEVELS, levelOf, type Level, type Topic } from './types'

export { PASS_MARK, XP }
export interface Unit { id: string; number: number; level: Level; topic: string; items: string[] }
const UNITS_PER_CHEST = 3
const MOSTLY_KNOWN = 0.85

/** One unit per grammar topic; each level's part of the queue is split evenly over its units (D-034). */
export class PathPlan {
  readonly units: Unit[] = []
  constructor(lib: Library) {
    for (const level of LEVELS) {
      const topics = lib.topicsAt(level)
      const items = lib.words.filter((w) => w.kind !== 'mine' && levelOf(w) === level)
      topics.forEach((t, i) => {
        const cut = (n: number) => Math.floor((items.length * n) / topics.length)
        this.units.push({ id: 'u.' + (t.id.startsWith('g.') ? t.id.slice(2) : t.id), number: this.units.length + 1, level, topic: t.id, items: items.slice(cut(i), cut(i + 1)).map((w) => w.id) })
      })
    }
  }
  unit(id: string) { return this.units.find((u) => u.id === id) }
  at(level: Level) { return this.units.filter((u) => u.level === level) }
  get levels(): Level[] { return LEVELS.filter((l) => this.units.some((u) => u.level === l)) }
}
export const chestAfter = (u: Unit) => (u.number % UNITS_PER_CHEST === 0 ? `chest.${u.id}` : null)
export const checkpointChest = (l: Level) => `chest.checkpoint.${l.toLowerCase()}`

/** The share of a topic's exercises answered right at least once. */
export const completion = (t: Topic, g: TopicProgress | undefined) => (t.exercises.length ? [...(g?.correct ?? [])].filter((i) => i >= 0 && i < t.exercises.length).length / t.exercises.length : 0)
export const topicDone = (t: Topic, g: TopicProgress | undefined) => completion(t, g) >= 0.8

export interface UnitState {
  status: 'locked' | 'open' | 'done'; introduced: number; total: number; grammar: number; grammarDone: boolean
  best: number | undefined; perfect: boolean; story: string | null; storyRead: boolean
  wordsDone: boolean; canReview: boolean; fraction: number
}
export type ChestState = 'locked' | 'ready' | 'opened'
export type PathStep = { kind: 'words' | 'grammar' | 'story' | 'review'; unit: Unit } | { kind: 'checkpoint'; level: Level }

/** Where the learner is on the Path (WordwalkKit/Learning/PathProgress.swift). */
export class PathProgress {
  readonly states = new Map<string, UnitState>()
  /** The place of the unit to continue; -1 when everything from the start point on is done. */
  readonly currentIndex: number
  constructor(readonly plan: PathPlan, lib: Library, private state: Learner) {
    const { units } = plan
    const known = units.map((u) => u.items.filter((id) => state.cards.has(id)).length)
    const learned = units.map((u) => u.items.filter((id) => isLearned(state.cards.get(id))).length)
    // Only learned or known words skip a unit: words just introduced in it do not.
    let start = 0
    while (start < units.length && units[start]!.items.length && learned[start]! / units[start]!.items.length >= MOSTLY_KNOWN) start++
    const passed = [...state.passedCheckpoints].sort().at(-1)
    if (passed) { const next = units.findIndex((u) => u.level > passed); start = Math.max(start, next < 0 ? units.length : next) }
    this.currentIndex = units.findIndex((u, i) => i >= start && !state.completedUnits.has(u.id))
    const open = this.currentIndex < 0 ? units.length - 1 : this.currentIndex
    units.forEach((u, i) => {
      const done = state.completedUnits.has(u.id)
      const topic = lib.topic(u.topic)
      const g = state.grammar.get(u.topic)
      const story = lib.storyOf(u.id)?.id ?? null
      const s: UnitState = {
        status: done ? 'done' : i <= open ? 'open' : 'locked', introduced: known[i]!, total: u.items.length,
        grammar: topic ? completion(topic, g) : 1, grammarDone: topic ? topicDone(topic, g) : true,
        best: state.bestUnitScore.get(u.id), perfect: state.perfectUnits.has(u.id), story, storyRead: !!story && state.stories.has(story),
        wordsDone: known[i]! >= u.items.length, canReview: false, fraction: 1,
      }
      s.canReview = s.status !== 'locked' && s.wordsDone && s.grammarDone
      if (!done) {
        const words = s.total ? s.introduced / s.total : 1
        s.fraction = story ? (words + s.grammar + (s.storyRead ? 1 : 0)) / 4 : (words + s.grammar) / 3
      }
      this.states.set(u.id, s)
    })
  }
  get current(): Unit | undefined { return this.plan.units[this.currentIndex] }
  get level(): Level | undefined { return this.current?.level ?? this.plan.levels.at(-1) }
  of(u: Unit) { return this.states.get(u.id)! }
  /** A checkpoint can be taken for the current level or any earlier one. */
  canCheckpoint(l: Level) { return this.level !== undefined && l <= this.level }
  passed(l: Level) { return this.state.passedCheckpoints.has(l) }
  best(l: Level) { return this.state.bestCheckpointScore.get(l) }
  chest(id: string): ChestState {
    if (this.state.openedChests.includes(id)) return 'opened'
    const level = this.plan.levels.find((l) => checkpointChest(l) === id)
    return (level ? this.passed(level) : this.state.completedUnits.has(id.slice('chest.'.length))) ? 'ready' : 'locked'
  }
  get readyChests(): string[] {
    return this.plan.levels.flatMap((l) => [...this.plan.at(l).flatMap((u) => chestAfter(u) ?? []), checkpointChest(l)]).filter((c) => this.chest(c) === 'ready')
  }
  /** "Continue path": the next step of the current unit, or the checkpoint at the end of a level. */
  get next(): PathStep | null {
    const unit = this.current
    if (!unit) { const level = this.plan.levels.findLast((l) => !this.passed(l)); return level ? { kind: 'checkpoint', level } : null }
    const prev = this.plan.units[this.currentIndex - 1]?.level
    if (prev && prev !== unit.level && !this.passed(prev) && this.plan.at(prev).every((u) => this.state.completedUnits.has(u.id))) return { kind: 'checkpoint', level: prev }
    const s = this.of(unit)
    return { unit, kind: !s.wordsDone ? 'words' : !s.grammarDone ? 'grammar' : s.story && !s.storyRead ? 'story' : 'review' }
  }
}
