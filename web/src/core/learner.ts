import { fuzzOf, type Grade } from './fsrs'
import { KNOWN_STABILITY, grade, markKnown, type Card } from './memory'
import { isUsable, myWordId, type MyWord } from './mywords'
import { DEFAULT_SETTINGS, applySetting, type StudySettings } from './settings'
import { dayOf } from './day'
import { LEVELS, type Ev, type Level } from './types'

export const XP = { correct: 2, newItem: 5, story: 20, unit: 50, perfect: 20, checkpoint: 200, chest: 30 } as const
export const TO_LEARN = 2
export const PASS_MARK = 0.8

export interface DayStats { xp: number; correct: number; answers: number; goal: number }
export interface ItemDay { day: number; correct: number; answers: number; lastCorrect: boolean }
export interface TopicProgress { correct: Set<number>; answers: number; lastDay: number; correctToday: Set<number> }
export interface StoryRecord { reads: number; bestCorrect: number; total: number; firstDay: number }
export interface Placement { skipped: boolean; scores: Record<string, number>; knownCount: number }

type Obj = Record<string, unknown>
const str = (x: unknown): x is string => typeof x === 'string'
const int = (x: unknown): x is number => Number.isInteger(x)
const num = (x: unknown): x is number => typeof x === 'number' && Number.isFinite(x)
const bool = (x: unknown): x is boolean => typeof x === 'boolean'

/**
 * Everything derived from the event log, as WordwalkKit/Learning/LearnerState.swift derives it.
 * Unknown events and unreadable payloads are ignored (and stay in the log).
 */
export class Learner {
  cards = new Map<string, Card>()
  days = new Map<number, DayStats>()
  itemDays = new Map<string, ItemDay>()
  grammar = new Map<string, TopicProgress>()
  stories = new Map<string, StoryRecord>()
  achievements = new Map<string, number>()
  completedUnits = new Set<string>()
  perfectUnits = new Set<string>()
  bestUnitScore = new Map<string, number>()
  passedCheckpoints = new Set<Level>()
  bestCheckpointScore = new Map<Level, number>()
  /** In the order they were opened: the first four unlock the other accent colours. */
  openedChests: string[] = []
  totalReviews = 0
  placement: Placement | null = null
  settings: StudySettings = DEFAULT_SETTINGS
  private words = new Map<string, MyWord>()
  private asked = new Set<string>()

  constructor(events: readonly Ev[] = []) { for (const e of events) this.apply(e) }

  apply(e: Ev): void {
    const p = (e.payload ?? {}) as Obj
    const day = dayOf(e.ts, e.tz)
    switch (e.type) {
      case 'settings.changed': this.settings = applySetting(this.settings, p); return
      case 'review.graded': {
        if (!str(p.item) || !int(p.grade) || p.grade < 1 || p.grade > 4 || !str(p.exercise)) return
        const old = this.cards.get(p.item)
        const card = grade(old, p.grade as Grade, day, fuzzOf(e.uuid))
        this.cards.set(p.item, card)
        this.review(p.item, p.grade !== 1, day, old?.firstDay == null ? day : card.firstDay)
        return
      }
      case 'item.known': {
        if (!str(p.item) || (p.source !== 'button' && p.source !== 'placement')) return
        const fuzz = fuzzOf(e.uuid)
        // Placement marks hundreds of words at once: their first reviews are spread over 10–30 days (D-019).
        this.cards.set(p.item, markKnown(this.cards.get(p.item), p.source === 'placement' ? KNOWN_STABILITY * (1 + 2 * fuzz) : KNOWN_STABILITY, day, fuzz))
        return
      }
      case 'grammar.answered': if (str(p.topic) && int(p.exercise) && bool(p.correct)) this.practice(p.topic, p.exercise, p.correct, day); return
      case 'unit.tested': {
        if (!str(p.unit) || !num(p.score) || !bool(p.passed) || !bool(p.perfect)) return
        this.bestUnitScore.set(p.unit, Math.max(this.bestUnitScore.get(p.unit) ?? 0, p.score))
        let xp = 0
        if (p.passed && !this.completedUnits.has(p.unit)) { this.completedUnits.add(p.unit); xp += XP.unit }
        if (p.passed && p.perfect && !this.perfectUnits.has(p.unit)) { this.perfectUnits.add(p.unit); xp += XP.perfect }
        this.bonus(xp, day)
        return
      }
      case 'checkpoint.tested': {
        const level = p.level as Level
        if (!LEVELS.includes(level) || !num(p.score) || !bool(p.passed)) return
        this.bestCheckpointScore.set(level, Math.max(this.bestCheckpointScore.get(level) ?? 0, p.score))
        if (p.passed && !this.passedCheckpoints.has(level)) { this.passedCheckpoints.add(level); this.bonus(XP.checkpoint, day) }
        return
      }
      case 'chest.opened': if (str(p.chest) && !this.openedChests.includes(p.chest)) { this.openedChests.push(p.chest); this.bonus(XP.chest, day) } return
      case 'story.read': {
        if (!str(p.story) || !int(p.correct) || !int(p.total)) return
        const old = this.stories.get(p.story)
        if (!old) this.bonus(XP.story, day)
        this.stories.set(p.story, { reads: (old?.reads ?? 0) + 1, bestCorrect: Math.max(old?.bestCorrect ?? 0, p.correct), total: p.total, firstDay: old?.firstDay ?? day })
        return
      }
      case 'item.queued': if (str(p.item)) this.asked.add(p.item); return
      case 'myword.added': {
        if (!str(p.id) || !str(p.en) || !str(p.ru) || !isUsable(p.en, p.ru) || p.id !== myWordId(p.en)) return
        if (p.example != null && !str(p.example)) return
        this.words.set(p.id, { id: p.id, en: p.en, ru: p.ru, ...(p.example ? { example: p.example as string } : {}) })
        return
      }
      case 'myword.removed': if (str(p.id)) this.words.delete(p.id); return
      case 'achievement.unlocked': if (str(p.achievement)) this.achievements.set(p.achievement, Math.min(this.achievements.get(p.achievement) ?? day, day)); return
      case 'placement.completed': if (bool(p.skipped) && int(p.knownCount) && p.scores && typeof p.scores === 'object') this.placement = p as unknown as Placement; return
    }
  }

