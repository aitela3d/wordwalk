import { readFileSync } from 'node:fs'
import { expect, type Page } from '@playwright/test'
import { settingsOf } from '../src/core/settings'
import { before, type Ev } from '../src/core/types'
import { exportJson } from '../src/data/transfer'

const DAY = 86_400_000
/** Seven weeks of invented study (made by the Mac code for the tests), moved so that the last day is yesterday. */
export function history(daysAgo = 1, until = Infinity): string {
  const events = (JSON.parse(readFileSync(new URL('../tests/fixtures/history.json', import.meta.url), 'utf8')) as Ev[]).filter((e) => e.ts < until).sort(before)
  const last = events.at(-1)!.ts
  const shift = Math.floor((Date.now() - daysAgo * DAY - last) / DAY) * DAY
  const moved = events.map((e) => ({ ...e, ts: e.ts + shift }))
  return exportJson(moved, settingsOf(moved), 'test')
}
export const PREFS = { lang: 'ru', theme: 'dark', installHidden: true, sounds: false }
export async function open(page: Page, path = 'today', prefs: object = {}) {
  await page.addInitScript((p) => { if (!localStorage.getItem('wordwalk.prefs')) localStorage.setItem('wordwalk.prefs', JSON.stringify(p)) }, { ...PREFS, ...prefs })
  await page.goto(`./#/${path}`)
  await expect(page.locator('main')).toBeVisible()
}
export async function load(page: Page, json: string) {
  await page.goto('./#/settings')
  await page.locator('input[type=file]').setInputFiles({ name: 'Wordwalk.json', mimeType: 'application/json', buffer: Buffer.from(json) })
  await expect(page.locator('.toast')).toContainText(/Импорт готов|Import complete|Нов|award/)
}
/** The page never gets wider than the phone. */
export const fits = async (page: Page) => expect(await page.evaluate(() => Math.max(...[...document.querySelectorAll('main, .study-body')].map((m) => m.scrollWidth - m.clientWidth)))).toBeLessThanOrEqual(0)
