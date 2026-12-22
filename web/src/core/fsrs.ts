/** FSRS-6 with the default parameters: the same formulas as WordwalkKit/Learning/FSRS.swift. */
export type Grade = 1 | 2 | 3 | 4
const W = [0.212, 1.2931, 2.3065, 8.2956, 6.4133, 0.8334, 3.0194, 0.001, 1.8722, 0.1666, 0.796, 1.4835, 0.0614, 0.2629, 1.6483, 0.6014, 1.8729, 0.5425, 0.0912, 0.0658, 0.1542] as const
const MIN = 0.001
const MAX_DAYS = 36500
const { exp, max, min, pow, floor } = Math
const DECAY = -W[20]
const FACTOR = pow(0.9, 1 / DECAY) - 1
/** Halves go away from zero, as in Swift. */
const round = (x: number) => (x < 0 ? -floor(-x + 0.5) : floor(x + 0.5))
const clamp = (x: number) => min(max(x, 1), 10)
const rawDifficulty = (g: Grade) => W[4] - exp(W[5] * (g - 1)) + 1

export const retrievability = (days: number, stability: number) => pow(1 + (FACTOR * max(days, 0)) / stability, DECAY)
export const initialStability = (g: Grade) => max(W[g - 1]!, MIN)
export const initialDifficulty = (g: Grade) => clamp(rawDifficulty(g))
export function nextDifficulty(d: number, g: Grade) {
  const damped = d + ((10 - d) * (-W[6] * (g - 3))) / 9
  return clamp(W[7] * rawDifficulty(4) + (1 - W[7]) * damped)
}
export function recallStability(s: number, d: number, r: number, g: Grade) {
  const growth = exp(W[8]) * (11 - d) * pow(s, -W[9]) * (exp((1 - r) * W[10]) - 1) * (g === 2 ? W[15] : 1) * (g === 4 ? W[16] : 1)
  return max(s * (1 + growth), MIN)
}
export function forgetStability(s: number, d: number, r: number) {
  const long = W[11] * pow(d, -W[12]) * (pow(s + 1, W[13]) - 1) * exp((1 - r) * W[14])
  return max(min(long, s / exp(W[17] * W[18])), MIN)
}
export function shortTermStability(s: number, g: Grade) {
  let up = exp(W[17] * (g - 3 + W[18])) * pow(s, -W[19])
  if (g >= 3) up = max(up, 1)
  return max(s * up, MIN)
}
/** Whole days until recall falls to `retention`. The same fuzz in [0, 1) always gives the same day. */
export function scheduledDays(stability: number, retention: number, fuzz: number): number {
  const raw = (stability / FACTOR) * (pow(retention, 1 / DECAY) - 1)
  const rounded = min(max(round(raw), 1), MAX_DAYS)
  if (!(raw >= 2.5)) return rounded
  let delta = 1
  for (const [start, end, f] of [[2.5, 7, 0.15], [7, 20, 0.1], [20, Infinity, 0.05]] as const) delta += f * max(min(raw, end) - start, 0)
  const low = max(2, round(raw - delta))
  const high = min(round(raw + delta), MAX_DAYS)
  return min(max(floor(fuzz * (high - low + 1)) + low, low), high)
}

const M64 = (1n << 64n) - 1n
/** FNV-1a over the id of an event, mapped to [0, 1). */
export function fuzzOf(uuid: string): number {
  let h = 0xcbf29ce484222325n
  for (const byte of new TextEncoder().encode(uuid)) h = ((h ^ BigInt(byte)) * 0x100000001b3n) & M64
  return Number(h >> 11n) / 2 ** 53
}
/** SPEC §7.1: wrong → Again; help or long hesitation → Hard; "Too easy" → Easy; otherwise Good. */
export const gradeOf = (correct: boolean, usedHelp: boolean, seconds: number): Grade => (!correct ? 1 : usedHelp || seconds > 15 ? 2 : 3)
