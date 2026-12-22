// Pictures of every screen for looking at them: SHOTS=folder npx playwright test shots
import { test } from '@playwright/test'
import { fits, history, load, open } from './helpers'
import { fakeVoice, solve } from './solver'

const DIR = process.env.SHOTS
test.skip(!DIR, 'only on request')
const PAGES = ['today', 'path', 'unit/u.a1.articles-plurals', 'checkpoint/A1', 'words', 'words/band-1', 'words/phrasal', 'words/mine', 'word/w.go', 'reading', 'story/s.a1.to-be', 'grammar', 'topic/g.a1.to-be', 'stats', 'profile', 'settings', 'more']
for (const [theme, lang] of [['dark', 'ru'], ['light', 'en']] as const) {
  test(`pages ${theme} ${lang}`, async ({ page }) => {
    test.setTimeout(120_000)
    await open(page, 'today', { theme, lang })
    await page.waitForTimeout(500)
    await page.screenshot({ path: `${DIR}/${theme}-welcome.png` })
    await load(page, history())
    for (const p of PAGES) {
      await page.goto(`./#/${p}`)
      await page.waitForTimeout(350)
      await fits(page)
      await page.screenshot({ path: `${DIR}/${theme}-${p.replaceAll('/', '_')}.png` })
    }
    for (const p of ['settings', 'stats', 'profile', 'topic/g.a1.to-be', 'story/s.a1.to-be', 'unit/u.a1.articles-plurals', 'today']) {
      await page.goto(`./#/${p}`)
      await page.waitForTimeout(150)
      await page.evaluate(() => { const m = document.querySelector('main')!; m.scrollTo(0, m.scrollHeight) })
      await page.waitForTimeout(150)
      await page.screenshot({ path: `${DIR}/${theme}-${p.replaceAll('/', '_')}-end.png` })
    }
  })
}

test('readme', async ({ page }) => {
  await fakeVoice(page)
  // The tenth day in a row of the invented history, in the afternoon, so that Biscuit is in a good mood.
  const noon = new Date()
  noon.setHours(17, 0, 0, 0)
  await page.clock.setFixedTime(noon)
  await open(page, 'today', { theme: 'dark', lang: 'en' })
  await load(page, history(0, Date.UTC(2026, 10, 18)))
  await page.reload()
  const shot = async (name: string) => { await page.waitForTimeout(500); await page.screenshot({ path: `${DIR}/phone-${name}.png` }) }
  await page.goto('./#/today')
  await shot('today')
  await page.goto('./#/path')
  await shot('path')
  await page.goto('./#/story/s.a1.to-be')
  await page.locator('.w', { hasText: /^student$/ }).first().click()
  await shot('story')
  await page.goto('./#/topic/g.a1.to-be')
  await page.getByRole('button', { name: 'Practice' }).first().click()
  for (let i = 0; i < 11 && !(await page.locator('.answer').count()); i++) { await solve(page); await page.locator('.study-foot .primary').click() }
  await solve(page)
  await shot('exercise')
})
