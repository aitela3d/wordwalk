import type { EventLog } from '../store/log'
import { FILE, decodeWeek, encodeWeek, pathOf } from './files'

export const REPO_NAME = 'wordwalk-data'
export const API = 'https://api.github.com'

export type SyncError = 'token' | 'access' | 'no-repo' | 'public' | 'limit' | 'offline' | 'server' | 'conflict' | 'storage' | 'newer'
export class SyncFail extends Error {
  constructor(readonly code: SyncError, readonly retryAt = 0) { super(code) }
}
/** Sync was turned off or got another key while a run was under way: that run must not write anything more. */
class Stale extends Error {}
/** Troubles that pass by themselves. */
export const PASSING: readonly SyncError[] = ['offline', 'limit', 'server', 'conflict']
/** Troubles that stay until the user does something. */
export const needsUser = (e: SyncError | null) => e !== null && !PASSING.includes(e)
export interface SyncStatus { state: 'off' | 'idle' | 'busy' | 'error'; error: SyncError | null; lastSync: number | null }

interface Meta { repo: string; branch: string; etag: string | null; 
  /** What this device has read or written: the version of every file and how many events it holds. */
  shas: Record<string, string>; counts: Record<string, number>; lastSync: number | null
}

const HOUR = 3_600_000

export function toBase64(text: string): string {
  const bytes = new TextEncoder().encode(text)
  let bin = ''
  for (let i = 0; i < bytes.length; i += 0x8000) bin += String.fromCharCode(...bytes.subarray(i, i + 0x8000))
  return btoa(bin)
}

/**
 * The log only grows, so sync is a union. After reading a file this device knows everything in it; a file is
 * written only when this device knows more events of it, and only over the version that was read. So nothing
 * can be lost: not after a restored copy, not after an import, not when two devices write at one moment.
 * The key goes only into the Authorization header: never into addresses, messages or logs.
 */
export class SyncEngine {
  status: SyncStatus = { state: 'off', error: null, lastSync: null }
  private token: string | null = null
  private running: Promise<boolean> | null = null
  private subs = new Set<() => void>()
  private epoch = 0
  private fails = 0
  retryAt = 0
  private checkedAt = -Infinity

  constructor(
    private log: EventLog,
    private net: typeof fetch = (...a) => fetch(...a),
    private now: () => number = Date.now,
    private pause: (ms: number) => Promise<void> = (ms) => new Promise((r) => setTimeout(r, ms)),
  ) {}

  subscribe = (f: () => void) => { this.subs.add(f); return () => { this.subs.delete(f) } }
  private set(p: Partial<SyncStatus>) { this.status = { ...this.status, ...p }; this.subs.forEach((f) => f()) }
  private get meta(): Meta | undefined { return this.log.getKv<Meta>('sync') }
  private saveMeta(p: Partial<Meta>) { this.log.setKv({ sync: { ...this.meta!, ...p } }) }
  /** Something here is not in the repository yet. */
  get waiting() { return this.unsent().length > 0 }
  get connected() { return this.token !== null && !!this.meta }
  get repo() { return this.meta?.repo ?? null }

  async init(): Promise<void> {
    if (!this.meta) return
    this.recheck()
    await this.readKey()
  }

  private async readKey(): Promise<void> {
    const epoch = this.epoch
    let token: string | null = null
    try { token = await this.log.backend.getToken() } catch { /* told below as a missing key */ }
    if (epoch !== this.epoch || !this.meta) return // another key was pasted meanwhile
    this.token = token
    this.set({ ...(token ? { state: 'idle', error: null } : { state: 'error', error: 'token' }), lastSync: this.meta.lastSync })
  }

