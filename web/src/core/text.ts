import type { Story } from './types'

/** A word of a sentence or the text between words; `start` and `end` count UTF-16 units, like speech events do. */
export interface Segment { text: string; isWord: boolean; start: number; end: number }
const LETTER = /[\p{L}\p{M}]/u
const WORDY = /[\p{L}\p{M}\p{N}]/u
export function segments(sentence: string): Segment[] {
  const out: Segment[] = []
  const chars = [...sentence]
  let at = 0
  chars.forEach((c, i) => {
    const last = out.at(-1)
    // An apostrophe between two letters stays inside the word (don't, O'Brien).
    const isWord = WORDY.test(c) || ((c === "'" || c === '’') && !!last?.isWord && LETTER.test(chars[i + 1] ?? ''))
    if (last && last.isWord === isWord) { last.text += c; last.end += c.length } else out.push({ text: c, isWord, start: at, end: at + c.length })
    at += c.length
  })
  return out
}
export const glossOf = (s: Story, token: string) => s.glossary.find((g) => g.word === token.toLowerCase())?.ru
export const isName = (s: Story, token: string) => s.names.some((n) => n.split(' ').includes(token))
export const minutes = (s: Story) => Math.max(1, Math.round(s.words / 100))
