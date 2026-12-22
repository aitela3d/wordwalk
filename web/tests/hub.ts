export const KEY = 'test-key-0000000000000000'
export const sha = (s: string) => { let h = 7; for (let i = 0; i < s.length; i++) h = (h * 31 + s.charCodeAt(i)) >>> 0; return `s${h.toString(16)}-${s.length}` }

/** Imitation of the few GitHub calls the app makes. No network. */
export class FakeHub {
  files = new Map<string, string>()
  log: string[] = []
  key = KEY
  private = true
  exists = true
  next: { status: number; headers?: Record<string, string>; times?: number; on?: RegExp } | null = null
  offline = false
  beforePut: (() => void) | null = null
  fetch = (async (url: string, init: RequestInit) => {
    const path = url.replace('https://api.github.com', '')
    const h = init.headers as Record<string, string>
    this.log.push(`${init.method} ${path}`)
    if (url.includes(KEY)) throw new Error('the key is in an address')
    if (this.offline) throw new TypeError('network')
    const reply = (status: number, body: unknown = {}, headers: Record<string, string> = {}) =>
      new Response(status === 304 ? null : typeof body === 'string' ? body : JSON.stringify(body), { status, headers })
    if (this.next && (!this.next.on || this.next.on.test(`${init.method} ${path}`))) {
      const n = this.next
      if (!n.times || --n.times <= 0) this.next = null
      return reply(n.status, {}, n.headers)
    }
    if (h.Authorization !== `Bearer ${this.key}`) return reply(401)
    if (path === '/user') return reply(200, { login: 'me' })
    if (!this.exists) return reply(404)
    if (path === '/repos/me/wordwalk-data') return reply(200, { full_name: 'me/wordwalk-data', private: this.private, default_branch: 'main' })
    if (path.startsWith('/repos/me/wordwalk-data/git/trees/main')) {
      if (!this.files.size) return reply(409)
      const tree = [...this.files].map(([p, c]) => ({ path: p, type: 'blob', sha: sha(c) }))
      const etag = `"${sha(JSON.stringify(tree))}"`
      return h['If-None-Match'] === etag ? reply(304) : reply(200, { tree }, { etag })
    }
    const blob = /git\/blobs\/(.+)$/.exec(path)
    if (blob) return reply(200, [...this.files.values()].find((c) => sha(c) === blob[1])!)
    const put = /contents\/(.+)$/.exec(path)
    if (put && init.method === 'PUT') {
      this.beforePut?.()
      const b = JSON.parse(init.body as string) as { content: string; sha?: string }
      const cur = this.files.get(put[1]!)
      if (cur !== undefined && !b.sha) return reply(422)
      if (cur !== undefined && b.sha !== sha(cur)) return reply(409)
      const text = new TextDecoder().decode(Uint8Array.from(atob(b.content), (c) => c.charCodeAt(0)))
      this.files.set(put[1]!, text)
      return reply(cur === undefined ? 201 : 200, { content: { sha: sha(text) } })
    }
    throw new Error('unexpected ' + path)
  }) as typeof fetch
}
