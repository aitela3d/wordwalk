import 'fake-indexeddb/auto'
import { describe, expect, it } from 'vitest'
import { Learner } from '../src/core/learner'
import { settingsOf } from '../src/core/settings'
import type { Ev } from '../src/core/types'
import { exportJson, parseImport } from '../src/data/transfer'
import { IdbBackend, MemoryBackend, type Backend } from '../src/store/backend'
import { EventLog, NewerDataError } from '../src/store/log'
import { fixture } from './content'

const open = async (back: Backend = new MemoryBackend(), now?: () => number) => { const log = new EventLog(back, now); await log.init(); return log }
const answer = (log: EventLog, item: string, grade = 3) => log.add('review.graded', [{ item, grade, exercise: 'cloze', ms: 900 }])
const look = (l: Learner) => JSON.stringify([[...l.cards].sort(([a], [b]) => (a < b ? -1 : 1)), [...l.days].sort(([a], [b]) => a - b), l.settings, l.openedChests])

let n = 0
describe.each<[string, () => () => Backend]>([
  ['browser', () => { const name = `t${n++}`; return () => new IdbBackend(name) }],
  ['memory', () => { const b = new MemoryBackend(); return () => b }],
])('storage: %s', (_, kind) => {
  it('keeps everything after a restart', async () => {
    const make = kind()
    const a = await open(make())
    answer(a, 'w.go'); answer(a, 'w.go')
    a.add('myword.added', [{ id: 'my.fir', en: 'fir', ru: 'ель' }])
    expect(await a.flush()).toBe(true)
    const b = await open(make())
    expect(b.deviceId).toBe(a.deviceId)
    expect(b.all()).toEqual(a.all())
    expect(look(b.learner)).toBe(look(a.learner))
    expect(b.learner.cards.get('w.go')).toMatchObject({ reps: 2 })
  })
  it('wipe clears the data and becomes a new device', async () => {
    const make = kind()
    const a = await open(make())
    const id = a.deviceId
    answer(a, 'w.go')
    await a.wipe()
    expect(a.learner.cards.size).toBe(0)
    const b = await open(make())
    expect([b.size, b.files.size]).toEqual([0, 0])
    expect(b.deviceId).not.toBe(id)
  })
})

describe('the log', () => {
  it('a failed write is kept and repeated', async () => {
    const back = new MemoryBackend()
    const log = await open(back)
    await log.flush()
    back.fail = true
    answer(log, 'w.go')
    expect(await log.flush()).toBe(false)
    expect(log.saveError).toBe(true)
    answer(log, 'w.see')
    back.fail = false
    expect(await log.flush()).toBe(true)
    expect([log.saveError, back.events.size]).toEqual([false, 2])
  })
  it('does not touch data of a newer version', async () => {
    const back = new MemoryBackend()
    back.kv = { schema: 99 }
    await expect(new EventLog(back).init()).rejects.toBeInstanceOf(NewerDataError)
    expect(back.kv).toEqual({ schema: 99 })
  })
  it('times on one device always grow, even with a slow clock', async () => {
    let now = 1_800_000_000_000
    const log = await open(new MemoryBackend(), () => now)
    answer(log, 'w.a')
    now -= 5000
    log.add('item.queued', [{ item: 'w.b' }, { item: 'w.c' }])
    expect(log.all().map((e) => e.ts - 1_800_000_000_000)).toEqual([0, 1, 2])
    expect(log.all()[0]!.uuid).toMatch(/^[\dA-F-]{36}$/)
  })
  it('counts the same, whatever the order of arrival', async () => {
    const history = fixture<Ev[]>('history')
    const whole = await open()
    expect(whole.merge(history)).toBe(history.length)
    const parts = await open()
    for (let i = 0; i < history.length; i += 97) parts.merge([...history.slice(i, i + 97), ...history.slice(0, 5)])
    expect(look(parts.learner)).toBe(look(whole.learner))
    expect(parts.merge(history)).toBe(0)
    let events = 0
    for (const count of whole.files.values()) events += count
    expect(events).toBe(history.length)
  })
  it('an export comes back whole, twice changes nothing; the Mac file is read', async () => {
    const log = await open()
    log.merge(fixture<Ev[]>('history'))
    answer(log, 'w.go')
    const file = exportJson(log.all(), settingsOf(log.all()), '1.1.0')
    const before = look(log.learner)
    await log.wipe()
    const r = parseImport(file)
    expect(r.ok && log.merge(r.events)).toBe(fixture<Ev[]>('history').length + 1)
    expect(look(log.learner)).toBe(before)
    expect(r.ok && log.merge(r.events)).toBe(0)
  })
  it('refuses files that are not ours, are newer or damaged', () => {
    const file = (x: object) => parseImport(JSON.stringify({ format: 'wordwalk-export', version: 1, events: [], ...x }))
    const event = { uuid: '0F1E2D3C-0000-4000-8000-000000000001', ts: 1, tz: 0, type: 'x', payload: {}, device: 'd' }
    expect(file({ events: [event] })).toMatchObject({ ok: true })
    for (const bad of [parseImport('{'), parseImport('null'), file({ format: 'latent' })]) expect(bad).toEqual({ ok: false, reason: 'notAnExport' })
    expect(file({ version: 2 })).toEqual({ ok: false, reason: 'exportFromNewerVersion' })
    for (const x of [{ uuid: 'no' }, { ts: 0 }, { ts: 1.5 }, { type: ' ' }, { tz: 99999 }, { device: 1 }]) expect(file({ events: [event, { ...event, ...x }] })).toEqual({ ok: false, reason: 'exportBroken' })
  })
})
