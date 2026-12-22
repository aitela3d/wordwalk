import { expect, test, type Page } from '@playwright/test'
import { fits, history, load, open } from './helpers'
import { fakeVoice, said, solve } from './solver'

test.beforeEach(({ page }) => fakeVoice(page))
const next = (page: Page) => page.locator('.study-foot .primary')
/** What is written on the disk of the browser. */
const events = (page: Page, type: string) => page.evaluate(async (t) => {
  const db = await new Promise<IDBDatabase>((ok) => { const r = indexedDB.open('wordwalk', 1); r.onsuccess = () => ok(r.result) })
  const all = await new Promise<{ type: string; payload: Record<string, unknown>; ts: number }[]>((ok) => { const r = db.transaction('events').objectStore('events').getAll(); r.onsuccess = () => ok(r.result) })
  db.close()
  return all.filter((e) => e.type === t).sort((a, b) => a.ts - b.ts).map((e) => e.payload)
}, type)

/** Walks through a whole session; every fourth answer is wrong. */
async function walk(page: Page, limit = 200) {
  const seen = new Set<string>()
  for (let i = 0; i < limit; i++) {
    if (await page.locator('h1', { hasText: /Прогулка окончена|Walk complete/ }).count()) return seen
    await fits(page)
    if (await page.locator('.study .card .word-card').count()) { seen.add('intro'); await next(page).click(); continue }
    seen.add(await page.locator('.ask').innerText())
    await solve(page, i % 4 === 3)
    await expect(next(page)).toHaveText('Дальше')
    await next(page).click()
  }
  throw new Error('the session never ends')
}

test('first visit: from the beginning, the first walk, everything is saved', async ({ page }) => {
  test.setTimeout(90_000)
  await open(page)
  await page.getByText('Начать с самого начала').click()
  await page.getByRole('button', { name: 'Начать прогулку' }).click()
  await expect(page.locator('.tabs')).toHaveCount(0)
  const seen = await walk(page)
  expect(seen.size).toBeGreaterThan(3)
  await expect(page.locator('.tile').nth(2)).toContainText('10')
  await page.getByRole('button', { name: 'Готово' }).click()
  await expect(page.locator('.stat').first()).toContainText('1 день подряд')
  const graded = await events(page, 'review.graded')
  expect(graded.length).toBeGreaterThan(20)
  expect(new Set(graded.map((g) => g.grade))).toEqual(new Set([1, 3]))
  await page.reload()
  await expect(page.locator('.stat').first()).toContainText('1 день подряд')
  await expect(page.getByText('На сегодня всё')).toBeVisible()
})

test('a session of a long-time learner: reviews of every kind, hint, too easy, leaving', async ({ page }) => {
  test.setTimeout(90_000)
  await open(page)
  await load(page, history())
  await page.goto('./#/today')
  const before = (await events(page, 'review.graded')).length
  await page.getByRole('button', { name: 'Начать прогулку' }).click()
  // The keyboard is asked for at once.
  await expect(page.locator('.answer')).toBeFocused()
  await page.getByRole('button', { name: 'Подсказка' }).click()
  await expect(page.getByText('Подсказка:')).toBeVisible()
  await solve(page)
  await expect(next(page)).toHaveText('Дальше')
  await page.getByRole('button', { name: 'Слишком легко' }).click()
  await expect(page.locator('.answer')).toBeFocused()
  await expect(page.locator('.answer')).toHaveValue('')
  await solve(page, true)
  await expect(page.locator('.verdict.bad')).toBeVisible()
  // The answer waits for "Continue", but leaving saves it.
  await page.goBack()
  await expect(page.getByRole('button', { name: 'Начать прогулку' })).toBeVisible()
  const graded = (await events(page, 'review.graded')).slice(before)
  expect(graded.map((g) => g.grade)).toEqual([4, 1])
  await page.goForward()
  await expect(page.getByRole('button', { name: 'Начать прогулку' })).toBeVisible()
  // All kinds of review exercises, one after another.
  await page.getByRole('button', { name: 'Только повторение' }).click()
  const kinds = new Set<string>()
  for (let i = 0; i < 25; i++) { kinds.add(await page.locator('.ask').innerText()); await solve(page); await next(page).click() }
  expect(kinds.size).toBeGreaterThanOrEqual(3)
  expect((await said(page)).length).toBeGreaterThan(20)
})

test('notes that do not grade: Russian letters and a synonym', async ({ page }) => {
  await open(page)
  await load(page, history())
  await page.goto('./#/today')
  await page.getByRole('button', { name: 'Только повторение' }).click()
  await page.locator('.answer').fill('щку')
  await page.locator('.answer').press('Enter')
  await expect(page.locator('.note')).toContainText('раскладку')
  await expect(page.locator('.verdict')).toHaveCount(0)
  await expect(page.locator('.answer')).toHaveValue('щку')
})

test('grammar practice: every answer is saved at once, mistakes come back', async ({ page }) => {
  await open(page, 'topic/g.a1.to-be')
  await page.getByRole('button', { name: 'Практика' }).first().click()
  let n = 0
  for (; n < 40 && !(await page.getByText('Практика завершена').count()); n++) { await solve(page, n === 2); await expect(page.locator('.verdict')).toBeVisible(); await fits(page); await next(page).click() }
  expect(n).toBe(12)
  expect(await events(page, 'grammar.answered')).toHaveLength(12)
  await page.getByRole('button', { name: 'Готово' }).click()
  await expect(page.locator('main')).toContainText('выполнено 11 из 11')
})

