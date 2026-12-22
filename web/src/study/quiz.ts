import { checkerFor, library, pathPlan, recordCheckpoint, recordUnit } from '../model'
import { typedAnswers, type AnswerChecker } from '../core/answers'
import { today } from '../core/day'
import { PASS_MARK, type Unit } from '../core/path'
import { checkpoint, unitReview, type Question } from '../core/quiz'
import { rightSentence, type Exercise, type Level } from '../core/types'
import { log } from '../store'
import { Observable } from './observable'
import type { Note } from './session'

export type QuizKind = { unit: Unit } | { level: Level }
export interface Answer { prompt: string; given: string; expected: string; correct: boolean }
interface Target { prompt: string; accepted: string[]; synonyms: string[]; checker: AnswerChecker }

/** A unit review or a level checkpoint (QuizController.swift): no feedback until the end, one event with the result. */
export class QuizController extends Observable {
  questions: Question[] = []
  index = 0
  phase: 'question' | 'summary' = 'question'
  answers: Answer[] = []
  note: Note | null = null
  matched = new Set<string>()
  left: string | null = null
  wrong: string | null = null
  private startXP = 0
  constructor(readonly kind: QuizKind) { super(); this.start() }

  private start() {
    this.questions = 'unit' in this.kind ? unitReview(this.kind.unit, library()) : checkpoint(this.kind.level, pathPlan(), library())
    this.index = 0
    this.phase = 'question'
    this.answers = []
    this.startXP = log.learner.xp(today())
    this.prepare()
  }
  again() { this.start(); this.emit() }
  close() { /* an unfinished test leaves nothing */ }
  get question(): Question | undefined { return this.questions[this.index] }
  get level(): Level { return 'unit' in this.kind ? this.kind.unit.level : this.kind.level }
  get total() { return this.questions.filter((q) => q.kind !== 'pairs').length }
  get correct() { return this.answers.filter((a) => a.correct).length }
  get score() { return this.total ? this.correct / this.total : 0 }
  get passed() { return this.score >= PASS_MARK }
  get earnedXP() { return Math.max(0, log.learner.xp(today()) - this.startXP) }
  get typed() { return !!this.target }
  exercise(q = this.question): Exercise | undefined { return q?.kind === 'grammar' ? library().topic(q.topic)?.exercises[q.exercise] : undefined }

  get target(): Target | null {
    const q = this.question
    const none: string[] = []
    if (q?.kind === 'type') {
      const w = library().word(q.id)!
      return { prompt: w.meanings[0]?.ru ?? '', accepted: typedAnswers(w), synonyms: library().synonymsOf(w), checker: checkerFor() }
    }
    if (q?.kind === 'cloze') return { prompt: q.cloze.sentence, accepted: [q.cloze.answer], synonyms: none, checker: checkerFor(library().word(q.id)) }
    if (q?.kind === 'tiles') return { prompt: q.tiles.ru, accepted: [q.tiles.en], synonyms: none, checker: checkerFor() }
    const e = this.exercise()
    return e?.type === 'fix' ? { prompt: e.wrong, accepted: e.accepted, synonyms: none, checker: checkerFor() } : null
  }
  /** Returns true when the field should be cleared for another try. */
  submit(input: string): boolean {
    const target = this.target
    const typed = input.trim()
    if (this.phase !== 'question' || !target || !typed) return false
    const v = target.checker.check(typed, target.accepted, target.synonyms)
    if (v.kind === 'layout' || v.kind === 'synonym') {
      this.note = v.kind === 'layout' ? { key: 'session.switchLayout' } : { key: 'session.synonym', arg: v.target }
      this.emit()
      return v.kind === 'synonym'
    }
    this.record({ prompt: target.prompt, given: typed, expected: v.kind === 'wrong' ? v.expected : target.accepted[0]!, correct: v.kind !== 'wrong' })
    return false
  }
  giveUp() {
    if (this.phase !== 'question') return
    const e = this.exercise()
    if (this.target) this.record({ prompt: this.target.prompt, given: '', expected: this.target.accepted[0]!, correct: false })
    else if (e?.type === 'choose') this.record({ prompt: e.prompt, given: '', expected: rightSentence(e), correct: false })
  }
  choose(i: number) {
    const e = this.exercise()
    if (this.phase === 'question' && e?.type === 'choose') this.record({ prompt: e.prompt, given: e.options[i] ?? '', expected: rightSentence(e), correct: i === e.answer })
  }
  pickLeft(id: string) { if (!this.matched.has(id)) { this.left = this.left === id ? null : id; this.wrong = null; this.emit() } }
  pickRight(id: string) {
    if (this.left === null || this.matched.has(id)) return
    if (this.left === id) this.matched.add(id)
    this.wrong = this.left === id ? null : id
    this.left = null
    if (this.question?.kind === 'pairs' && this.question.ids.every((x) => this.matched.has(x))) this.advance()
    this.emit()
  }
  private record(a: Answer) { this.answers.push(a); this.advance(); this.emit() }
  private advance() { this.index++; if (this.question) this.prepare(); else this.finish() }
  private prepare() { this.note = null; this.matched = new Set(); this.left = this.wrong = null }
  private finish() {
    this.phase = 'summary'
    const { score, passed } = this
    if ('unit' in this.kind) recordUnit({ unit: this.kind.unit.id, score, passed, perfect: this.correct === this.total })
    else recordCheckpoint({ level: this.kind.level, score, passed })
  }
}
