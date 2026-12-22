import type { Learner } from './learner'
import type { Library } from './library'
import { isLearned } from './memory'
import type { ItemKind, Level } from './types'

type Goal = { top: number } | { all: ItemKind } | { streak: number } | { checkpoint: Level } | { reviews: number } | { stories: number } | { units: number } | { perfect: true } | { days: number }
export const GROUPS = ['words', 'collections', 'streak', 'checkpoints', 'reviews', 'reading', 'path'] as const
export interface Achievement { id: string; group: (typeof GROUPS)[number]; goal: Goal }
const list = (group: Achievement['group'], goals: Record<string, Goal>): Achievement[] => Object.entries(goals).map(([id, goal]) => ({ id, group, goal }))
/** The same ids and goals as WordwalkKit/Gamification/Achievements.swift. */
export const ACHIEVEMENTS: readonly Achievement[] = [
  ...list('words', { 'words.top100': { top: 100 }, 'words.top500': { top: 500 }, 'words.top1000': { top: 1000 }, 'words.top2000': { top: 2000 }, 'words.ngsl': { top: Infinity } }),
  ...list('collections', { 'spoken.all': { all: 'spoken' }, 'phrases.all': { all: 'phrase' }, 'contractions.all': { all: 'contraction' } }),
  ...list('streak', { 'streak.7': { streak: 7 }, 'streak.30': { streak: 30 }, 'streak.100': { streak: 100 }, 'streak.365': { streak: 365 } }),
  ...list('checkpoints', { 'checkpoint.a1': { checkpoint: 'A1' }, 'checkpoint.a2': { checkpoint: 'A2' }, 'checkpoint.b1': { checkpoint: 'B1' }, 'checkpoint.b2': { checkpoint: 'B2' } }),
  ...list('reviews', { 'reviews.100': { reviews: 100 }, 'reviews.1000': { reviews: 1000 }, 'reviews.10000': { reviews: 10000 } }),
  ...list('reading', { 'stories.1': { stories: 1 }, 'stories.10': { stories: 10 }, 'stories.50': { stories: 50 } }),
  ...list('path', { 'unit.first': { units: 1 }, 'unit.perfect': { perfect: true }, 'days.7': { days: 7 } }),
]
export interface Progress { current: number; target: number; met: boolean }

/** Counts that need the whole library are taken once. */
export function meter(state: Learner, lib: Library): (a: Achievement) => Progress {
  const ranks: number[] = []
  const learnedRanks: number[] = []
  const kinds = new Map<ItemKind, { learned: number; total: number }>()
  for (const w of lib.words) {
    const learned = isLearned(state.cards.get(w.id))
    const k = kinds.get(w.kind) ?? { learned: 0, total: 0 }
    k.total++
    if (learned) k.learned++
    kinds.set(w.kind, k)
    if (w.kind === 'word') { ranks.push(w.rank); if (learned) learnedRanks.push(w.rank) }
  }
  const best = state.bestStreak
  const measure = (g: Goal): [number, number] => {
    if ('top' in g) return [learnedRanks.filter((r) => r <= g.top).length, ranks.filter((r) => r <= g.top).length]
    if ('all' in g) return [kinds.get(g.all)?.learned ?? 0, kinds.get(g.all)?.total ?? 0]
    if ('streak' in g) return [best, g.streak]
    if ('checkpoint' in g) return [state.passedCheckpoints.has(g.checkpoint) ? 1 : 0, 1]
    if ('reviews' in g) return [state.totalReviews, g.reviews]
    if ('stories' in g) return [state.stories.size, g.stories]
    if ('units' in g) return [state.completedUnits.size, g.units]
    if ('perfect' in g) return [state.perfectUnits.size ? 1 : 0, 1]
    return [[...state.days.values()].filter((d) => d.xp > 0).length, g.days]
  }
  return (a) => { const [n, all] = measure(a.goal); const target = Math.max(all, 1); const current = Math.min(n, all); return { current, target, met: current >= target } }
}
/** Goals that are met but not recorded yet. */
export function newlyMet(state: Learner, lib: Library): Achievement[] {
  const open = ACHIEVEMENTS.filter((a) => !state.achievements.has(a.id))
  if (!open.length || !lib.words.some((w) => w.kind === 'word')) return []
  const m = meter(state, lib)
  return open.filter((a) => m(a).met)
}
