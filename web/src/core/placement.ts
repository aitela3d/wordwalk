import { shuffled } from './answers'
import type { Placement } from './learner'
import { ALL_BANDS, type Band, type Library } from './library'

const PER_BAND = 8
export const WHOLE_BAND = 0.85
const STOP = 0.5
type PStep = { kind: 'ask' | 'verify'; id: string; band: Band } | { kind: 'done' }

/** The adaptive placement test (SPEC §7.2, WordwalkKit/Learning/Placement.swift). */
export class PlacementTest {
  step: PStep
  private samples = new Map<Band, string[]>()
  private band = 0
  private question = 0
  private knows = 0
  private said = new Map<string, { band: Band; know: boolean; verified?: boolean }>()

  constructor(private lib: Library, seed: number) {
    for (const band of ALL_BANDS) {
      const words = lib.list({ band })
      if (!words.length) continue
      const stride = Math.max(Math.floor(words.length / PER_BAND), 1)
      const picked: string[] = []
      for (let i = Math.abs(seed) % stride; picked.length < PER_BAND && i < words.length; i += stride) picked.push(words[i]!.id)
      this.samples.set(band, shuffled(picked, seed + band))
    }
    this.step = this.nextStep()
  }
  get fraction() { return this.step.kind === 'done' ? 1 : Math.min((this.band * PER_BAND + this.question) / (ALL_BANDS.length * PER_BAND), 1) }
  answer(know: boolean) {
    if (this.step.kind !== 'ask') return
    const { id, band } = this.step
    this.said.set(id, { band, know })
    // About one "Know" in three is checked.
    if (know && ++this.knows % 3 === 1) { this.step = { kind: 'verify', id, band }; return }
    this.advance()
  }
  verify(correct: boolean) {
    if (this.step.kind !== 'verify') return
    this.said.get(this.step.id)!.verified = correct
    this.advance()
  }
  private advance() { this.question++; this.step = this.nextStep() }
  private nextStep(): PStep {
    while (this.band < ALL_BANDS.length) {
      const band = ALL_BANDS[this.band]!
      const sample = this.samples.get(band) ?? []
      const id = sample[this.question]
      if (id !== undefined) return { kind: 'ask', id, band }
      this.band++
      this.question = 0
      if (sample.length && this.share(band) < STOP) break
    }
    return { kind: 'done' }
  }
  private known(r: { know: boolean; verified?: boolean }) { return r.know && r.verified !== false }
  share(band: Band): number {
    const all = [...this.said.values()].filter((r) => r.band === band)
    return all.length ? all.filter((r) => this.known(r)).length / all.length : 0
  }
  get tested(): Band[] { return ALL_BANDS.filter((b) => [...this.said.values()].some((r) => r.band === b)) }
  /** Whole bands from 85% on (without the words the check refuted), otherwise the words answered "Know". */
  get knownIds(): string[] {
    return this.tested.flatMap((band) => {
      const mine = [...this.said].filter(([, r]) => r.band === band)
      if (this.share(band) < WHOLE_BAND) return mine.filter(([, r]) => this.known(r)).map(([id]) => id)
      const refuted = new Set(mine.filter(([, r]) => r.verified === false).map(([id]) => id))
      return this.lib.list({ band }).map((w) => w.id).filter((id) => !refuted.has(id))
    })
  }
  get summary(): Placement {
    return { skipped: false, scores: Object.fromEntries(this.tested.map((b) => [String(b), Math.round(this.share(b) * 100) / 100])), knownCount: this.knownIds.length }
  }
}
