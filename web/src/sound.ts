import chest from '../generated/sounds/chest.wav?url'
import correct from '../generated/sounds/correct.wav?url'
import unit from '../generated/sounds/unit.wav?url'
import wrong from '../generated/sounds/wrong.wav?url'
import { getPrefs } from './prefs'

const FILES = { correct, wrong, unit, chest }
export type Sound = keyof typeof FILES
let context: AudioContext | null = null
const ready = new Map<Sound, Promise<AudioBuffer>>()

/** The four interface sounds. They obey the silent switch of the phone. */
export function play(sound: Sound) {
  if (!getPrefs().sounds || typeof AudioContext === 'undefined') return
  try {
    context ??= new AudioContext()
    const ctx = context
    // The first sound comes after a tap, which is what the phone asks for; it also sleeps after a lock.
    if (ctx.state !== 'running') void ctx.resume().catch(() => {})
    let buffer = ready.get(sound)
    if (!buffer) { buffer = fetch(FILES[sound]).then((r) => r.arrayBuffer()).then((b) => ctx.decodeAudioData(b)); ready.set(sound, buffer) }
    buffer.then((b) => {
      const source = ctx.createBufferSource()
      const gain = ctx.createGain()
      gain.gain.value = 0.6
      source.buffer = b
      source.connect(gain).connect(ctx.destination)
      source.start()
    }).catch(() => ready.delete(sound))
  } catch { /* no sound is no trouble */ }
}
