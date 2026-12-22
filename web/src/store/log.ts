import { tzNow } from '../core/day'
import { toEvent } from '../core/event'
import { Learner } from '../core/learner'
import { before, type Ev } from '../core/types'
import { uuid } from '../platform'
import { pathOf } from '../sync/files'
import type { Backend, KV } from './backend'

const SCHEMA = 1
export class NewerDataError extends Error {}
const newId = () => uuid().toUpperCase()

/**
 * The append-only log of everything the learner did, kept in memory and written through to the disk.
 * All progress is counted from it, so events of two devices simply add up.
 */
export class EventLog {
  private events = new Map<string, Ev>()
  private last: Ev | undefined
  private counts = new Map<string, number>()
  private kv: KV = {}
  private subs = new Set<() => void>()
  private pending = new Map<string, Ev>()
  private pendingKv: KV = {}
  private writing: Promise<void> | null = null
  private retry: ReturnType<typeof setTimeout> | undefined
  private channel: BroadcastChannel | null = null
  private lastTs = 0
  learner = new Learner()
  deviceId = ''
  saveError = false
  /** Grows with every change of what can be seen. */
  rev = 0
  /** Called after the learner does something here (not after a merge). */
  onLocalChange: (() => void) | null = null

  constructor(readonly backend: Backend, private now: () => number = Date.now) {}

  async init(channel?: string): Promise<void> {
    const loaded = await this.backend.load()
    this.kv = loaded.kv
    if (typeof this.kv.schema === 'number' && this.kv.schema > SCHEMA) throw new NewerDataError()
    for (const e of loaded.events) this.hold(e)
    this.replay()
    this.deviceId = typeof this.kv.deviceId === 'string' ? this.kv.deviceId : newId()
    if (this.kv.deviceId !== this.deviceId || this.kv.schema !== SCHEMA) this.setKv({ deviceId: this.deviceId, schema: SCHEMA })
    if (channel && typeof BroadcastChannel !== 'undefined') {
      this.channel = new BroadcastChannel(channel)
      this.channel.onmessage = (m: MessageEvent<{ events?: unknown[]; reload?: boolean }>) => {
        if (m.data.reload) location.reload()
        else this.take((m.data.events ?? []).flatMap((x) => toEvent(x) ?? []), false)
      }
    }
    this.bump()
  }

  /* ---- Reading ---- */

  subscribe = (f: () => void) => { this.subs.add(f); return () => { this.subs.delete(f) } }
  get size() { return this.events.size }
  all(): Ev[] { return [...this.events.values()].sort(before) }
  /** How many events belong to each file of the sync copy. */
  get files(): ReadonlyMap<string, number> { return this.counts }
  inFile(path: string): Ev[] { return [...this.events.values()].filter((e) => pathOf(e) === path).sort(before) }
  getKv<T>(key: string): T | undefined { return this.kv[key] as T | undefined }

  /* ---- Writing ---- */

  /** Records what happened now. Times on one device always grow, so the order is never lost. */
  add(type: string, payloads: readonly object[]): void {
    if (!payloads.length) return
    const now = this.now()
    const events = payloads.map((payload): Ev => {
      this.lastTs = Math.max(now, this.lastTs + 1)
      return { uuid: newId(), ts: this.lastTs, tz: tzNow(now), type, payload, device: this.deviceId }
    })
    this.take(events, true)
    this.onLocalChange?.()
  }
  /** Takes events of another device or a file. Returns how many of them were new. */
  merge(incoming: readonly Ev[]): number { return this.take(incoming, true) }

  private take(incoming: readonly Ev[], save: boolean): number {
    const news: Ev[] = []
    for (const e of incoming) if (!this.events.has(e.uuid)) { this.hold(e); news.push(e) }
    if (!news.length) return 0
    news.sort(before)
    // Usually everything new is also the latest; otherwise the whole history is counted again.
    if (!this.last || before(this.last, news[0]!) < 0) for (const e of news) { this.learner.apply(e); this.last = e }
    else this.replay()
    if (save) {
      for (const e of news) this.pending.set(e.uuid, e)
      this.channel?.postMessage({ events: news })
      this.schedule()
    }
    this.bump()
    return news.length
  }
  private hold(e: Ev) {
    this.events.set(e.uuid, e)
    const path = pathOf(e)
    this.counts.set(path, (this.counts.get(path) ?? 0) + 1)
  }
  private replay() { const all = this.all(); this.learner = new Learner(all); this.last = all.at(-1) }

  setKv(kv: KV) {
    for (const [k, v] of Object.entries(kv)) { if (v === undefined) delete this.kv[k]; else this.kv[k] = v; this.pendingKv[k] = v }
    this.schedule()
  }
  private bump() { this.rev++; this.subs.forEach((f) => f()) }

  /* ---- The disk: starts at once, never drops anything that failed to save ---- */

  private get waiting() { return this.pending.size > 0 || Object.keys(this.pendingKv).length > 0 }
  private schedule() {
    if (this.writing || !this.waiting) return
    this.writing = this.drain().then((ok) => { this.writing = null; if (ok) this.schedule() })
  }
  private async drain(): Promise<boolean> {
    while (this.waiting) {
      const events = this.pending
      const kv = this.pendingKv
      this.pending = new Map()
      this.pendingKv = {}
      try {
        await this.backend.save([...events.values()], kv)
        if (this.saveError) { this.saveError = false; this.bump() }
      } catch {
        this.pending = new Map([...events, ...this.pending])
        this.pendingKv = { ...kv, ...this.pendingKv }
        this.saveError = true
        this.bump()
        clearTimeout(this.retry)
        this.retry = setTimeout(() => this.schedule(), 3000)
        return false
      }
    }
    return true
  }
  /** Resolves when everything is on disk; false when the attempt failed and will be repeated. */
  async flush(): Promise<boolean> {
    for (let i = 0; (i < 2 && this.waiting) || this.writing; i++) {
      this.schedule()
      while (this.writing) await this.writing
    }
    return !this.waiting
  }

  /** Clears this device. It comes back as a new one, so nothing in the sync copy is touched. */
  async wipe(): Promise<void> {
    await this.flush()
    await this.backend.wipe()
    this.events.clear()
    this.counts.clear()
    this.pending.clear()
    this.kv = {}
    this.pendingKv = {}
    this.deviceId = newId()
    this.setKv({ deviceId: this.deviceId, schema: SCHEMA })
    this.replay()
    this.channel?.postMessage({ reload: true })
    this.bump()
    await this.flush()
  }
}
