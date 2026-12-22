import { useSyncExternalStore } from 'react'
import { log } from '../store'
import { PASSING, SyncEngine, needsUser } from './engine'

export const sync = new SyncEngine(log)
const QUIET = 60_000
const REREAD = 20_000
const WHILE_OPEN = 300_000
let idle: ReturnType<typeof setTimeout> | undefined
let retry: ReturnType<typeof setTimeout> | undefined
let lastPull = 0

let news = () => {}
async function full(force = false) {
  lastPull = Date.now()
  const known = log.size
  const mine = await locked(() => sync.sync({ force }))
  if (log.size > known) news()
  if (!mine && sync.waiting) soon()
  planRetry()
}
/** After a trouble that passes by itself the next attempt comes without the user. */
function planRetry() {
  clearTimeout(retry)
  const { error } = sync.status
  if (sync.connected && error && PASSING.includes(error)) retry = setTimeout(() => void full(), Math.max(1000, sync.retryAt - Date.now() + 500))
}
function soon() {
  clearTimeout(idle)
  idle = setTimeout(() => void full(), QUIET)
}
/** Two open tabs must not send the same file at once. Returns false if another tab is busy with it. */
async function locked(job: () => Promise<unknown>): Promise<boolean> {
  if (!navigator.locks) { await job(); return true }
  return navigator.locks.request('wordwalk-sync', { ifAvailable: true }, async (l) => { if (l) await job(); return !!l })
}

function leave() {
  clearTimeout(idle)
  if (sync.waiting) void locked(() => sync.sync({ pushOnly: true })).then(planRetry)
}
function comeBack() { if (Date.now() - lastPull > REREAD) void full() }

export async function startSync(onNew: () => void) {
  news = onNew
  await sync.init()
  log.onLocalChange = soon
  document.addEventListener('visibilitychange', () => { if (document.visibilityState === 'hidden') leave(); else comeBack() })
  window.addEventListener('online', () => void full(true))
  // An app that simply stays open must also see what was done on the other device.
  setInterval(() => { if (document.visibilityState === 'visible' && !needsUser(sync.status.error)) void full() }, WHILE_OPEN)
  void full()
}
export const syncNow = () => full(true)
/** After a session or a test: the other device should see it at once. */
export const syncSoon = () => { if (sync.connected && sync.waiting) { clearTimeout(idle); idle = setTimeout(() => void full(), 1500) } }
export const useSync = () => useSyncExternalStore(sync.subscribe, () => sync.status)
