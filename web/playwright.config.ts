import { defineConfig, devices } from '@playwright/test'

/** The built app in WebKit, the engine of Safari on the iPhone, at the size of the owner's phone. */
export default defineConfig({
  testDir: 'e2e',
  fullyParallel: true,
  workers: 4,
  timeout: 25_000,
  reporter: 'line',
  use: { actionTimeout: 8_000, baseURL: 'http://localhost:4175/wordwalk/', browserName: 'webkit', locale: 'ru-RU', timezoneId: 'Europe/Moscow', ...devices['iPhone 13 Pro'], viewport: { width: 390, height: 844 } },
  webServer: { command: 'npx vite preview --port 4175 --strictPort', url: 'http://localhost:4175/wordwalk/', reuseExistingServer: true },
})
