import { defineConfig } from 'vite'
import react from '@vitejs/plugin-react'
import { VitePWA } from 'vite-plugin-pwa'

// The app lives in a folder of a shared address: everything it stores or serves stays inside /wordwalk/.
export default defineConfig({
  base: '/wordwalk/',
  plugins: [
    react(),
    VitePWA({
      registerType: 'prompt',
      injectRegister: null,
      includeAssets: ['apple-touch-icon.png', 'boot.js'],
      manifest: {
        id: '/wordwalk/', name: 'Wordwalk', short_name: 'Wordwalk', description: 'A personal English trainer with Biscuit the corgi', lang: 'ru',
        display: 'standalone', orientation: 'portrait', start_url: '/wordwalk/', scope: '/wordwalk/',
        background_color: '#121316', theme_color: '#121316',
        icons: [
          { src: 'icon-192.png', sizes: '192x192', type: 'image/png' },
          { src: 'icon-512.png', sizes: '512x512', type: 'image/png' },
          { src: 'icon-512.png', sizes: '512x512', type: 'image/png', purpose: 'maskable' },
        ],
      },
      workbox: { cacheId: 'wordwalk', globPatterns: ['**/*.{js,css,html,svg,png,webp,wav,json,txt,webmanifest}'], maximumFileSizeToCacheInBytes: 6_000_000, navigateFallback: '/wordwalk/index.html', cleanupOutdatedCaches: true },
    }),
  ],
  // The content files are fetched by address, even the small ones.
  build: { target: 'safari17', modulePreload: false, assetsInlineLimit: 0, chunkSizeWarningLimit: 1000 },
  server: { port: 5175 },
  preview: { port: 4175 },
  test: { include: ['tests/**/*.test.{ts,tsx}'] },
} as Parameters<typeof defineConfig>[0])