test('unit review: pairs, tiles, no feedback, asks before leaving, the result', async ({ page }) => {
  test.setTimeout(60_000)
  await open(page)
  await load(page, history())
  await page.goto('./#/unit/u.a1.articles-plurals')
  // The review opens when the grammar is done.
  await expect(page.getByRole('button', { name: 'Начать проверку' })).toBeDisabled()
  await page.getByRole('button', { name: 'Практика' }).click()
  for (let i = 0; i < 11; i++) { await solve(page); await next(page).click() }
  await page.getByRole('button', { name: 'Готово' }).click()
  await page.getByRole('button', { name: 'Начать проверку' }).click()
  const pairs = async () => {
    for (const w of await page.locator('.pairs .options').first().locator('.option').allInnerTexts()) {
      await page.locator('.pairs .options').first().getByText(w, { exact: true }).click()
      const { library } = await import('../tests/content')
      const right = page.locator('.pairs .options').last()
      await right.getByText(library.words.find((x) => x.lemma === w)!.meanings[0]!.ru, { exact: true }).click()
    }
  }
  await pairs()
  await solve(page)
  await page.getByRole('button', { name: 'Выйти из проверки' }).click()
  await page.getByRole('button', { name: 'Продолжить' }).click()
  for (let i = 1; i < 12; i++) { await fits(page); await solve(page, i === 5) }
  await expect(page.getByText('Пройдено!')).toBeVisible()
  await expect(page.locator('.tile').nth(1)).toContainText('11/12')
  await expect(page.locator('.mark.good')).toHaveCount(1)
  const last = (await events(page, 'unit.tested')).at(-1)
  expect(last).toMatchObject({ unit: 'u.a1.articles-plurals', passed: true, perfect: false })
})

test('placement test marks known words', async ({ page }) => {
  test.setTimeout(60_000)
  await open(page)
  await page.getByText('Пройти тест уровня').click()
  await page.getByRole('button', { name: 'Начать' }).click()
  for (let i = 0; i < 80 && !(await page.getByText('Ты уже знаешь около').count()); i++) {
    if (await page.locator('.option').count()) { await solve(page); await expect(page.locator('.option.right')).toHaveCount(0); continue }
    await page.getByRole('button', { name: i < 14 ? 'Знаю' : 'Не знаю', exact: true }).click()
  }
  await page.getByRole('button', { name: 'Начать учиться' }).click()
  await expect(page.getByRole('button', { name: 'Начать прогулку' })).toBeVisible()
  expect((await events(page, 'item.known')).length).toBeGreaterThan(90)
  expect(await events(page, 'placement.completed')).toHaveLength(1)
})

test('a computer keyboard: digits choose, Enter continues, one press is one step', async ({ page }) => {
  await open(page)
  await page.getByText('Начать с самого начала').click()
  await page.getByRole('button', { name: 'Начать прогулку' }).click()
  await page.locator('.study-body').click({ position: { x: 5, y: 5 } })
  await page.keyboard.press('Enter')
  await expect(page.locator('.option')).toHaveCount(4)
  await page.keyboard.press('2')
  await expect(next(page)).toHaveText('Дальше')
  await page.keyboard.press('Enter')
  await expect(page.locator('.study-bar')).toContainText('0/10')
  await expect(page.locator('.study .word-card')).toHaveCount(1)
  await page.keyboard.press('Escape')
  await expect(page.locator('.tabs')).toBeVisible()
  expect(await events(page, 'review.graded')).toHaveLength(1)
})

test('above the keyboard of the iPhone the question, Biscuit and the answer field are all visible', async ({ page }) => {
  test.setTimeout(60_000)
  // What Safari on a 6.1-inch iPhone leaves with its keyboard and its own bars.
  await page.addInitScript(() => Object.defineProperty(window, 'visualViewport', { value: Object.assign(new EventTarget(), { height: 392, width: 390, offsetTop: 0 }), configurable: true }))
  await open(page)
  await load(page, history())
  await page.goto('./#/today')
  await page.getByRole('button', { name: 'Только повторение' }).click()
  const kinds = new Set<string>()
  const box = async (css: string) => (await page.locator(css).first().boundingBox())!
  for (let i = 0; i < 25; i++) {
    const ask = await page.locator('.ask').innerText()
    if (await page.locator('.answer').count()) {
      const [answer, dog, foot, bar] = [await box('.answer'), await box('.buddy .biscuit'), await box('.study-foot'), await box('.study-bar')]
      expect(answer.y + answer.height, ask).toBeLessThanOrEqual(foot.y + 1)
      expect(foot.y + foot.height).toBeLessThanOrEqual(393)
      expect(dog.height).toBeGreaterThan(70)
      if (!kinds.has(ask)) { expect(dog.y, ask).toBeGreaterThanOrEqual(bar.y + bar.height - 30); if (process.env.SHOTS) await page.screenshot({ path: `${process.env.SHOTS}/kb${kinds.size}.png`, clip: { x: 0, y: 0, width: 390, height: 393 } }) }
      kinds.add(ask)
    }
    await solve(page)
    await next(page).click()
  }
  expect(kinds.size).toBeGreaterThanOrEqual(3)
})
