import { library, checkerFor, recordKnown, recordReview } from '../model'
import { areHomophones, makeCloze, meaningChoice, normalize, typedAnswers, type Choice, type Cloze, type Diff } from '../core/answers'
import { today } from '../core/day'
import { gradeOf, type Grade } from '../core/fsrs'
import { SessionEngine, type ExerciseKind, type Planned } from '../core/session'
import type { Word } from '../core/types'
import type { Key } from '../i18n'
import { Reactions } from '../mascot'
import { play } from '../sound'
import { canSpeak, speak } from '../speech'
import { log } from '../store'
import { Observable } from './observable'

export interface Note { key: Key; arg?: string }
export interface Feedback { correct: boolean; expected: string; diff: Diff; informal?: string; chosen?: number }

/**
 * One study session on screen (Wordwalk/Learning/SessionController.swift). A graded answer waits for "Continue",
 * because "Too easy" may still change it; leaving saves it too.
 */
export class SessionController extends Observable {
  engine: SessionEngine
  phase: 'question' | 'feedback' | 'summary' = 'question'
  feedback: Feedback | null = null
  note: Note | null = null
  hint = 0
  choice: Choice = { options: [], correct: 0 }
  cloze: Cloze | null = null
  readonly reactions = new Reactions()
  private pending: { item: string; grade: Grade; exercise: ExerciseKind; ms: number } | null = null
  private usedHelp = false
  private shownAt = 0
  private startXP = log.learner.xp(today())
  private startDay = today()

  constructor(items: readonly Planned[]) {
    super()
    this.engine = new SessionEngine(items, library(), log.learner)
    this.prepare()
  }
  get step() { return this.engine.current }
  get word(): Word | undefined { return this.step && library().word(this.step.id) }
  /** Without an English voice there is nothing to listen to: the word is asked by its meaning. */
  get kind(): ExerciseKind | undefined { return this.step?.kind === 'listenType' && !canSpeak() ? 'typeEnglish' : this.step?.kind }
  get typed() { return this.kind === 'typeEnglish' || this.kind === 'listenType' || this.kind === 'cloze' }
  get earnedXP() { return Math.max(0, log.learner.xp(this.startDay) - this.startXP) }
  get accepted(): string[] {
    const w = this.word
    if (!w) return []
    if (this.kind === 'cloze') return [this.cloze?.answer ?? w.lemma]
    return this.kind === 'typeEnglish' ? typedAnswers(w) : [w.lemma, ...(w.accepted ?? [])]
  }
  get hintText(): string | null {
    const all = [...(this.accepted[0] ?? '')]
    return this.hint ? all.slice(0, this.hint).join('') + (this.hint < all.length ? '…' : '') : null
  }

  gotIt() { this.engine.introSeen(); this.after() }
  known() {
    if (this.step?.kind !== 'intro') return
    recordKnown(this.step.id)
    this.engine.markKnown()
    this.after()
  }
  /** Returns true when the field should be cleared for another try. */
  submit(input: string): boolean {
    const w = this.word
    const typed = input.trim()
    if (this.phase !== 'question' || !this.typed || !w || !typed) return false
    const v = checkerFor(w).check(typed, this.accepted, this.kind === 'typeEnglish' ? library().synonymsOf(w) : [])
    if (v.kind === 'layout') return this.say({ key: 'session.switchLayout' }), false
    if (v.kind === 'synonym') return this.say({ key: 'session.synonym', arg: v.target }), true
    if (v.kind === 'wrong') {
      if (this.kind === 'listenType' && areHomophones(normalize(typed), w.lemma)) return this.say({ key: 'session.homophone' }), true
      this.grade({ correct: false, expected: v.expected, diff: v.diff })
    } else if (v.kind === 'informal') this.grade({ correct: true, expected: v.written, diff: [], informal: v.written })
    else this.grade({ correct: true, expected: this.accepted[0]!, diff: [] })
    return false
  }
  /** "I don't know": a wrong answer that shows the right one. */
  giveUp() { if (this.phase === 'question' && this.kind !== 'intro') this.grade({ correct: false, expected: this.typed ? this.accepted[0]! : '', diff: [] }) }
  choose(i: number) { if (this.phase === 'question' && this.kind === 'chooseMeaning') this.grade({ correct: i === this.choice.correct, expected: '', diff: [], chosen: i }) }
  help() {
    if (this.phase !== 'question' || this.hint >= [...(this.accepted[0] ?? '')].length) return
    this.hint++
    this.usedHelp = true
    this.emit()
  }
  replay() {
    if (!this.word || (this.kind === 'cloze' && this.phase === 'question')) return
    if (this.kind === 'listenType' && this.phase === 'question') this.usedHelp = true
    speak(this.word.lemma)
  }
  next(tooEasy = false) {
    if (this.phase !== 'feedback') return
    const { correct } = this.feedback!
    this.commit(tooEasy && correct)
    this.engine.answer(correct)
    this.after()
  }
  /** Saves the answer that still waits for "Continue". */
  close() { this.commit(false) }

  private say(note: Note) { this.note = note; this.emit() }
  private commit(easy: boolean) {
    if (!this.pending) return
    const answer = easy ? { ...this.pending, grade: 4 } : this.pending
    this.pending = null
    recordReview(answer)
  }
  private grade(f: Feedback) {
    const ms = Date.now() - this.shownAt
    this.pending = { item: this.step!.id, grade: gradeOf(f.correct, this.usedHelp, ms / 1000), exercise: this.step!.kind, ms }
    this.reactions.answered(f.correct)
    play(f.correct ? 'correct' : 'wrong')
    this.note = null
    this.feedback = f
    this.phase = 'feedback'
    if (this.kind !== 'chooseMeaning' || f.correct) speak(this.word!.lemma)
    this.emit()
  }
  private after() { if (this.engine.finished) { this.phase = 'summary'; this.feedback = null } else this.prepare(); this.emit() }
  private prepare() {
    this.phase = 'question'
    this.feedback = null
    this.reactions.waiting()
    this.note = null
    this.hint = 0
    this.usedHelp = false
    this.shownAt = Date.now()
    this.cloze = null
    const w = this.word
    // A word removed on another device in the middle of a session.
    if (!w) { this.engine.queue = this.engine.queue.filter((s) => library().word(s.id)); if (this.engine.finished) this.phase = 'summary'; else this.prepare(); return }
    if (this.kind === 'chooseMeaning') this.choice = meaningChoice(w, library(), w.rank * 31 + this.step!.n)
    if (this.kind === 'cloze') this.cloze = makeCloze(w)
    if (this.kind === 'intro' || this.kind === 'chooseMeaning' || this.kind === 'listenType') speak(w.lemma)
  }
}
