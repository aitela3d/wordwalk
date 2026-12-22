import { toEvent } from '../core/event'
import type { Ev } from '../core/types'

/**
 * How events lie in the private repository: devices/<device>/<Monday of the week, UTC>.json.
 * The same rules are in WordwalkKit/Sync/SyncFiles.swift; tests/fixtures/sync.json proves it.
 */
export const VERSION = 1
export interface WeekFile { v: number; device: string; week: string; events: [string, number, number, string, unknown][] }
export const FILE = /^devices\/[\w-]{1,70}\/\d{4}-\d{2}-\d{2}\.json$/

const DAY = 86_400_000
export function weekOf(ts: number): string {
  const day = Math.floor(ts / DAY)
  return new Date((day - ((((day + 3) % 7) + 7) % 7)) * DAY).toISOString().slice(0, 10)
}
/** Device ids are UUIDs; anything else (an old import) gets a safe name. */
export function folderOf(device: string): string {
  if (/^[A-Za-z0-9_-]{1,64}$/.test(device)) return device
  let h = 0xcbf29ce484222325n
  for (const b of new TextEncoder().encode(device)) h = ((h ^ BigInt(b)) * 0x100000001b3n) & 0xffffffffffffffffn
  return `x-${h.toString(16).padStart(16, '0')}`
}
export const pathOf = (e: Ev) => `devices/${folderOf(e.device)}/${weekOf(e.ts)}.json`

/** The text of one file; the events must be in the order of time. */
export function encodeWeek(events: readonly Ev[]): string {
  const first = events[0]!
  return JSON.stringify({ v: VERSION, device: first.device, week: weekOf(first.ts), events: events.map((e) => [e.uuid, e.ts, e.tz, e.type, e.payload]) } satisfies WeekFile)
}
export type Decoded = { kind: 'events'; events: Ev[] } | { kind: 'newer' } | { kind: 'broken' }
export function decodeWeek(text: string): Decoded {
  let f: Partial<WeekFile> | null
  try { f = JSON.parse(text) as Partial<WeekFile> } catch { return { kind: 'broken' } }
  if (!f || typeof f !== 'object' || typeof f.v !== 'number') return { kind: 'broken' }
  if (f.v > VERSION) return { kind: 'newer' }
  if (typeof f.device !== 'string' || !Array.isArray(f.events)) return { kind: 'broken' }
  return { kind: 'events', events: f.events.flatMap((x) => (Array.isArray(x) ? toEvent({ uuid: x[0], ts: x[1], tz: x[2], type: x[3], payload: x[4] }, f.device) ?? [] : [])) }
}
