// Collects the licenses of the libraries that end up in the built app → web/public/licenses.txt
import { existsSync, readFileSync, writeFileSync } from 'node:fs'
const root = new URL('../node_modules/', import.meta.url)
const PACKAGES = ['react', 'react-dom', 'scheduler', 'workbox-window', 'workbox-core', 'workbox-precaching', 'workbox-routing', 'workbox-strategies']
const line = '='.repeat(72)
const out = ['Wordwalk uses the following libraries. The code of Wordwalk is under the MIT license, its learning content under CC BY-SA 4.0 (Tatoeba sentences: CC BY 2.0 FR). Biscuit: all rights reserved.\n']
for (const name of PACKAGES) {
  const at = (f) => new URL(`${name}/${f}`, root)
  if (!existsSync(at('package.json'))) throw new Error(`not installed: ${name}`)
  const p = JSON.parse(readFileSync(at('package.json'), 'utf8'))
  const file = ['LICENSE', 'LICENSE.md', 'LICENSE.txt', 'license'].map(at).find((f) => existsSync(f))
  out.push(`${line}\n${p.name} ${p.version}\nLicense: ${p.license}\nSource: https://www.npmjs.com/package/${p.name}\n`)
  if (file) out.push(readFileSync(file, 'utf8').trim() + '\n')
}
writeFileSync(new URL('../public/licenses.txt', import.meta.url), out.join('\n'))
