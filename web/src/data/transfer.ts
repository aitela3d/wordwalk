import { toEvent } from '../core/event'
import type { StudySettings } from '../core/settings'
import type { Ev } from '../core/types'

/** The same file as Export on the Mac (WordwalkKit/Backup/ExportImport.swift). The sync key is never part of it. */
export function exportJson(events: readonly Ev[], settings: StudySettings, version: string, now = new Date()): string {
  return JSON.stringify({ format: 'wordwalk-export', version: 1, exportedAt: now.toISOString().replace(/\.\d+/, ''), appVersion: version, events, settings, myWords: [] })
}
export type ImportResult = { ok: true; events: Ev[] } | { ok: false; reason: 'notAnExport' | 'exportFromNewerVersion' | 'exportBroken' }
/** The whole file is checked first: one broken event rejects it. */
export function parseImport(text: string): ImportResult {
  let x: { format?: unknown; version?: unknown; events?: unknown } | null
  try { x = JSON.parse(text) as typeof x } catch { return { ok: false, reason: 'notAnExport' } }
  if (!x || x.format !== 'wordwalk-export' || typeof x.version !== 'number') return { ok: false, reason: 'notAnExport' }
  if (x.version > 1) return { ok: false, reason: 'exportFromNewerVersion' }
  if (!Array.isArray(x.events)) return { ok: false, reason: 'notAnExport' }
  const events = x.events.map((e) => toEvent(e))
  return events.every((e) => e !== null) ? { ok: true, events } : { ok: false, reason: 'exportBroken' }
}

/** Returns false when the user changed their mind. */
export async function saveFile(name: string, content: string, type: string): Promise<boolean> {
  const file = new File([content], name, { type })
  // An app on the iPhone Home Screen cannot download, but it can share to Files.
  if (matchMedia('(pointer: coarse)').matches && navigator.canShare?.({ files: [file] })) {
    try { await navigator.share({ files: [file] }); return true } catch (e) { if ((e as Error).name === 'AbortError') return false }
  }
  const url = URL.createObjectURL(file)
  const a = document.createElement('a')
  a.href = url
  a.download = name
  a.click()
  setTimeout(() => URL.revokeObjectURL(url), 10_000)
  return true
}
