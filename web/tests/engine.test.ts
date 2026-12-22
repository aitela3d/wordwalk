import { describe, expect, it } from 'vitest'
import { ACHIEVEMENTS, meter } from '../src/core/achievements'
import { AnswerChecker, HOMOPHONE_GROUPS, makeCloze, meaningChoice, shuffled, typedAnswers, type Verdict } from '../src/core/answers'
import { Learner, playerLevel } from '../src/core/learner'
import { dueDay, isLearned, isWeak } from '../src/core/memory'
import { PathPlan, PathProgress, chestAfter, type PathStep } from '../src/core/path'
import { PlacementTest } from '../src/core/placement'
import { CHECKPOINT_MIX, UNIT_MIX, checkpoint, makeTiles, total, unitReview } from '../src/core/quiz'
import { SessionEngine, plan, type Mode, type Planned } from '../src/core/session'
import { glossOf, isName, segments } from '../src/core/text'
import { before, type Ev } from '../src/core/types'
import { fixture, library } from './content'

/** The files are computed by the Swift code of the Mac app: scripts/make_fixtures.sh. */
const history = fixture<Ev[]>('history').sort(before)
const near = (a: number, b: number) => Math.abs(a - b) <= 1e-9 * Math.max(1, Math.abs(b))

describe('the learner counted from the same history', () => {
  type State = {
    today: number; cards: Record<string, [number, number, number, number | null, number, number, number, number, boolean, boolean, boolean, number[]]>
    days: Record<string, number[]>; grammar: Record<string, [number[], number]>; stories: Record<string, number[]>
    completedUnits: string[]; perfectUnits: string[]; bestUnitScore: Record<string, number>; openedChests: string[]; bestA1: number
    totalReviews: number; totalXP: number; level: number[]; streak: number; bestStreak: number; lost: boolean[]; accuracy7: number
    myWords: string[]; queued: string[]; achievements: Record<string, number>; meter: Record<string, number[]>; settings: number[]
  }
  const s = fixture<State>('state')
  const l = new Learner(history)
  it('memory of every item and its next day', () => {
    expect([...l.cards.keys()].sort()).toEqual(Object.keys(s.cards).sort())
    for (const [id, c] of l.cards) {
      const [stability, difficulty, lastDay, firstDay, reps, lapses, grade, fuzz, known, learned, weak, due] = s.cards[id]!
      expect(near(c.stability, stability) && near(c.difficulty, difficulty) && near(c.fuzz, fuzz), id).toBe(true)
      expect([c.lastDay, c.firstDay, c.reps, c.lapses, c.lastGrade, c.known, isLearned(c), isWeak(c)], id).toEqual([lastDay, firstDay, reps, lapses, grade, known, learned, weak])
      expect([0.85, 0.9, 0.95].map((r) => dueDay(c, r)), id).toEqual(due)
    }
  })
  it('days, XP, streaks, grammar, stories, the Path, my words', () => {
    expect(Object.fromEntries([...l.days].map(([d, x]) => [d, [x.xp, x.correct, x.answers, x.goal]]))).toEqual(s.days)
    expect(Object.fromEntries([...l.grammar].map(([t, g]) => [t, [[...g.correct].sort((a, b) => a - b), g.answers]]))).toEqual(s.grammar)
    expect(Object.fromEntries([...l.stories].map(([t, x]) => [t, [x.reads, x.bestCorrect, x.total, x.firstDay]]))).toEqual(s.stories)
    expect([[...l.completedUnits].sort(), [...l.perfectUnits].sort(), l.openedChests]).toEqual([s.completedUnits, s.perfectUnits, s.openedChests])
    expect(Object.fromEntries(l.bestUnitScore)).toEqual(s.bestUnitScore)
    expect(l.bestCheckpointScore.get('A1')).toBe(s.bestA1)
    const level = playerLevel(l.totalXP)
    expect([l.totalReviews, l.totalXP, level.level, level.into, level.size]).toEqual([s.totalReviews, s.totalXP, ...s.level])
    expect([l.streak(s.today - 1), l.bestStreak]).toEqual([s.streak, s.bestStreak])
    expect(s.lost.map((_, i) => l.streakLost(s.today - i))).toEqual(s.lost)
    expect(l.accuracy(7, s.today)).toBeCloseTo(s.accuracy7, 12)
    expect(l.myWords.map((w) => `${w.id}|${w.en}|${w.ru}|${w.example ?? ''}`)).toEqual(s.myWords)
    expect(l.queued).toEqual(s.queued)
    expect([l.settings.newItemsPerDay, l.settings.dailyGoalXP, l.settings.desiredRetention]).toEqual(s.settings)
  })
  it('awards', () => {
    expect(Object.fromEntries(l.achievements)).toEqual(s.achievements)
    const m = meter(l, library)
    expect(Object.fromEntries(ACHIEVEMENTS.map((a) => [a.id, [m(a).current, m(a).target]]))).toEqual(s.meter)
  })
})

