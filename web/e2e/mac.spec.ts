import { expect, test } from '@playwright/test'
import { KEY } from '../tests/hub'
import { open } from './helpers'
import { fakeVoice, solve } from './solver'

/** Run by scripts/e2e_sync.sh together with SyncEndToEndTests of the Mac app. */
const { HUB } = process.env
test.skip(!HUB)
// With the offline worker in charge of the page its requests would go past `route` to the real GitHub.
test.use({ serviceWorkers: 'block' })

test('what was learned on the Mac arrives, what is studied here goes back', async ({ page }) => {
  test.setTimeout(80_000)
  const files = async () => Object.keys(await (await fetch(`${HUB}/files`)).json())
  await expect.poll(async () => (await files()).length, { timeout: 50_000 }).toBe(1)
  await page.route('https://api.github.com/**', async (route) => {
    const r = route.request()
    const url = new URL(r.url())
    // Without If-None-Match: a test cannot play back the answer 304. The unit tests cover it.
    const answer = await fetch(HUB + url.pathname + url.search, { method: r.method(), headers: { authorization: r.headers().authorization ?? '' }, ...(r.postData() ? { body: r.postData()! } : {}) })
    await route.fulfill({ status: answer.status, headers: { ...Object.fromEntries(answer.headers), 'access-control-allow-origin': '*', 'access-control-expose-headers': 'etag' }, body: Buffer.from(await answer.arrayBuffer()) })
  })
  await fakeVoice(page)
  await open(page)
  await page.getByText('Уже занимаюсь на Mac').click()
  await page.getByLabel('Ключ GitHub').fill('wrong-key-0000000000000000')
  await page.getByRole('button', { name: 'Подключить' }).click()
  await expect(page.getByRole('alert')).toContainText('GitHub не принял ключ')
  await page.getByLabel('Ключ GitHub').fill(KEY)
  await page.getByRole('button', { name: 'Подключить' }).click()
  await expect(page.getByRole('button', { name: 'Начать прогулку' })).toBeVisible()
  await expect(page.locator('.today')).toContainText('Повторить: 30')
  await page.getByRole('button', { name: 'Только повторение' }).click()
  for (let i = 0; i < 6; i++) { await solve(page, i === 2); await page.locator('.study-foot .primary').click() }
  await page.locator('.study-bar button').first().click()
  // The end of a session is sent by itself.
  await expect.poll(async () => new Set((await files()).map((x) => x.split('/')[1])).size, { timeout: 10_000 }).toBe(2)
  await page.goto('./#/words/mine')
  await expect(page.locator('.li')).toContainText('render farm')
  await page.goto('./#/settings')
  await expect(page.getByText('Синхронизировано только что')).toBeVisible()
  if (process.env.SHOTS) await page.screenshot({ path: `${process.env.SHOTS}/sync-on.png` })
})
