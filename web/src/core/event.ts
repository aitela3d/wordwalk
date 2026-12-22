import type { Ev } from './types'

const UUID = /^[\dA-F]{8}(-[\dA-F]{4}){3}-[\dA-F]{12}$/i
/** An event from a file or another device, checked like the import of the Mac app; null when it is broken. */
export function toEvent(x: unknown, device?: string): Ev | null {
  if (!x || typeof x !== 'object') return null
  const e = x as Partial<Ev>
  const type = typeof e.type === 'string' ? e.type.trim() : ''
  const dev = device ?? e.device
  if (typeof e.uuid !== 'string' || !UUID.test(e.uuid) || !type || type.length > 64 || typeof dev !== 'string') return null
  if (!Number.isSafeInteger(e.ts) || e.ts! <= 0 || e.ts! > 8e15 || !Number.isInteger(e.tz) || Math.abs(e.tz!) > 18 * 3600) return null
  return { uuid: e.uuid.toUpperCase(), ts: e.ts!, tz: e.tz!, type, payload: e.payload ?? null, device: dev }
}
