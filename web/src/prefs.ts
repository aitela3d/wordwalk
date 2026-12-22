import { useSyncExternalStore } from 'react'

export type Lang = 'ru' | 'en'
export type Theme = 'system' | 'light' | 'dark'
/** In the order they open: two are free, a chest on the Path opens each of the others. */
export const ACCENTS = ['sky', 'biscuit', 'honey', 'berry', 'mint', 'lavender'] as const
export type Accent = (typeof ACCENTS)[number]
export const FREE_ACCENTS = 2

/** Look and sound belong to a device and are not synced. */
export interface Prefs { lang: Lang; theme: Theme; accent: Accent; sounds: boolean; slow: boolean; voice: string | null; installHidden: boolean }
export const DEFAULT_PREFS: Prefs = { lang: 'ru', theme: 'dark', accent: 'sky', sounds: true, slow: false, voice: null, installHidden: false }
/** The page shares its address with other apps of the same owner, so every name of ours starts with "wordwalk". */
const KEY = 'wordwalk.prefs'

export function cleanPrefs(x: unknown): Prefs {
  const p = { ...DEFAULT_PREFS }
  if (!x || typeof x !== 'object') return p
  const o = x as Record<string, unknown>
  if (o.lang === 'en') p.lang = 'en'
  if (o.theme === 'light' || o.theme === 'system') p.theme = o.theme
  if (ACCENTS.includes(o.accent as Accent)) p.accent = o.accent as Accent
  if (o.sounds === false) p.sounds = false
  if (o.slow === true) p.slow = true
  if (typeof o.voice === 'string') p.voice = o.voice
  if (o.installHidden === true) p.installHidden = true
  return p
}
const read = (): unknown => { try { return JSON.parse(localStorage.getItem(KEY) ?? 'null') } catch { return null } }

let prefs = cleanPrefs(typeof localStorage === 'undefined' ? null : read())
const subs = new Set<() => void>()
export const getPrefs = (): Prefs => prefs
export function setPrefs(patch: Partial<Prefs>): void {
  prefs = cleanPrefs({ ...prefs, ...patch })
  try { localStorage.setItem(KEY, JSON.stringify(prefs)) } catch { /* a private window: keep for this visit */ }
  applyLook()
  subs.forEach((f) => f())
}
export const usePrefs = (): Prefs => useSyncExternalStore((f) => (subs.add(f), () => subs.delete(f)), getPrefs, getPrefs)

export function applyLook(): void {
  if (typeof document === 'undefined') return
  const d = document.documentElement
  const light = prefs.theme === 'light' || (prefs.theme === 'system' && matchMedia('(prefers-color-scheme: light)').matches)
  d.dataset.theme = light ? 'light' : 'dark'
  d.dataset.accent = prefs.accent
  d.lang = prefs.lang
  // The bar above the app follows the chosen theme.
  const color = getComputedStyle(d).getPropertyValue('--bg').trim()
  document.querySelector<HTMLMetaElement>('meta[name="theme-color"]')?.setAttribute('content', color || (light ? '#F4F4F6' : '#121316'))
}
export function watchLook() { matchMedia('(prefers-color-scheme: light)').addEventListener('change', applyLook) }
