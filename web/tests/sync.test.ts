import { readFileSync } from 'node:fs'
import { describe, expect, it } from 'vitest'
import type { Learner } from '../src/core/learner'
import { before, type Ev } from '../src/core/types'
import { MemoryBackend } from '../src/store/backend'
import { EventLog } from '../src/store/log'
import { SyncEngine } from '../src/sync/engine'
import { decodeWeek, encodeWeek, folderOf, pathOf, weekOf } from '../src/sync/files'
import { FakeHub, KEY } from './hub'

const DAY = 86_400_000
let clock = Date.UTC(2026, 11, 20, 9) // a Sunday
const now = () => (clock += 10)
async function device(hub: FakeHub, back = new MemoryBackend()) {
  const log = new EventLog(back, now)
  await log.init()
  const sync = new SyncEngine(log, hub.fetch, now, async () => {})
  await sync.init()
  const answer = (item: string, grade = 3) => log.add('review.graded', [{ item, grade, exercise: 'typeEnglish', ms: 1000 }])
  return { log, sync, back, answer }
}
type Device = Awaited<ReturnType<typeof device>>
const uuids = (d: Device) => d.log.all().map((e) => e.uuid)
const inFiles = (hub: FakeHub) => [...hub.files.values()].flatMap((t) => (JSON.parse(t) as { events: [string, number, number, string, { item: string }][] }).events.map((e) => e[4].item)).sort()
const look = (l: Learner) => JSON.stringify([[...l.cards].sort(([a], [b]) => (a < b ? -1 : 1)), [...l.days], l.settings, l.totalReviews])
const same = (a: Device, b: Device) => { expect(uuids(a)).toEqual(uuids(b)); expect(look(a.log.learner)).toBe(look(b.log.learner)) }

describe('files', () => {
  it('names and contents are the same as those of the Mac app', () => {
    const swift = JSON.parse(readFileSync(new URL('./fixtures/sync.json', import.meta.url), 'utf8')) as { files: Record<string, unknown>; folders: Record<string, string>; weeks: Record<string, string> }
    const history = (JSON.parse(readFileSync(new URL('./fixtures/history.json', import.meta.url), 'utf8')) as Ev[]).sort(before)
    for (const [name, folder] of Object.entries(swift.folders)) expect(folderOf(name)).toBe(folder)
    for (const [ts, week] of Object.entries(swift.weeks)) expect(weekOf(Number(ts))).toBe(week)
    const files = Map.groupBy(history, pathOf)
    expect([...files.keys()].sort()).toEqual(Object.keys(swift.files).sort())
    for (const [path, events] of files) {
      expect(JSON.parse(encodeWeek(events))).toEqual(swift.files[path])
      expect(decodeWeek(JSON.stringify(swift.files[path]))).toEqual({ kind: 'events', events })
    }
  })
  it('a week starts on Monday, UTC', () => {
    expect([Date.UTC(2026, 11, 20, 23, 59), Date.UTC(2026, 11, 21), Date.UTC(1970, 0, 1), Date.UTC(1970, 0, 5)].map(weekOf)).toEqual(['2026-12-14', '2026-12-21', '1969-12-29', '1970-01-05'])
  })
  it('strange device names get a safe folder, the name itself is kept', () => {
    expect(folderOf('0F1E-abc_9')).toBe('0F1E-abc_9')
    expect(folderOf('../../мой mac')).toMatch(/^x-[\da-f]{16}$/)
    const e = { uuid: '0F1E2D3C-0000-4000-8000-000000000001', ts: clock, tz: 0, type: 'item.queued', payload: { item: 'w.a' }, device: 'мой mac' }
    expect(decodeWeek(encodeWeek([e]))).toEqual({ kind: 'events', events: [e] })
    expect(pathOf(e)).toMatch(/^devices\/x-[\da-f]{16}\/2026-12-14\.json$/)
  })
})

