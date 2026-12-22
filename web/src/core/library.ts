import { myWordItem, type MyWord } from './mywords'
import { LEVELS, levelOf, type Category, type ItemKind, type Level, type Story, type Topic, type Word } from './types'

export const BANDS = [[1, 100], [101, 300], [301, 500], [501, 1000], [1001, 1500], [1501, 2000], [2001, 2809]] as const
export type Band = 1 | 2 | 3 | 4 | 5 | 6 | 7
export const ALL_BANDS: readonly Band[] = [1, 2, 3, 4, 5, 6, 7]
export const bandTitle = (b: Band) => (b === 1 ? 'Top 100' : `${BANDS[b - 1]![0]}–${BANDS[b - 1]![1]}`)
export const bandOf = (rank: number): Band => ((BANDS.findIndex(([a, z]) => rank >= a && rank <= z) + 1) || 7) as Band

/** A list of the Words section and a source for "Learn new". */
export type WordList = { band: Band } | { category: Category } | { items: ReadonlySet<string> } | 'spoken' | 'mine'
export function inList(list: WordList, w: Word): boolean {
  if (list === 'spoken' || list === 'mine') return w.kind === list
  if ('band' in list) return w.kind === 'word' && w.rank >= BANDS[list.band - 1]![0] && w.rank <= BANDS[list.band - 1]![1]
  if ('category' in list) return w.category === list.category
  return list.items.has(w.id)
}

export interface Contraction { short: string; full: string[]; standard: boolean }
const ORDER: Record<ItemKind, number> = { word: 0, spoken: 1, contraction: 2, phrase: 3, mine: 0 }
const byText = (a: string, b: string) => (a < b ? -1 : a > b ? 1 : 0)
const formKey = (s: string) => s.toLowerCase().replaceAll('’', "'")

/** All learning content with its indexes (WordwalkKit/Content/ContentLibrary.swift). */
export class Library {
  /** Every learnable item in the order of the shared queue of new items. */
  readonly words: Word[]
  readonly grammar: Topic[]
  readonly stories: Story[]
  readonly contractions: Contraction[]
  private byId = new Map<string, Word>()
  private byMeaning = new Map<string, string[]>()
  private byForm = new Map<string, string>()
  private topics = new Map<string, Topic>()
  private storyById = new Map<string, Story>()
  private storyByUnit = new Map<string, Story>()

  constructor(words: readonly Word[], grammar: readonly Topic[] = [], stories: readonly Story[] = []) {
    this.words = [...words].sort((a, b) => a.rank - b.rank || ORDER[a.kind] - ORDER[b.kind] || byText(a.id, b.id))
    this.grammar = [...grammar].sort((a, b) => a.order - b.order || byText(a.id, b.id))
    this.stories = [...stories].sort((a, b) => byText(a.level, b.level) || a.order - b.order || byText(a.id, b.id))
    for (const w of words) {
      this.byId.set(w.id, w)
      const meaning = w.meanings[0]?.ru.toLowerCase()
      if (w.kind === 'contraction' || meaning === undefined) continue
      const list = this.byMeaning.get(meaning)
      if (list) list.push(w.lemma.toLowerCase()); else this.byMeaning.set(meaning, [w.lemma.toLowerCase()])
    }
    // Queue order, so a form shared by two items ("saw") points to the more frequent one.
    for (const w of this.words) {
      if (w.kind === 'phrase') continue
      for (const f of [...w.forms, w.lemma]) { const k = formKey(f); if (!this.byForm.has(k)) this.byForm.set(k, w.id) }
    }
    for (const t of this.grammar) if (!this.topics.has(t.id)) this.topics.set(t.id, t)
    for (const s of this.stories) {
      if (!this.storyById.has(s.id)) this.storyById.set(s.id, s)
      if (s.unit && !this.storyByUnit.has(s.unit)) this.storyByUnit.set(s.unit, s)
    }
    this.contractions = this.words.flatMap((w) => (w.kind === 'contraction' && w.full && w.register ? [{ short: w.lemma, full: w.full, standard: w.register === 'neutral' }] : []))
  }

  word(id: string) { return this.byId.get(id) }
  topic(id: string) { return this.topics.get(id) }
  story(id: string) { return this.storyById.get(id) }
  storyOf(unit: string) { return this.storyByUnit.get(unit) }
  topicsAt(level: Level) { return this.grammar.filter((t) => t.level === level) }
  storiesAt(level: Level) { return this.stories.filter((s) => s.level === level) }
  list(list: WordList) { return this.words.filter((w) => inList(list, w)) }
  get ngsl() { return this.words.filter((w) => w.kind === 'word') }

  /** Not errors for "type the English word": synonyms and words with the same main meaning (SPEC §7.3). */
  synonymsOf(w: Word): string[] {
    const same = w.meanings[0] ? this.byMeaning.get(w.meanings[0].ru.toLowerCase()) ?? [] : []
    return [...w.synonyms, ...same.filter((x) => x !== w.lemma.toLowerCase())]
  }
  /** The item a word of a text belongs to: "went" → go; "Anna's" → nothing. */
  itemOf(token: string): Word | undefined {
    const key = formKey(token)
    const id = this.byForm.get(key) ?? (key.includes("'") ? this.byForm.get(key.slice(0, key.indexOf("'"))) : undefined)
    return id === undefined ? undefined : this.byId.get(id)
  }
  adding(mine: readonly MyWord[]): Library {
    return new Library([...this.words.filter((w) => w.kind !== 'mine'), ...mine.map(myWordItem)], this.grammar, this.stories)
  }
}
export { LEVELS, levelOf }