  private stats(day: number): DayStats {
    const s = this.days.get(day) ?? { xp: 0, correct: 0, answers: 0, goal: 50 }
    s.goal = this.settings.dailyGoalXP
    this.days.set(day, s)
    return s
  }
  private bonus(xp: number, day: number) { if (xp > 0) this.stats(day).xp += xp }
  private review(item: string, correct: boolean, day: number, firstDay: number | null) {
    const s = this.stats(day)
    s.answers++
    this.totalReviews++
    const old = this.itemDays.get(item)
    const d = old?.day === day ? old : { day, correct: 0, answers: 0, lastCorrect: false }
    d.answers++
    d.lastCorrect = correct
    if (correct) {
      d.correct++
      s.correct++
      s.xp += XP.correct + (firstDay === day && d.correct === TO_LEARN ? XP.newItem : 0)
    }
    this.itemDays.set(item, d)
  }
  /** XP once per exercise per study day, so repeating one practice cannot farm it (D-031). */
  private practice(topic: string, exercise: number, correct: boolean, day: number) {
    const s = this.stats(day)
    s.answers++
    const g = this.grammar.get(topic) ?? { correct: new Set<number>(), answers: 0, lastDay: -Infinity, correctToday: new Set<number>() }
    if (g.lastDay !== day) g.correctToday = new Set()
    g.answers++
    g.lastDay = day
    if (correct) {
      s.correct++
      g.correct.add(exercise)
      if (!g.correctToday.has(exercise)) { g.correctToday.add(exercise); s.xp += XP.correct }
    }
    this.grammar.set(topic, g)
  }

  /* ---- Questions ---- */

  get myWords(): MyWord[] { return [...this.words.values()] }
  /** "Add to reviews", oldest first; introduced items drop out. */
  get queued(): string[] { return [...this.asked].filter((id) => !this.cards.has(id)) }
  isQueued(id: string) { return this.asked.has(id) && !this.cards.has(id) }
  xp(day: number) { return this.days.get(day)?.xp ?? 0 }
  get totalXP() { let n = 0; for (const d of this.days.values()) n += d.xp; return n }
  goalMet(day: number) { const d = this.days.get(day); return !!d && d.xp >= d.goal }
  streak(today: number) {
    let day = this.goalMet(today) ? today : today - 1
    let n = 0
    while (this.goalMet(day)) { n++; day-- }
    return n
  }
  get bestStreak() {
    let best = 0, run = 0, prev = NaN
    for (const day of [...this.days.keys()].filter((d) => this.goalMet(d)).sort((a, b) => a - b)) {
      run = prev === day - 1 ? run + 1 : 1
      best = Math.max(best, run)
      prev = day
    }
    return best
  }
  streakLost(today: number) { return !this.goalMet(today - 1) && this.goalMet(today - 2) }
  accuracy(count: number, today: number): number | null {
    let correct = 0, answers = 0
    for (let d = today - count + 1; d <= today; d++) { correct += this.days.get(d)?.correct ?? 0; answers += this.days.get(d)?.answers ?? 0 }
    return answers ? correct / answers : null
  }
  introduced(day: number) { let n = 0; for (const c of this.cards.values()) if (c.firstDay === day) n++; return n }
  itemDay(id: string, today: number) { const d = this.itemDays.get(id); return d?.day === today ? d : undefined }
  learnedToday(id: string, today: number) { const d = this.itemDay(id, today); return !!d && d.correct >= TO_LEARN && d.lastCorrect }
}

/** Level n starts at 25·(n−1)² XP. */
export function playerLevel(totalXP: number) {
  const start = (n: number) => 25 * Math.max(0, n - 1) ** 2
  let level = Math.floor(Math.sqrt(Math.max(0, totalXP) / 25)) + 1
  while (level > 1 && start(level) > totalXP) level--
  while (start(level + 1) <= totalXP) level++
  const into = Math.max(0, totalXP) - start(level)
  const size = start(level + 1) - start(level)
  return { level, into, size, fraction: into / Math.max(size, 1) }
}
