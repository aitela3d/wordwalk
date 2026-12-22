import { checkerFor, recordGrammar } from '../model'
import type { Diff } from '../core/answers'
import { today } from '../core/day'
import { GrammarPractice } from '../core/quiz'
import { rightSentence, type Topic } from '../core/types'
import { Reactions } from '../mascot'
import { play } from '../sound'
import { speak } from '../speech'
import { log } from '../store'
import { Observable } from './observable'
import type { Note } from './session'

/** A grammar practice (GrammarPracticeController.swift). Every answer is recorded at once. */
export class PracticeController extends Observable {
  run: GrammarPractice
  phase: 'question' | 'feedback' | 'summary' = 'question'
  feedback: { correct: boolean; chosen?: number; diff: Diff; informal?: string; expected?: string } | null = null
  note: Note | null = null
  readonly reactions = new Reactions()
  private startXP = log.learner.xp(today())
  private startDay = today()
  constructor(readonly topic: Topic) { super(); this.run = new GrammarPractice(topic) }

  get exercise() { const i = this.run.current; return i === undefined ? undefined : this.topic.exercises[i] }
  get typed() { return this.exercise?.type === 'fix' }
  get earnedXP() { return Math.max(0, log.learner.xp(this.startDay) - this.startXP) }
  get fraction() { return Math.min(1, (this.run.position + (this.phase === 'question' ? 0 : 1)) / this.run.queue.length) }

  choose(i: number) { const e = this.exercise; if (this.phase === 'question' && e?.type === 'choose') this.finish({ correct: i === e.answer, chosen: i, diff: [] }) }
  submit(input: string) {
    const e = this.exercise
    if (this.phase !== 'question' || e?.type !== 'fix' || !input.trim()) return
    const v = checkerFor().check(input.trim(), e.accepted)
    if (v.kind === 'layout') { this.note = { key: 'session.switchLayout' }; this.emit() }
    else if (v.kind === 'wrong') this.finish({ correct: false, diff: v.diff, expected: v.expected })
    else this.finish({ correct: v.kind !== 'synonym', diff: [], ...(v.kind === 'informal' ? { informal: v.written } : {}) })
  }
  giveUp() { if (this.phase === 'question' && this.exercise) this.finish({ correct: false, diff: [] }) }
  next() {
    if (this.phase !== 'feedback') return
    this.run.next()
    this.feedback = null
    this.phase = this.exercise ? 'question' : 'summary'
    this.reactions.waiting()
    this.emit()
  }
  again() { this.run = new GrammarPractice(this.topic); this.phase = 'question'; this.reactions.waiting(); this.emit() }
  close() { /* everything is recorded already */ }

  private finish(f: NonNullable<PracticeController['feedback']>) {
    const e = this.exercise!
    recordGrammar({ topic: this.topic.id, exercise: this.run.current!, correct: f.correct })
    this.run.answer(f.correct)
    this.reactions.answered(f.correct)
    play(f.correct ? 'correct' : 'wrong')
    this.note = null
    this.feedback = f
    this.phase = 'feedback'
    speak(f.expected ?? rightSentence(e))
    this.emit()
  }
}
