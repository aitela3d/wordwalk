import { expect, test } from '@playwright/test'
import { open } from './helpers'
import { fakeVoice, solve } from './solver'

test('opens and works without the network after the first visit', async ({ page, context }) => {
  await fakeVoice(page)
  await open(page, 'settings')
  await expect(page.getByText('Готово к работе без интернета')).toBeVisible({ timeout: 40_000 })
  // Only our own folder is served by the worker: other apps live at the same address.
  expect(await page.evaluate(async () => (await navigator.serviceWorker.getRegistrations()).map((r) => new URL(r.scope).pathname))).toEqual(['/wordwalk/'])
  expect(await page.evaluate(async () => (await caches.keys()).every((k) => k.startsWith('wordwalk')))).toBe(true)
  await context.setOffline(true)
  await page.reload()
  await expect(page.getByRole('heading', { name: 'Настройки' })).toBeVisible()
  await page.goto('./#/story/s.a1.to-be')
  await expect(page.getByRole('heading', { name: 'A New Friend' })).toBeVisible()
  await page.goto('./#/today')
  await page.getByText('Начать с самого начала').click()
  await page.getByRole('button', { name: 'Начать прогулку' }).click()
  await page.locator('.study-foot .primary').click()
  await solve(page)
  await expect(page.locator('.study-foot .primary')).toHaveText('Дальше')
  expect(await page.locator('.biscuit').first().evaluate((i: HTMLImageElement) => (i.querySelector('img') ?? i).naturalWidth)).toBeGreaterThan(0)
})
