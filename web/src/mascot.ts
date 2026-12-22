export type Mood = 'neutral' | 'greeting' | 'joy' | 'pride' | 'surprise' | 'thinking' | 'oops' | 'sad' | 'sleeping'
/** Moments Biscuit has something to say about: his mood and how many lines he has (SPEC §13). */
const MOMENTS = {
  greeting: ['greeting', 8], allDone: ['greeting', 4], evening: ['sleeping', 4], streakLost: ['sad', 4], goalMet: ['pride', 5], achievement: ['surprise', 4],
  chest: ['surprise', 3], unitDone: ['pride', 4], checkpointDone: ['pride', 2], oops: ['oops', 5], joy: ['joy', 5], profile: ['pride', 2],
} as const satisfies Record<string, readonly [Mood, number]>
export type Moment = keyof typeof MOMENTS
export const moodOf = (m: Moment): Mood => MOMENTS[m][0]
/** The same seed gives the same line. */
export const lineOf = (m: Moment, seed: number) => `mascot.${m}.${(((seed % MOMENTS[m][1]) + MOMENTS[m][1]) % MOMENTS[m][1]) + 1}` as 'mascot.greeting.1'

/** Thinking while waiting, oops on a wrong answer (once per three), joy after five right ones in a row. */
export class Reactions {
  mood: Mood = 'thinking'
  line: ReturnType<typeof lineOf> | null = null
  private wrong = 0
  private row = 0
  private lines = 0
  waiting() { this.mood = 'thinking'; this.line = null }
  answered(correct: boolean) {
    this.mood = 'neutral'
    this.line = null
    if (correct) { if (++this.row % 5 === 0) this.say('joy') } else { this.row = 0; if (this.wrong++ % 3 === 0) this.say('oops') }
  }
  private say(m: 'joy' | 'oops') { this.mood = moodOf(m); this.line = lineOf(m, this.lines++) }
}
