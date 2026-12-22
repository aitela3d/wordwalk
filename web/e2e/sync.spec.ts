import { expect, test, type Page } from '@playwright/test'
import { FakeHub, KEY } from '../tests/hub'
import { open } from './helpers'
import { fakeVoice, solve } from './solver'

// With the offline worker in charge of the page its requests would go past `route` to the real GitHub.
test.use({ serviceWorkers: 'block' })

/** The page talks to a simulated GitHub inside the test. */
async function connect(page: Page, hub: FakeHub) {
  await page.route('https://api.github.com/**', async (route) => {
    const r = route.request()
    const h = r.headers()
    try {
      const a = await hub.fetch(r.url(), { method: r.method(), headers: { Authorization: h.authorization ?? '' }, ...(r.postData() ? { body: r.postData()! } : {}) })
      await route.fulfill({ status: a.status, headers: { ...Object.fromEntries(a.headers), 'access-control-allow-origin': '*', 'access-control-expose-headers': 'etag' }, body: Buffer.from(await a.arrayBuffer()) })
    } catch { await route.abort() }
  })
}
const paste = async (page: Page, key = KEY) => { await page.getByLabel('Ключ GitHub').fill(key); await page.getByRole('button', { name: 'Подключить' }).click() }

test('nothing is sent before a key is pasted', async ({ page }) => {
  const outside: string[] = []
  page.on('request', (r) => { if (!r.url().startsWith('http://localhost:4175/')) outside.push(r.url()) })
  await fakeVoice(page)
  await open(page)
  await page.getByText('Начать с самого начала').click()
  await page.getByRole('button', { name: 'Начать прогулку' }).click()
  await page.locator('.study-foot .primary').click()
  await solve(page)
  await page.locator('.study-foot .primary').click()
  await page.goto('./#/settings')
  await page.waitForTimeout(2000)
  expect(outside).toEqual([])
})

test('an empty repository explains what to do next; two phones share the progress', async ({ page, browser }) => {
  const hub = new FakeHub()
  await fakeVoice(page)
  await connect(page, hub)
  await open(page)
  await page.getByText('Уже занимаюсь на Mac').click()
  await paste(page)
  await expect(page.getByText('в хранилище пока пусто')).toBeVisible()
  await page.goto('./#/settings')
  await page.getByRole('radio', { name: '100 XP' }).click()
  await page.getByRole('button', { name: 'Синхронизировать сейчас' }).click()
  await expect.poll(() => hub.files.size).toBe(1)

  const other = await (await browser.newContext({ serviceWorkers: 'block' })).newPage()
  await connect(other, hub)
  await open(other, 'settings')
  await paste(other)
  await expect(other.getByRole('radio', { name: '100 XP' })).toBeChecked()
  await other.context().close()
})

test('a stopped sync is visible from everywhere, a new key brings it back', async ({ page }) => {
  const hub = new FakeHub()
  await connect(page, hub)
  await open(page, 'settings')
  await paste(page)
  await expect(page.getByText('Синхронизировано только что')).toBeVisible()
  hub.key = 'new-key-00000000000000000000'
  await page.getByRole('button', { name: 'Синхронизировать сейчас' }).click()
  await expect(page.getByRole('alert').first()).toContainText('GitHub не принял ключ')
  await expect(page.locator('.tabs .flag')).toBeVisible()
  await page.reload()
  await expect(page.locator('.tabs .flag')).toBeVisible()
  await paste(page, hub.key)
  await expect(page.getByText('Синхронизировано только что')).toBeVisible()
  await expect(page.locator('.tabs .flag')).toHaveCount(0)
  await page.getByRole('button', { name: 'Отключить на этом телефоне' }).click()
  await expect(page.getByLabel('Ключ GitHub')).toBeVisible()
})
