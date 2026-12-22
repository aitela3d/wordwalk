import { forgetStability, initialDifficulty, initialStability, nextDifficulty, recallStability, retrievability, scheduledDays, shortTermStability, type Grade } from './fsrs'

export const LEARNED_STABILITY = 21
const LEECH_LAPSES = 6
export const KNOWN_STABILITY = 10

/** The memory state of one item, derived from its events. */
export interface Card {
  stability: number; difficulty: number; lastDay: number
  /** Study day of the first graded answer; null when the item was only marked as known. */
  firstDay: number | null
  reps: number; lapses: number; lastGrade: Grade; fuzz: number; known: boolean
}
export const isLearned = (c: Card | undefined) => !!c && (c.stability >= LEARNED_STABILITY || c.known)
/** SPEC §7.1: 6 or more lapses make an item weak. */
export const isWeak = (c: Card | undefined) => !!c && c.lapses >= LEECH_LAPSES
/** An item last answered wrong stays due on that day. */
export const dueDay = (c: Card, retention: number) => (c.lastGrade === 1 ? c.lastDay : c.lastDay + scheduledDays(c.stability, retention, c.fuzz))

export function grade(c: Card | undefined, g: Grade, day: number, fuzz: number): Card {
  if (!c) return { stability: initialStability(g), difficulty: initialDifficulty(g), lastDay: day, firstDay: day, reps: 1, lapses: 0, lastGrade: g, fuzz, known: false }
  const next = { ...c }
  const elapsed = day - c.lastDay
  if (elapsed <= 0) next.stability = shortTermStability(c.stability, g)
  else {
    const r = retrievability(elapsed, c.stability)
    if (g === 1) { next.stability = forgetStability(c.stability, c.difficulty, r); next.lapses++ } else next.stability = recallStability(c.stability, c.difficulty, r, g)
  }
  if (g === 1) next.known = false
  next.difficulty = nextDifficulty(c.difficulty, g)
  next.lastDay = Math.max(c.lastDay, day)
  next.firstDay = c.firstDay ?? day
  next.reps++
  next.lastGrade = g
  next.fuzz = fuzz
  return next
}
export function markKnown(c: Card | undefined, stability: number, day: number, fuzz: number): Card {
  if (!c) return { stability, difficulty: initialDifficulty(3), lastDay: day, firstDay: null, reps: 0, lapses: 0, lastGrade: 3, fuzz, known: true }
  if (c.stability >= stability) return { ...c, known: true }
  return { ...c, known: true, stability, lastDay: Math.max(c.lastDay, day), lastGrade: 3, fuzz }
}