describe('what to study', () => {
  type Moment = { events: number; today: number; plans: Record<string, string[]>; run: string[]; current: number; next: string; ready: string[]; units: [string, number, number, boolean, boolean][] }
  const f = fixture<{ moments: Moment[]; units: string[][]; placement: { seed: number; skill: number; asked: string[]; known: string[]; scores: Record<string, number>; count: number }[] }>('study')
  const path = new PathPlan(library)
  const say = (p: Planned) => (p.stage === 'continuing' ? `${p.id} continuing ${p.correct} ${p.lastCorrect}` : `${p.id} ${p.stage}`)
  const step = (s: PathStep | null) => (!s ? 'none' : s.kind === 'checkpoint' ? `checkpoint ${s.level}` : `${s.kind} ${s.unit.id}`)

  it('units of the Path', () => {
    expect(path.units.map((u) => [u.id, u.level, String(u.items.length), u.items[0], u.items.at(-1), chestAfter(u) ?? ''])).toEqual(f.units)
  })
  it.each(f.moments.map((m) => [m.events, m] as const))('sessions and the Path after %i events', (_, m) => {
    const l = new Learner(history.slice(0, m.events))
    const lib = library.adding(l.myWords)
    const modes: Record<string, Mode> = {
      walk: { kind: 'walk' }, reviews: { kind: 'reviews' }, weak: { kind: 'weak' }, learn: { kind: 'learn', list: null }, band3: { kind: 'learn', list: { band: 3 } },
      idioms: { kind: 'learn', list: { category: 'idiom' } }, mine: { kind: 'learn', list: 'mine' }, unit: { kind: 'learn', list: { items: new Set(path.units[4]!.items) } },
    }
    for (const [name, expected] of Object.entries(m.plans)) {
      const [mode, offset] = name.split('+')
      const mine = plan(modes[mode!]!, lib, l, m.today + Number(offset)).map(say)
      expect([...mine].sort(), name).toEqual([...expected].sort())
      // Two items with one stability may change places: the last digit of pow() differs between the two languages.
      const s = (x: string) => l.cards.get(x.split(' ')[0]!)?.stability ?? 0
      mine.forEach((x, i) => { if (x !== expected[i] && !near(s(x), s(expected[i]!))) expect(x, `${name} ${i}`).toBe(expected[i]) })
    }
    const items = m.plans['walk+1']!.map((x): Planned => { const [id, stage, correct, last] = x.split(' '); return stage === 'continuing' ? { id: id!, stage, correct: Number(correct), lastCorrect: last === 'true' } : { id: id!, stage: stage as 'review' | 'fresh' } })
    const e = new SessionEngine(items, lib, l)
    const log: string[] = []
    for (let n = 1; e.current; n++) {
      log.push(`${e.current.id} ${e.current.kind}`)
      if (e.current.kind !== 'intro') e.answer(n % 4 !== 1); else if (n % 10 === 9) e.markKnown(); else e.introSeen()
    }
    log.push(`${e.doneCount} ${e.answerCount} ${e.correctCount} ${e.newLearned.length}`)
    expect(log).toEqual(m.run)
    const p = new PathProgress(path, lib, l)
    expect([p.currentIndex, step(p.next), p.readyChests]).toEqual([m.current, m.next, m.ready])
    path.units.forEach((u, i) => {
      const s = p.of(u)
      const [status, introduced, fraction, grammarDone, canReview] = m.units[i]!
      expect([s.status, s.introduced, s.grammarDone, s.canReview], u.id).toEqual([status, introduced, grammarDone, canReview])
      expect(s.fraction).toBeCloseTo(fraction, 12)
    })
  })
  it('the placement test', () => {
    for (const p of f.placement) {
      const t = new PlacementTest(library, p.seed)
      const asked: string[] = []
      while (t.step.kind !== 'done') {
        const { id, kind } = t.step
        const rank = library.word(id)!.rank
        asked.push(kind === 'verify' ? `?${id}` : id)
        if (kind === 'verify') t.verify(rank % 5 !== 0)
        else t.answer(rank < 60 + p.skill * 260 && (rank + p.skill) % 7 !== 0)
      }
      expect(asked).toEqual(p.asked)
      expect(t.knownIds).toEqual(p.known)
      expect(t.summary).toEqual({ skipped: false, scores: p.scores, knownCount: p.count })
    }
  })
})

