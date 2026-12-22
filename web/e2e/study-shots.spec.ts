// Pictures of every kind of exercise: SHOTS=folder npx playwright test study-shots
import { test, type Page } from '@playwright/test'
import { fits, history, load, open } from './helpers'
import { fakeVoice, solve } from './solver'

const DIR = process.env.SHOTS
test.skip(!DIR, 'only on request')
const shot = (page: Page, name: string) => page.waitForTimeout(350).then(() => fits(page)).then(() => page.screenshot({ path: `${DIR}/${name}.png` }))
const next = (page: Page) => page.locator('.study-foot .primary')

for (const theme of ['dark', 'light']) {
  test(`session ${theme}`, async ({ page }) => {
    test.setTimeout(60_000)
    await fakeVoice(page)
    await open(page, 'today', { theme })
    await page.getByText('Начать с самого начала').click()
    await page.getByRole('button', { name: 'Начать прогулку' }).click()
    await shot(page, `${theme}-intro`)
    const seen = new Set<string>()
    for (let i = 0; i < 60 && !(await page.locator('h1').count()); i++) {
      if (await page.locator('.study .card .word-card').count()) { await next(page).click(); continue }
      const ask = await page.locator('.ask').innerText()
      const fresh = !seen.has(ask)
      seen.add(ask)
      if (fresh) await shot(page, `${theme}-ask${seen.size}`)
      await solve(page, i % 5 === 3)
      if (fresh || (i % 5 === 3 && seen.size < 9)) { await shot(page, `${theme}-done${seen.size}${i % 5 === 3 ? 'x' : ''}`) }
      await next(page).click()
    }
    await shot(page, `${theme}-end`)
  })
  test(`tests ${theme}`, async ({ page }) => {
    test.setTimeout(60_000)
    await fakeVoice(page)
    await open(page, 'topic/g.a1.to-be', { theme })
    await page.getByRole('button', { name: 'Практика' }).first().click()
    for (let i = 0, f = false, c = false; i < 11 && !(f && c); i++) {
      const fix = (await page.locator('.answer').count()) > 0
      const fresh = fix ? !f : !c
      if (fix) f = true; else c = true
      if (fresh) await shot(page, `${theme}-practice-${fix ? 'fix' : 'choose'}`)
      await solve(page, !fix)
      if (fresh) await shot(page, `${theme}-practice-${fix ? 'fix' : 'choose'}-done`)
      await next(page).click()
    }
    await load(page, history())
    await page.goto('./#/checkpoint/A1')
    await page.getByRole('button', { name: 'Начать контрольную' }).click()
    const seen = new Set<string>()
    for (let i = 0; i < 30; i++) { const ask = await page.locator('.ask').innerText(); if (!seen.has(ask)) { seen.add(ask); await shot(page, `${theme}-quiz${seen.size}`) } await solve(page, i % 9 === 1) }
    await shot(page, `${theme}-quiz-end`)
    await page.goto('./#/unit/u.a1.articles-plurals')
    await page.getByRole('button', { name: 'Практика' }).click()
    for (let i = 0; i < 11; i++) { await solve(page); await next(page).click() }
    await page.getByRole('button', { name: 'Готово' }).click()
    await page.getByRole('button', { name: 'Начать проверку' }).click()
    await shot(page, `${theme}-pairs`)
  })
}
