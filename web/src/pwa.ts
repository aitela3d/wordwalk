import { useSyncExternalStore } from 'react'
import { registerSW } from 'virtual:pwa-register'
import { t } from './i18n'
import { toast } from './ui/kit'

const HOUR = 3_600_000
let install: (() => void) | null = null
let offline = false
const subs = new Set<() => void>()
const emit = () => subs.forEach((f) => f())
const sub = (f: () => void) => { subs.add(f); return () => { subs.delete(f) } }
/** Not null while a new version is downloaded and waits: the settings offer it for as long as needed. */
export const useUpdate = () => useSyncExternalStore(sub, () => install)
/** Everything is on the device: the app opens without the network. */
export const useOffline = () => useSyncExternalStore(sub, () => offline)

export function register() {
  if (!('serviceWorker' in navigator)) return
  void navigator.serviceWorker.ready.then(() => { offline = true; emit() })
  // A new version waits until the user agrees or closes the app: a session is never interrupted.
  const update = registerSW({
    onNeedRefresh: () => {
      install = () => void update(true)
      emit()
      toast(t('app.update'), { label: t('app.updateGo'), run: install }, 60)
    },
    onRegisteredSW: (_url, reg) => {
      // An app on the Home Screen can live in memory for weeks without a single real start.
      let checked = Date.now()
      document.addEventListener('visibilitychange', () => {
        if (!reg || document.visibilityState !== 'visible' || Date.now() - checked < HOUR) return
        checked = Date.now()
        void reg.update().catch(() => {})
      })
    },
  })
}
