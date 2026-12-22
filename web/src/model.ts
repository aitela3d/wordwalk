import { useSyncExternalStore } from 'react'
import itemsUrl from '../generated/items.json?url'
import grammarUrl from '../generated/grammar.json?url'
import storiesUrl from '../generated/stories.json?url'
import { newlyMet } from './core/achievements'
import { AnswerChecker } from './core/answers'
import { today } from './core/day'
import { XP, type Placement } from './core/learner'
import { Library } from './core/library'
import { myWordId, clean, isUsable } from './core/mywords'
import { PathPlan, PathProgress } from './core/path'
import { plan, type Mode, type Planned } from './core/session'
import type { StudySettings } from './core/settings'
import type { Level, Story, Topic, Word } from './core/types'
import { t } from './i18n'
import type { Moment } from './mascot'
import { ACCENTS, FREE_ACCENTS } from './prefs'
import { play } from './sound'
import { log } from './store'
import { toast } from './ui/kit'

/* ---- Content ---- */

const json = async <T>(url: string): Promise<T> => { const r = await fetch(url); if (!r.ok) throw new Error(`${r.status}`); return r.json() as Promise<T> }
let bundled = new Library([])
let path = new PathPlan(bundled)
let checker = new AnswerChecker()
export async function loadContent() {
  const [items, grammar, stories] = await Promise.all([json<Word[]>(itemsUrl), json<Topic[]>(grammarUrl), json<Story[]>(storiesUrl)])
  bundled = new Library(items, grammar, stories)
  path = new PathPlan(bundled)
  checker = new AnswerChecker(bundled.contractions)
}
let built: { key: string; library: Library } | null = null
/** All content together with the learner's own words. */
export function library(): Library {
  const mine = log.learner.myWords
  if (!mine.length) return bundled
  const key = JSON.stringify(mine)
  if (built?.key !== key) built = { key, library: bundled.adding(mine) }
  return built.library
}
export const pathPlan = () => path
/** Knows every contraction, so "He's tired" equals "He is tired". For a contraction item itself only the short form is right. */
export const checkerFor = (w?: Word) => (w?.kind === 'contraction' ? STRICT : checker)
const STRICT = new AnswerChecker()

let progress: { rev: number; value: PathProgress } | null = null
export function pathProgress(): PathProgress {
  if (progress?.rev !== log.rev) progress = { rev: log.rev, value: new PathProgress(path, library(), log.learner) }
  return progress.value
}
export const planOf = (mode: Mode): Planned[] => plan(mode, library(), log.learner, today())

/* ---- What the learner does ---- */

function record(type: string, payloads: readonly object[]) {
  log.add(type, payloads)
  unlock()
}
/** Awards whose goal is met now. They stay from then on. */
export function unlock() {
  const met = newlyMet(log.learner, library())
  if (!met.length) return
  log.add('achievement.unlocked', met.map((a) => ({ achievement: a.id })))
  toast(met.length === 1 ? t('notice.achievement', t(`achievement.${met[0]!.id}` as 'achievement.streak.7')) : t('notice.achievements', met.length), undefined, 4)
  celebrate('achievement')
}
export const recordReview = (r: { item: string; grade: number; exercise: string; ms: number }) => record('review.graded', [r])
export const recordKnown = (item: string) => record('item.known', [{ item, source: 'button' }])
export const recordGrammar = (a: { topic: string; exercise: number; correct: boolean }) => record('grammar.answered', [a])
export function recordUnit(r: { unit: string; score: number; passed: boolean; perfect: boolean }) { record('unit.tested', [r]); if (r.passed) { play('unit'); celebrate('unitDone') } }
export function recordCheckpoint(r: { level: Level; score: number; passed: boolean }) { record('checkpoint.tested', [r]); if (r.passed) { play('unit'); celebrate('checkpointDone') } }
export function finishPlacement(known: readonly string[], summary: Placement) {
  log.add('item.known', known.map((item) => ({ item, source: 'placement' })))
  record('placement.completed', [summary])
}
export const skipPlacement = () => record('placement.completed', [{ skipped: true, scores: {}, knownCount: 0 }])
export const unlockedAccents = () => ACCENTS.slice(0, FREE_ACCENTS + log.learner.openedChests.length)
export function openChest(chest: string) {
  if (pathProgress().chest(chest) !== 'ready') return
  const before = unlockedAccents().length
  record('chest.opened', [{ chest }])
  play('chest')
  celebrate('chest')
  const color = unlockedAccents()[before]
  toast(color ? t('notice.chestColor', XP.chest, t(`accent.${color}`)) : t('notice.chest', XP.chest), undefined, 5)
}
export function recordStory(s: Story, correct: number) {
  const first = !log.learner.stories.has(s.id)
  record('story.read', [{ story: s.id, correct, total: s.questions.length }])
  if (first) toast(t('notice.storyRead', XP.story))
}
export function queueItem(item: string) { if (!log.learner.cards.has(item) && !log.learner.isQueued(item)) record('item.queued', [{ item }]) }
export function addMyWord(en: string, ru: string, example: string): string | null {
  if (!isUsable(en, ru)) return null
  const word = { en: clean(en), ru: clean(ru) }
  const id = myWordId(en)
  record('myword.added', [{ id, ...word, ...(clean(example) ? { example: clean(example) } : {}) }])
  return id
}
export const removeMyWord = (id: string) => record('myword.removed', [{ id }])
export function setStudy<K extends keyof StudySettings>(key: K, value: StudySettings[K]) { if (log.learner.settings[key] !== value) record('settings.changed', [{ key, value }]) }

/* ---- Celebrations: Biscuit remembers them for a quarter of an hour ---- */

let celebration: { moment: Moment; at: number; seed: number } | null = null
let count = 0
function celebrate(moment: Moment) { celebration = { moment, at: Date.now(), seed: ++count } }
export const freshCelebration = () => (celebration && Date.now() - celebration.at < 900_000 ? celebration : null)

/* ---- A new day begins while the app sleeps in memory ---- */

let shown = today()
const days = new Set<() => void>()
export function watchDay() {
  const look = () => { if (today() !== shown) { shown = today(); days.forEach((f) => f()) } }
  document.addEventListener('visibilitychange', look)
  setInterval(look, 60_000)
}
export const useToday = () => useSyncExternalStore((f) => (days.add(f), () => days.delete(f)), () => shown)
