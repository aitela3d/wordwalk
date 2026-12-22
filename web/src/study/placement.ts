import { finishPlacement, library, skipPlacement } from '../model'
import { meaningChoice, type Choice } from '../core/answers'
import { PlacementTest } from '../core/placement'
import { speak } from '../speech'
import { Observable } from './observable'

/** The placement test on screen (PlacementController.swift). */
export class PlacementController extends Observable {
  phase: 'intro' | 'testing' | 'result' = 'intro'
  choice: Choice = { options: [], correct: 0 }
  picked: number | null = null
  private seed = 1 + Math.floor(Math.random() * 1_000_000)
  readonly test = new PlacementTest(library(), this.seed)

  get word() { return this.test.step.kind === 'done' ? undefined : library().word(this.test.step.id) }
  get verifying() { return this.test.step.kind === 'verify' }
  begin() { this.phase = 'testing'; this.prepare() }
  answer(know: boolean) { if (this.phase === 'testing' && !this.verifying) { this.test.answer(know); this.prepare() } }
  pick(i: number) {
    if (this.phase !== 'testing' || !this.verifying || this.picked !== null) return
    this.picked = i
    this.emit()
    setTimeout(() => { this.picked = null; this.test.verify(i === this.choice.correct); this.prepare() }, 700)
  }
  listen() { if (this.word) speak(this.word.lemma) }
  finish() { finishPlacement(this.test.knownIds, this.test.summary) }
  skip() { skipPlacement() }
  close() { /* a test left in the middle can be taken again from Today */ }
  private prepare() {
    if (this.test.step.kind === 'done') this.phase = 'result'
    else if (this.verifying && this.word) this.choice = meaningChoice(this.word, library(), this.seed + this.word.rank)
    this.emit()
  }
}