describe('answers and exercises', () => {
  const f = fixture<{
    checks: [string, string[], string[], boolean, string][]; clozes: Record<string, [string, string] | null>; choices: Record<string, [number, string[], number]>
    tiles: [string, string[] | null][]; texts: Record<string, [string[], string[]]>; shuffles: number[][]; homophones: string[][]
  }>('answers')
  const say = (v: Verdict) => {
    switch (v.kind) {
      case 'informal': return `informal|${v.written}`
      case 'synonym': return `synonym|${v.target}`
      case 'wrong': return `wrong|${v.expected}|${v.diff.map((d) => ({ same: '=', extra: '+', missing: '-' })[d.kind] + d.text).join('~')}`
      default: return v.kind
    }
  }
  it('checks answers letter by letter in the same way', () => {
    const checker = new AnswerChecker(library.contractions)
    const strict = new AnswerChecker()
    for (const [typed, accepted, synonyms, isStrict, verdict] of f.checks) expect(say((isStrict ? strict : checker).check(typed, accepted, synonyms)), `${typed} → ${accepted[0]}`).toBe(verdict)
    expect(f.checks.length).toBeGreaterThan(1500)
  })
  it('makes the same gaps, options and tiles', () => {
    for (const w of library.words) {
      const c = makeCloze(w)
      expect(c && [c.sentence, c.answer], w.id).toEqual(f.clozes[w.id])
    }
    for (const [id, [seed, options, correct]] of Object.entries(f.choices)) expect(meaningChoice(library.word(id)!, library, seed), id).toEqual({ options, correct })
    for (const [id, tiles] of f.tiles) { const w = library.word(id)!; expect(makeTiles(id, w.examples[0]!, ['garden', 'the', 'window'], w.rank)?.tiles ?? null, id).toEqual(tiles) }
    expect([0, 1, -5, 7919, 123_456_789].map((s) => shuffled(Array.from({ length: 20 }, (_, i) => i), s))).toEqual(f.shuffles)
    expect(HOMOPHONE_GROUPS).toEqual(f.homophones)
  })
  it('finds the words of a story', () => {
    for (const [id, [lines, words]] of Object.entries(f.texts)) {
      const s = library.story(id)!
      const parts = s.paragraphs.flat().map((x) => segments(x.en))
      expect(parts.map((p) => p.map((x) => `${x.text}${x.isWord ? '+' : '-'}${x.start}`).join('|'))).toEqual(lines)
      expect(parts.flat().filter((x) => x.isWord).map((x) => `${x.text}=${library.itemOf(x.text)?.id ?? ''}${isName(s, x.text) ? '!' : ''}${glossOf(s, x.text) ?? ''}`)).toEqual(words)
    }
  })
  it('every test has all its questions, and each can be answered', () => {
    const path = new PathPlan(library)
    const checker = new AnswerChecker(library.contractions)
    for (const u of path.units) {
      const q = unitReview(u, library)
      expect(q[0]!.kind, u.id).toBe('pairs')
      expect(q.length, u.id).toBe(total(UNIT_MIX) + 1)
      for (const x of q) if (x.kind === 'tiles') expect(checker.check(x.tiles.en, [x.tiles.en]).kind).toBe('correct')
    }
    for (const level of path.levels) expect(checkpoint(level, path, library)).toHaveLength(total(CHECKPOINT_MIX))
    for (const w of library.words) expect(checker.check(typedAnswers(w)[0]!, typedAnswers(w)).kind, w.id).toBe('correct')
  })
})