describe('sync', () => {
  it('two devices add up, each writes its own files', async () => {
    const hub = new FakeHub()
    const [a, b] = [await device(hub), await device(hub)]
    for (const w of ['w.go', 'w.see', 'w.be']) a.answer(w)
    a.log.add('myword.added', [{ id: 'my.fir', en: 'fir', ru: 'Ёлка 🎄' }])
    for (const w of ['w.come', 'w.go']) b.answer(w, 4)
    expect(await a.sync.connect(KEY)).toBeNull()
    expect(await b.sync.connect(` ${KEY}\n`)).toBeNull()
    expect(a.back.backups).toEqual(['before-sync'])
    expect(await a.sync.sync()).toBe(true)
    expect(await b.sync.sync()).toBe(true)
    expect(await a.sync.sync()).toBe(true)
    same(a, b)
    expect(b.log.learner.cards.get('w.go')).toMatchObject({ reps: 2 })
    expect(b.log.learner.myWords[0]!.ru).toBe('Ёлка 🎄')
    expect([...hub.files.keys()].sort()).toEqual([`devices/${a.log.deviceId}/2026-12-14.json`, `devices/${b.log.deviceId}/2026-12-14.json`].sort())
    expect([a.sync.waiting, b.sync.waiting]).toEqual([false, false])
  })
  it('days without a connection on both devices: one common history, a third device gets it whole', async () => {
    const hub = new FakeHub()
    const [a, b] = [await device(hub), await device(hub)]
    await a.sync.connect(KEY); await b.sync.connect(KEY)
    a.answer('w.go', 4)
    await a.sync.sync(); await b.sync.sync()
    for (const [d, grade] of [[b, 1], [a, 3], [b, 3], [a, 2], [b, 4]] as const) { clock += 3 * DAY; d.answer('w.go', grade); d.log.add('settings.changed', [{ key: 'newItemsPerDay', value: grade * 5 }]) }
    await a.sync.sync(); await b.sync.sync(); await a.sync.sync()
    same(a, b)
    expect(a.log.learner.settings.newItemsPerDay).toBe(20)
    const c = await device(hub)
    await c.sync.connect(KEY); await c.sync.sync()
    same(a, c)
    // Reading somebody's files must not make this device send them again.
    expect(c.sync.waiting).toBe(false)
  })
  it('nothing new: one conditional request and no writes', async () => {
    const hub = new FakeHub()
    const a = await device(hub)
    await a.sync.connect(KEY)
    a.answer('w.go')
    await a.sync.sync(); await a.sync.sync()
    hub.log = []
    await a.sync.sync()
    expect(hub.log).toEqual(['GET /repos/me/wordwalk-data/git/trees/main?recursive=1'])
  })
  it('only the changed week is sent', async () => {
    const hub = new FakeHub()
    const a = await device(hub)
    await a.sync.connect(KEY)
    a.answer('w.go'); clock += 8 * DAY; a.answer('w.see')
    await a.sync.sync()
    expect(hub.files.size).toBe(2)
    hub.log = []
    a.answer('w.be')
    await a.sync.sync()
    expect(hub.log.filter((x) => x.startsWith('PUT'))).toEqual([`PUT /repos/me/wordwalk-data/contents/devices/${a.log.deviceId}/${weekOf(clock)}.json`])
  })
  it('409 from a simultaneous write is repeated; two devices filling one file lose nothing', async () => {
    const hub = new FakeHub()
    const a = await device(hub)
    await a.sync.connect(KEY)
    a.answer('w.go')
    hub.next = { status: 409, on: /^PUT/, times: 2 }
    expect(await a.sync.sync()).toBe(true)
    expect(hub.files.size).toBe(1)
    // The Mac's backup was imported on both: both now send files of a third device.
    const old = await device(hub)
    old.answer('w.one'); clock += 60_000; old.answer('w.two')
    const [x, y] = [await device(hub), await device(hub)]
    await x.sync.connect(KEY); await y.sync.connect(KEY)
    x.log.merge(old.log.all().slice(0, 1)); y.log.merge(old.log.all())
    hub.beforePut = () => { hub.beforePut = null; hub.files.set(pathOf(old.log.all()[0]!), encodeWeek(old.log.all().slice(0, 1))) }
    expect(await y.sync.sync()).toBe(true)
    expect(await x.sync.sync()).toBe(true)
    expect(inFiles(hub)).toEqual(['w.go', 'w.one', 'w.two'])
    same(x, y)
  })
  it('own file changed behind our back (a restored copy): read first, nothing lost', async () => {
    const hub = new FakeHub()
    const a = await device(hub)
    await a.sync.connect(KEY)
    a.answer('w.one')
    await a.sync.sync(); await a.log.flush()
    const old = { events: new Map(a.back.events), kv: structuredClone(a.back.kv) }
    a.answer('w.two')
    await a.sync.sync()
    const a2 = await device(hub, Object.assign(new MemoryBackend(), old, { token: KEY }))
    a2.answer('w.three')
    expect(await a2.sync.sync({ pushOnly: true })).toBe(true)
    expect(inFiles(hub)).toEqual(['w.one', 'w.three', 'w.two'])
  })
  it('events rolled back on disk: everything is read again before a shorter file could replace the full one', async () => {
    const hub = new FakeHub()
    const a = await device(hub)
    await a.sync.connect(KEY)
    a.answer('w.one'); await a.sync.sync(); await a.log.flush()
    const old = new Map(a.back.events)
    a.answer('w.two'); a.answer('w.three')
    await a.sync.sync(); await a.log.flush()
    a.back.events = old
    for (const pushOnly of [true, false]) {
      const a2 = await device(hub, a.back)
      a2.answer(`w.four${pushOnly}`)
      await a2.sync.sync({ pushOnly })
      expect(inFiles(hub)).toEqual(expect.arrayContaining(['w.one', 'w.two', 'w.three']))
    }
    expect(inFiles(hub)).toEqual(['w.fourfalse', 'w.fourtrue', 'w.one', 'w.three', 'w.two'])
  })
  it('a wrong or expired key: clear message, data and queue stay', async () => {
    const hub = new FakeHub()
    const a = await device(hub)
    expect(await a.sync.connect('nope')).toBe('token')
    expect(await a.sync.connect('wrong-key-000000000000000')).toBe('token')
    expect([a.sync.connected, a.back.token]).toEqual([false, null])
    await a.sync.connect(KEY)
    a.answer('w.one')
    hub.key = 'other'
    expect(await a.sync.sync()).toBe(false)
    expect(a.sync.status).toMatchObject({ state: 'error', error: 'token' })
    expect(a.sync.waiting).toBe(true)
    hub.key = KEY
    expect(await a.sync.sync({ force: true })).toBe(true)
    expect([a.sync.status.error, a.sync.waiting]).toEqual([null, false])
  })
  it('refuses a public or missing repository and sends nothing', async () => {
    const hub = new FakeHub()
    const a = await device(hub)
    a.answer('w.one')
    hub.private = false
    expect(await a.sync.connect(KEY)).toBe('public')
    hub.private = true; hub.exists = false
    expect(await a.sync.connect(KEY)).toBe('no-repo')
    expect(await a.sync.sync({ force: true })).toBe(false)
    expect(hub.files.size).toBe(0)
  })
  it('a repository opened to everybody later is noticed within the hour and gets nothing more', async () => {
    const hub = new FakeHub()
    const a = await device(hub)
    await a.sync.connect(KEY)
    expect(await a.sync.sync()).toBe(true)
    hub.private = false
    clock += 3_700_000
    a.answer('w.one')
    expect(await a.sync.sync()).toBe(false)
    expect(a.sync.status.error).toBe('public')
    expect(await a.sync.sync({ pushOnly: true, force: true })).toBe(false)
    expect(hub.files.size).toBe(0)
    hub.private = true
    expect(await a.sync.sync({ force: true })).toBe(true)
    expect(inFiles(hub)).toEqual(['w.one'])
  })
  it('limit, no rights, server trouble, no network: waits and does not hammer the server', async () => {
    const hub = new FakeHub()
    const a = await device(hub)
    await a.sync.connect(KEY)
    a.answer('w.one')
    const reset = Math.floor(clock / 1000) + 600
    const cases: [NonNullable<FakeHub['next']>, string][] = [
      [{ status: 403, headers: { 'x-ratelimit-remaining': '0', 'x-ratelimit-reset': String(reset) } }, 'limit'],
      [{ status: 429, headers: { 'retry-after': '30' } }, 'limit'], [{ status: 403, on: /^PUT/ }, 'access'], [{ status: 500 }, 'server'],
    ]
    for (const [next, code] of cases) {
      hub.next = next
      expect(await a.sync.sync({ force: true })).toBe(false)
      expect(a.sync.status.error).toBe(code)
      hub.log = []
      expect(await a.sync.sync()).toBe(false)
      expect(hub.log).toEqual([])
    }
    hub.offline = true
    await a.sync.sync({ force: true })
    expect(a.sync.status.error).toBe('offline')
    hub.offline = false
    expect(await a.sync.sync({ force: true })).toBe(true)
    expect(a.sync.waiting).toBe(false)
  })
  it('the queue survives a restart; an answer given while sending is not lost', async () => {
    const hub = new FakeHub()
    const a = await device(hub)
    await a.sync.connect(KEY)
    hub.offline = true
    a.answer('w.one')
    await a.sync.sync(); await a.log.flush()
    hub.offline = false
    const again = await device(hub, a.back)
    hub.beforePut = () => { hub.beforePut = null; again.answer('w.two') }
    expect(await again.sync.sync()).toBe(true)
    expect(again.sync.waiting).toBe(true)
    await again.sync.sync()
    expect(inFiles(hub)).toEqual(['w.one', 'w.two'])
  })
  it('broken, foreign and strange files are skipped, newer ones are reported and never overwritten', async () => {
    const hub = new FakeHub()
    const good = ['0F1E2D3C-0000-4000-8000-000000000001', clock, 0, 'item.queued', { item: 'w.ok' }]
    hub.files.set('devices/x/2026-12-14.json', '{broken')
    hub.files.set('devices/w/2026-12-14.json', '[]')
    hub.files.set('devices/y/2026-12-14.json', JSON.stringify({ v: 1, device: 'y', week: '2026-12-14', events: [{ junk: 1 }, null, ['no', 1, 0, 'x', {}], good, [...good.slice(0, 1), -5, 0, 'x', {}]] }))
    hub.files.set('README.md', 'hi')
    const a = await device(hub)
    await a.sync.connect(KEY)
    expect(await a.sync.sync()).toBe(true)
    expect(a.log.learner.queued).toEqual(['w.ok'])
    const newer = JSON.stringify({ v: 2, device: 'z', events: [] })
    hub.files.set('devices/z/2026-12-14.json', newer)
    a.answer('w.one')
    const count = hub.files.size
    expect(await a.sync.sync()).toBe(false)
    expect(a.sync.status.error).toBe('newer')
    expect([hub.files.size, hub.files.get('devices/z/2026-12-14.json')]).toEqual([count, newer])
  })
  it('the key is never written next to the data', async () => {
    const hub = new FakeHub()
    const a = await device(hub)
    await a.sync.connect(KEY)
    a.answer('w.one')
    await a.sync.sync(); await a.log.flush()
    expect(JSON.stringify([...a.back.events.values(), a.back.kv, [...hub.files]])).not.toContain(KEY)
  })
  it('repository cleared or made anew: the history is sent again, by any device that knows it', async () => {
    const hub = new FakeHub()
    const [a, b] = [await device(hub), await device(hub)]
    await a.sync.connect(KEY); await b.sync.connect(KEY)
    a.answer('w.one'); a.answer('w.two')
    await a.sync.sync(); await b.sync.sync()
    hub.files.clear()
    expect(await b.sync.sync()).toBe(true)
    expect(inFiles(hub)).toEqual(['w.one', 'w.two'])
  })
  it('turned off or wiped in the middle: the old run writes nothing more', async () => {
    const hub = new FakeHub()
    const b = await device(hub)
    await b.sync.connect(KEY); b.answer('w.go'); await b.sync.sync()
    const a = await device(hub)
    await a.sync.connect(KEY)
    const run = a.sync.sync()
    await a.sync.disconnect()
    await a.log.wipe()
    expect(await run).toBe(false)
    await a.log.flush()
    expect(a.sync.status).toEqual({ state: 'off', error: null, lastSync: null })
    expect([a.log.size, a.log.learner.cards.size]).toEqual([0, 0])
    expect(await a.sync.connect(KEY)).toBeNull()
    expect(await a.sync.sync()).toBe(true)
    expect(a.log.learner.cards.size).toBe(1)
  })
  it('repeated server trouble: pauses grow up to half an hour', async () => {
    const hub = new FakeHub()
    const a = await device(hub)
    await a.sync.connect(KEY)
    const waits: number[] = []
    for (let i = 0; i < 6; i++) { hub.next = { status: 500 }; await a.sync.sync({ force: true }); waits.push(Math.round((a.sync.retryAt - clock) / 60_000)) }
    expect(waits).toEqual([2, 4, 8, 16, 30, 30])
  })
})
