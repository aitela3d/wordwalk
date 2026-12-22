import type { Word } from './types'

/** The learner's own list (WordwalkKit/Content/MyWords.swift). */
export interface MyWord { id: string; en: string; ru: string; example?: string }
export const clean = (s: string) => s.replaceAll('’', "'").split(/\s+/u).filter(Boolean).join(' ')
/** The same English word gets the same id on every device. */
export const myWordId = (en: string) => 'my.' + clean(en).toLowerCase().replaceAll(' ', '-')
export function isUsable(en: string, ru: string) {
  const e = clean(en)
  return e !== '' && [...e].length <= 80 && /[a-z]/i.test(e) && clean(ru) !== ''
}
export function myWordItem(w: MyWord, order: number): Word {
  const lower = w.en.toLowerCase()
  return {
    id: w.id, kind: 'mine', lemma: w.en, rank: 100_000 + order, freq: 0, pos: [], meanings: [{ ru: w.ru, hint: '' }],
    forms: lower.includes(' ') ? [lower] : [lower, lower + 's', lower + 'ed', lower + 'ing'],
    collocations: [], synonyms: [], examples: w.example ? [{ en: w.example, ru: '' }] : [], tags: ['mine'],
  }
}
