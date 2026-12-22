import { StrictMode } from 'react'
import { createRoot } from 'react-dom/client'
import { App } from './App'
import { loadContent, unlock, watchDay } from './model'
import { t, type Key } from './i18n'
import { applyLook, watchLook } from './prefs'
import { register } from './pwa'
import { log } from './store'
import { NewerDataError } from './store/log'
import { startSync } from './sync'
import './ui/styles.css'

applyLook()
watchLook()
const root = createRoot(document.getElementById('root')!)
const fail = (text: Key) => root.render(<div className="fatal"><div className="stack"><h1>{t('fatal.title')}</h1><p className="muted">{t(text)}</p><p><button type="button" className="btn primary" onClick={() => location.reload()}>{t('fatal.retry')}</button></p></div></div>)

async function start() {
  try {
    await Promise.all([log.init('wordwalk'), loadContent()])
  } catch (e) {
    // A waiting new version may be exactly what is needed.
    if (import.meta.env.PROD) register()
    return fail(e instanceof NewerDataError ? 'fatal.newer' : 'fatal.text')
  }
  watchDay()
  root.render(<StrictMode><App /></StrictMode>)
  // Answers of the other device can complete an award too.
  void startSync(unlock)
  // Asks the browser not to throw the progress away when space runs low.
  void navigator.storage?.persist?.().catch(() => false)
  if (import.meta.env.PROD) register()
}
void start()
