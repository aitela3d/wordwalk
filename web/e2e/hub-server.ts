// The simulated GitHub of the tests behind a local address, so that the real Mac code and the real web app can meet.
// Usage: node web/e2e/hub-server.ts [port]
import { createServer } from 'node:http'
import { FakeHub } from '../tests/hub.ts'

const hub = new FakeHub()
createServer(async (req, res) => {
  const parts: Buffer[] = []
  for await (const x of req) parts.push(x as Buffer)
  const h = req.headers
  const headers: Record<string, string> = { Authorization: h.authorization ?? '' }
  if (h['if-none-match']) headers['If-None-Match'] = h['if-none-match']
  try {
    if (req.url === '/files') { res.end(JSON.stringify(Object.fromEntries(hub.files))); return }
    const r = await hub.fetch(`https://api.github.com${req.url}`, { method: req.method, headers, ...(parts.length ? { body: Buffer.concat(parts).toString() } : {}) })
    res.writeHead(r.status, Object.fromEntries(r.headers))
    res.end(Buffer.from(await r.arrayBuffer()))
  } catch (e) { res.writeHead(500); res.end(String(e)) }
}).listen(Number(process.argv[2] ?? 4198), '127.0.0.1')
