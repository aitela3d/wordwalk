import { useSyncExternalStore } from 'react'
import { isIOS } from './platform'
import { getPrefs } from './prefs'

/** The voices of the phone itself: nothing is sent anywhere. */
export interface Voice { id: string; name: string; quality: number }

/** Joke voices and the old robotic ones: useless for learning pronunciation (D-050). */
const robotic = (id: string) => /^com\.apple\.(speech\.synthesis\.voice|eloquence)\./.test(id)
const superCompact = (id: string) => id.includes('.super-compact.')
const quality = (id: string) => (/premium/i.test(id) ? 3 : /enhanced/i.test(id) ? 2 : 1)
/** The voices worth offering, best first, without a second, poorer copy of the same voice (WordwalkKit SpeechVoice). */
export function rank(installed: readonly { voiceURI: string; name: string; lang: string }[]): Voice[] {
  const all = installed.filter((v) => v.lang.replace('_', '-') === 'en-US' && !robotic(v.voiceURI)).map((v) => ({ id: v.voiceURI, name: v.name, quality: quality(v.voiceURI) }))
    .sort((a, b) => b.quality - a.quality || Number(superCompact(a.id)) - Number(superCompact(b.id)) || (a.name < b.name ? -1 : a.name > b.name ? 1 : 0))
  return all.filter((v) => !superCompact(v.id) || !all.some((x) => x.name === v.name && !superCompact(x.id)))
}

const synth = typeof speechSynthesis === 'undefined' ? null : speechSynthesis
let voices: Voice[] = []
const subs = new Set<() => void>()
function read() {
  const next = rank(synth?.getVoices() ?? [])
  if (JSON.stringify(next) === JSON.stringify(voices)) return
  voices = next
  subs.forEach((f) => f())
}
read()
// The list arrives later than the page, and changes when a voice is downloaded.
synth?.addEventListener?.('voiceschanged', read)
if (typeof document !== 'undefined') document.addEventListener('visibilitychange', () => { if (document.visibilityState === 'visible') read() })
export const useVoices = () => useSyncExternalStore((f) => (subs.add(f), () => subs.delete(f)), () => voices)

export const canSpeak = () => { if (!voices.length) read(); return voices.length > 0 }
/**
 * Safari hides downloaded voices from web pages, but an utterance without a voice is spoken by the one chosen in the
 * settings of the iPhone, and that can be a downloaded one (D-053). So on the iPhone no voice is ever named.
 */
export const systemVoice = isIOS
const chosen = () => { if (systemVoice()) return undefined; const id = getPrefs().voice; const v = voices.find((x) => x.id === id) ?? voices[0]; return v && synth?.getVoices().find((x) => x.voiceURI === v.id) }

function utterance(text: string) {
  const u = new SpeechSynthesisUtterance(text)
  const voice = chosen()
  if (voice) u.voice = voice
  u.lang = 'en-US'
  u.rate = getPrefs().slow ? 0.75 : 1
  return u
}
/** Kept while it sounds: Safari forgets an utterance nobody holds and never tells its end. */
let held: SpeechSynthesisUtterance[] = []
export function hush() { story.end(); if (synth?.speaking || synth?.pending) synth.cancel() }
export function speak(text: string) {
  if (!synth || !canSpeak()) return
  hush()
  // After the phone was locked the speech can stay paused.
  synth.resume()
  held = [utterance(text)]
  synth.speak(held[0]!)
}

/** Reads a story sentence by sentence and tells what is being spoken. */
class StorySpeech {
  sentence: number | null = null
  word: number | null = null
  paused = false
  rev = 0
  private listeners = new Set<() => void>()
  subscribe = (f: () => void) => { this.listeners.add(f); return () => { this.listeners.delete(f) } }
  private emit() { this.rev++; this.listeners.forEach((f) => f()) }
  get active() { return this.sentence !== null }

  play(lines: readonly string[], from = 0) {
    if (!synth || !canSpeak()) return
    hush()
    synth.resume()
    const mine = lines.slice(from).map(utterance)
    held = mine
    mine.forEach((u, i) => {
      const now = () => held === mine
      u.onstart = () => { if (now()) { this.sentence = from + i; this.word = null; this.emit() } }
      u.onboundary = (e) => { if (now() && e.name !== 'sentence') { this.sentence = from + i; this.word = e.charIndex; this.emit() } }
      u.onend = () => { if (now() && i === mine.length - 1) this.end() }
      synth.speak(u)
    })
    this.sentence = from
    this.word = null
    this.paused = false
    this.emit()
  }
  toggle() {
    if (!this.active) return
    if (this.paused) synth?.resume(); else synth?.pause()
    this.paused = !this.paused
    this.emit()
  }
  end() {
    if (!this.active) return
    held = []
    this.sentence = this.word = null
    this.paused = false
    this.emit()
  }
}
export const story = new StorySpeech()
export function useStorySpeech() { useSyncExternalStore(story.subscribe, () => story.rev); return story }
