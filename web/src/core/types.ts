/** The content and event shapes of the Mac app (WordwalkKit). */
export const LEVELS = ['A1', 'A2', 'B1', 'B2'] as const
export type Level = (typeof LEVELS)[number]
export const levelOfRank = (rank: number): Level => (rank <= 500 ? 'A1' : rank <= 1200 ? 'A2' : rank <= 2000 ? 'B1' : 'B2')
/** SPEC §6.6: Russian is always visible at A1–A2, English first from B1. */
export const russianFirst = (l: Level) => l <= 'A2'

export type ItemKind = 'word' | 'spoken' | 'phrase' | 'contraction' | 'mine'
export type Category = 'phrasal' | 'chunk' | 'idiom' | 'standard' | 'reduction'
export type Register = 'neutral' | 'formal' | 'informal' | 'very-informal'
export interface Pair { en: string; ru: string }
export interface Word {
  id: string; kind: ItemKind; lemma: string
  /** The place in the shared queue of new items; for NGSL words, the NGSL rank. */
  rank: number
  freq: number; pos: string[]; meanings: { ru: string; hint: string }[]; forms: string[]
  collocations: Pair[]; synonyms: string[]; examples: Pair[]; definition?: string; tags: string[]
  verb?: { past: string[]; participle: string[]; irregular: boolean }
  spokenRank?: number; category?: Category; register?: Register; full?: string[]; note?: string; accepted?: string[]
}
export const levelOf = (w: Word): Level => levelOfRank(w.rank)

export type Exercise =
  | { type: 'choose'; prompt: string; options: string[]; answer: number; ru: string; explain: string }
  | { type: 'fix'; wrong: string; accepted: string[]; ru: string; explain: string }
export const GAP = '___'
export const rightSentence = (e: Exercise) => (e.type === 'choose' ? e.prompt.replaceAll(GAP, e.options[e.answer] ?? '') : e.accepted[0] ?? '')
export interface Topic {
  id: string; level: Level; order: number; title: Pair; summary: string; explanation: string[]
  table: { columns: string[]; rows: string[][]; caption?: string | null }
  examples: Pair[]; mistakes: { wrong: string; right: string; note: string }[]; exercises: Exercise[]
}
export interface Sentence extends Pair { speaker?: string | null }
export interface Story {
  id: string; unit?: string | null; level: Level; order: number; kind: 'story' | 'dialogue' | 'news' | 'message'; words: number
  title: Pair; names: string[]; paragraphs: Sentence[][]; glossary: { word: string; ru: string }[]
  questions: { prompt: Pair; options: string[]; answer: number }[]
}

/** One immutable fact about the learner's history (SPEC §15). */
export interface Ev { uuid: string; ts: number; tz: number; type: string; payload: unknown; device: string }
/** The one order of replaying: by time, then by id. */
export const before = (a: Ev, b: Ev) => a.ts - b.ts || (a.uuid < b.uuid ? -1 : a.uuid > b.uuid ? 1 : 0)