  /** Checks the key, finds the private repository of its owner and remembers both. */
  async connect(raw: string): Promise<SyncError | null> {
    const token = raw.trim()
    if (!/^[\x21-\x7e]{20,300}$/.test(token)) return 'token'
    try {
      const user = (await (await this.call('GET', '/user', { token })).json()) as { login: string }
      const res = await this.call('GET', `/repos/${encodeURIComponent(user.login)}/${REPO_NAME}`, { token, allow: [404, 403] })
      if (!res.ok) throw new SyncFail('no-repo')
      const repo = (await res.json()) as { full_name: string; private: boolean; default_branch: string }
      if (!repo.private) throw new SyncFail('public')
      // A copy of everything on this device before anything from outside is mixed in.
      try { await this.log.flush(); await this.log.backend.backup('before-sync'); await this.log.backend.setToken(token) } catch { throw new SyncFail('storage') }
      this.restart()
      this.token = token
      if (this.meta?.repo === repo.full_name) this.saveMeta({ branch: repo.default_branch, etag: null })
      else {
        this.log.setKv({ sync: { repo: repo.full_name, branch: repo.default_branch, etag: null, shas: {}, counts: {}, lastSync: null } satisfies Meta })
      }
      this.set({ state: 'idle', error: null, lastSync: this.meta?.lastSync ?? null })
      return null
    } catch (e) {
      return e instanceof SyncFail ? e.code : 'server'
    }
  }

  /** Whatever is still running belongs to the past from now on. */
  private restart() { this.checkedAt = -Infinity; this.epoch++; this.running = null; this.retryAt = 0; this.fails = 0 }

  async disconnect(): Promise<void> {
    this.restart()
    this.token = null
    await this.log.backend.setToken(null).catch(() => {})
    this.log.setKv({ sync: undefined })
    this.set({ state: 'off', error: null, lastSync: null })
  }

  /** Pull, then push. With pushOnly the reading is skipped: used while the app is closing. */
  sync(opts: { pushOnly?: boolean; force?: boolean } = {}): Promise<boolean> {
    if (this.running) return this.running
    if (!this.connected || (!opts.force && this.now() < this.retryAt) || (opts.pushOnly && needsUser(this.status.error))) return Promise.resolve(false)
    const run: Promise<boolean> = this.run(!!opts.pushOnly).finally(() => { if (this.running === run) this.running = null })
    this.running = run
    return run
  }

  private async run(pushOnly: boolean): Promise<boolean> {
    const epoch = this.epoch
    const alive = () => { if (epoch !== this.epoch) throw new Stale() }
    this.set({ state: 'busy' })
    try {
      this.recheck()
      if (!pushOnly) await this.pull(alive)
      for (let attempt = 0; ; attempt++) {
        try { await this.push(alive); break } catch (e) {
          if (!(e instanceof SyncFail) || e.code !== 'conflict' || attempt >= 3) throw e
          // Another device wrote at the same moment: read again and repeat.
          await this.pause(300 * 2 ** attempt)
          alive()
          await this.pull(alive, true)
        }
      }
      const lastSync = this.now()
      this.saveMeta({ lastSync })
      this.retryAt = 0
      this.fails = 0
      this.set({ state: 'idle', error: null, lastSync })
      return true
    } catch (e) {
      if (epoch !== this.epoch) return false
      const fail = e instanceof SyncFail ? e : new SyncFail('server')
      // 2, 4, 8… minutes, at most half an hour.
      this.retryAt = fail.retryAt || this.now() + (fail.code === 'offline' ? 15_000 : Math.min(1_800_000, 120_000 * 2 ** this.fails++))
      if (this.meta) this.set({ state: 'error', error: fail.code })
      return false
    }
  }

  private async pull(alive: () => void, fresh = false): Promise<void> {
    const m = this.meta!
    // The repository could have been opened to everybody since the key was pasted.
    if (this.now() - this.checkedAt > HOUR) {
      const repo = (await (await this.call('GET', `/repos/${m.repo}`)).json()) as { private: boolean }
      alive()
      if (repo.private !== true) throw new SyncFail('public')
      this.checkedAt = this.now()
    }
    const res = await this.call('GET', `/repos/${m.repo}/git/trees/${encodeURIComponent(m.branch)}?recursive=1`, {
      headers: m.etag && !fresh ? { 'If-None-Match': m.etag } : {}, allow: [304, 404, 409],
    })
    alive()
    if (res.status === 304) return
    if (!res.ok) {
      // A repository without a single file answers 404 or 409. Make sure it is really still there.
      await this.call('GET', `/repos/${m.repo}`)
      alive()
      this.forget(() => true)
      return
    }
    const tree = (await res.json()) as { truncated?: boolean; tree: { path: string; type: string; sha: string }[] }
    alive()
    // Files that are gone (the repository was cleared or made anew) are sent again by whoever knows their events.
    if (!tree.truncated) { const present = new Set(tree.tree.map((f) => f.path)); this.forget((path) => !present.has(path)) }
    let newerSeen = false
    for (const f of tree.tree) {
      if (f.type !== 'blob' || !FILE.test(f.path) || this.meta!.shas[f.path] === f.sha) continue
      const blob = await this.call('GET', `/repos/${m.repo}/git/blobs/${f.sha}`, { headers: { Accept: 'application/vnd.github.raw+json' } })
      const file = decodeWeek(await blob.text())
      alive()
      if (file.kind === 'newer') { newerSeen = true; continue }
      // A broken file must not stop the others; it is written anew if its events are known here.
      const events = file.kind === 'events' ? file.events : []
      this.log.merge(events)
      // The file counts as read only after its events are on disk.
      if (!(await this.log.flush())) throw new SyncFail('server')
      alive()
      const count = new Set(events.filter((e) => pathOf(e) === f.path).map((e) => e.uuid)).size
      this.saveMeta({ shas: { ...this.meta!.shas, [f.path]: f.sha }, counts: { ...this.meta!.counts, [f.path]: count } })
    }
    if (newerSeen) throw new SyncFail('newer')
    this.saveMeta({ etag: res.headers.get('etag') })
  }

  /**
   * Fewer events than were read once: the data here went back in time (an old copy was put back). Those files are
   * read again before they can be written. Done at the start, before new events could hide the difference.
   */
  private recheck() { this.forget((path) => (this.log.files.get(path) ?? 0) < (this.meta!.counts[path] ?? 0)) }

  private forget(which: (path: string) => boolean) {
    const { shas, counts } = this.meta!
    const gone = Object.keys(shas).filter(which)
    if (!gone.length) return
    const left = <T>(o: Record<string, T>) => Object.fromEntries(Object.entries(o).filter(([path]) => !gone.includes(path)))
    this.saveMeta({ shas: left(shas), counts: left(counts), etag: null })
  }

  /** Files of which more is known here than there, the newest week first. */
  private unsent(): string[] {
    const counts = this.meta?.counts
    if (!counts) return []
    const week = (path: string) => path.slice(-15)
    return [...this.log.files].filter(([path, n]) => n > (counts[path] ?? 0)).map(([path]) => path).sort((a, b) => (week(a) < week(b) ? 1 : week(a) > week(b) ? -1 : a < b ? -1 : 1))
  }

  private async push(alive: () => void): Promise<void> {
    for (const path of this.unsent()) {
      const events = this.log.inFile(path)
      const sha = this.meta!.shas[path]
      const body = JSON.stringify({ message: 'sync', content: toBase64(encodeWeek(events)), ...(sha ? { sha } : {}) })
      const res = await this.call('PUT', `/repos/${this.meta!.repo}/contents/${path}`, { body, allow: [409, 422] })
      alive()
      if (!res.ok) throw new SyncFail('conflict')
      const out = (await res.json()) as { content: { sha: string } }
      alive()
      this.saveMeta({ shas: { ...this.meta!.shas, [path]: out.content.sha }, counts: { ...this.meta!.counts, [path]: events.length } })
    }
  }

  private async call(method: string, path: string, o: { headers?: Record<string, string>; body?: string; allow?: number[]; token?: string } = {}): Promise<Response> {
    let res: Response
    try {
      res = await this.net(API + path, {
        method, cache: 'no-store', credentials: 'omit', referrerPolicy: 'no-referrer',
        // Small requests may finish even when the page is already closing.
        keepalive: !!o.body && o.body.length < 60_000,
        headers: { Accept: 'application/vnd.github+json', Authorization: `Bearer ${o.token ?? this.token}`, 'X-GitHub-Api-Version': '2022-11-28', ...o.headers },
        ...(o.body ? { body: o.body } : {}),
      })
    } catch { throw new SyncFail('offline') }
    if (res.ok) return res
    if (res.status === 401) throw new SyncFail('token')
    const wait = Number(res.headers.get('retry-after'))
    if (res.status === 429 || (res.status === 403 && (res.headers.get('x-ratelimit-remaining') === '0' || wait > 0))) {
      const reset = Number(res.headers.get('x-ratelimit-reset')) * 1000
      throw new SyncFail('limit', wait > 0 ? this.now() + wait * 1000 : reset > this.now() ? reset : this.now() + 60_000)
    }
    if (o.allow?.includes(res.status)) return res
    if (res.status === 403 || res.status === 404) throw new SyncFail('access')
    throw new SyncFail('server')
  }
}
