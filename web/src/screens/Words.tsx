import { useDeferredValue, useMemo, useState } from 'react'
import { addMyWord, library, removeMyWord } from '../model'
import { ALL_BANDS, bandTitle, inList, type Band, type WordList } from '../core/library'
import { isLearned, isWeak } from '../core/memory'
import { myWordId } from '../core/mywords'
import { levelOf, type Category, type Word } from '../core/types'
import { useI18n, type I18n } from '../i18n'
import { back } from '../router'
import { useLearner } from '../store'
import { startSession } from '../study/current'
import { Bar, Btn, Dialog, Empty, Icon, Page, Section } from '../ui/kit'
import { WordCard } from '../ui/word'
import { NotFound } from './NotFound'

/** Addresses of the lists: words/band-1, words/phrasal, words/spoken, words/mine, words/weak. */
const PHRASES = ['phrasal', 'chunk', 'idiom'] as const
const SHORT = ['standard', 'reduction'] as const
function listOf(id: string): WordList | null {
  const band = /^band-([1-7])$/.exec(id)
  if (band) return { band: Number(band[1]) as Band }
  return id === 'spoken' || id === 'mine' ? id : [...PHRASES, ...SHORT].includes(id as 'phrasal') ? { category: id as Category } : null
}
const nameOf = ({ t }: I18n, id: string) => {
  const list = listOf(id)
  return !list ? t('words.weak') : list === 'spoken' ? t('words.list.spoken') : list === 'mine' ? t('words.list.mine') : 'band' in list ? bandTitle(list.band) : t(`category.${id as Category}`)
}
const PAGE = 120
/** How much of a list was open: the way back returns to the same place. */
const opened = new Map<string, number>()
let lastQuery = ''

export function WordsScreen({ id }: { id: string }) { return id ? <ListScreen id={id} key={id} /> : <Lists /> }

function Lists() {
  const i18n = useI18n()
  const { t, num } = i18n
  const { cards } = useLearner()
  const [query, setQuery] = useState(lastQuery)
  const q = useDeferredValue(query.trim().toLowerCase())
  lastQuery = query
  const lib = library()
  const found = useMemo(() => (q ? lib.words.filter((w) => w.lemma.toLowerCase().startsWith(q) || w.forms.includes(q) || w.meanings.some((m) => m.ru.toLowerCase().includes(q)) || w.full?.some((f) => f.toLowerCase().startsWith(q))) : []), [q, lib])
  const counts = useMemo(() => {
    const out = new Map<string, [number, number]>()
    for (const id of [...ALL_BANDS.map((b) => `band-${b}`), 'spoken', ...PHRASES, ...SHORT, 'mine']) { const words = lib.list(listOf(id)!); out.set(id, [words.filter((w) => isLearned(cards.get(w.id))).length, words.length]) }
    return out
  }, [lib, cards, useLearner().totalReviews, cards.size])
  const weak = [...cards].filter(([id, c]) => isWeak(c) && lib.word(id)).length
  const row = (id: string) => {
    const [n, all] = counts.get(id)!
    return <a key={id} href={`#/words/${id}`} className="li"><div className="grow stack xs"><div className="row between"><span className="strong">{nameOf(i18n, id)}</span><span className="muted small num">{num(n)}/{num(all)}</span></div>{all > 0 && <Bar value={n / all} />}</div><Icon name="next" size={16} /></a>
  }
  return (
    <Page title={t('section.words')}>
      <div className="search" role="search"><Icon name="search" /><input className="field" type="search" value={query} onChange={(e) => setQuery(e.target.value)} placeholder={t('words.search')} aria-label={t('words.search')} autoCapitalize="off" autoCorrect="off" spellCheck={false} enterKeyHint="search" onKeyDown={(e) => { if (e.key === 'Enter') e.currentTarget.blur() }} />{query && <Btn kind="plain" icon="close" aria-label={t('words.clear')} onClick={() => setQuery('')} />}</div>
      {q ? <>
        <p className="muted small" role="status">{found.length ? t('words.found', found.length) : ''}</p>
        {found.length ? <Rows id={`?${q}`} words={found} /> : <Empty icon="search" title={t('words.nothingFound')} />}
      </> : <>
        <Section title={t('words.section.ngsl')}><div className="list">{ALL_BANDS.map((b) => row(`band-${b}`))}</div></Section>
        <Section title={t('words.section.phrases')}><div className="list">{PHRASES.map(row)}</div></Section>
        <Section title={t('words.section.contractions')}><div className="list">{SHORT.map(row)}</div></Section>
        <Section title={t('words.section.spoken')}><div className="list">{row('spoken')}</div></Section>
        <Section title={t('words.section.mine')}><div className="list">{row('mine')}<a href="#/words/weak" className="li"><span className="grow strong">{t('words.weak')}</span><span className="muted small num">{num(weak)}</span><Icon name="next" size={16} /></a></div></Section>
      </>}
    </Page>
  )
}

function Rows({ id, words }: { id: string; words: readonly Word[] }) {
  const { t } = useI18n()
  const { cards } = useLearner()
  const [count, setCount] = useState(opened.get(id) ?? PAGE)
  return <>
    <div className="list">{words.slice(0, count).map((w) => {
      const c = cards.get(w.id)
      return <a key={w.id} href={`#/word/${encodeURIComponent(w.id)}`} className="li"><span className={`dot ${isWeak(c) ? 'bad' : isLearned(c) ? 'good' : c ? 'going' : ''}`} /><span className="grow"><span className="strong" lang="en">{w.lemma}</span><span className="muted cut block small" lang={w.full ? 'en' : 'ru'}>{w.full?.[0] ?? w.meanings[0]?.ru}</span></span>{w.kind !== 'mine' && <span className="faint small num">{w.kind === 'word' ? w.rank : levelOf(w)}</span>}</a>
    })}</div>
    {words.length > count && <Btn onClick={() => { opened.set(id, count + PAGE); setCount(count + PAGE) }}>{t('words.more')}</Btn>}
  </>
}

function ListScreen({ id }: { id: string }) {
  const i18n = useI18n()
  const { t } = i18n
  const { cards } = useLearner()
  const [adding, setAdding] = useState(false)
  const list = listOf(id)
  if (!list && id !== 'weak') return <NotFound up="words" />
  const words = library().words.filter((w) => (list ? inList(list, w) : isWeak(cards.get(w.id))))
  const learned = words.filter((w) => isLearned(cards.get(w.id))).length
  const news = words.filter((w) => !cards.has(w.id)).length
  return (
    <Page up="words" title={nameOf(i18n, id)} sub={list && words.length ? t('words.learned', learned, words.length) : undefined}>
      {list && words.length > 0 && <Bar value={learned / words.length} done={learned === words.length} />}
      {list && news > 0 && <Btn kind="primary" size="big" icon="plus" onClick={() => startSession({ kind: 'learn', list })}>{t('words.learnNew')}</Btn>}
      {!list && words.length > 0 && <Btn kind="primary" size="big" onClick={() => startSession({ kind: 'weak' })}>{t('stats.weakPractice')}</Btn>}
      {id === 'mine' && <Btn size="big" icon="pencil" onClick={() => setAdding(true)}>{t('words.mine.add')}</Btn>}
      {words.length ? <Rows id={id} words={words} /> : <Empty icon="words" title={t(id === 'weak' ? 'words.noWeak' : 'words.mine.empty')} />}
      <Dialog open={adding} onClose={() => setAdding(false)} label={t('words.mine.addTitle')}><AddWord close={() => setAdding(false)} /></Dialog>
    </Page>
  )
}
function AddWord({ close }: { close: () => void }) {
  const { t } = useI18n()
  const { myWords } = useLearner()
  const [en, setEn] = useState('')
  const [ru, setRu] = useState('')
  const [example, setExample] = useState('')
  const [problem, setProblem] = useState(false)
  const field = (label: string, value: string, set: (v: string) => void, lang: string) => <label className="stack xs"><span className="small muted">{label}</span><input className="field" value={value} lang={lang} onChange={(e) => { set(e.target.value); setProblem(false) }} autoCapitalize="off" autoCorrect="off" autoComplete="off" spellCheck={false} /></label>
  return (
    <form className="stack" onSubmit={(e) => { e.preventDefault(); if (addMyWord(en, ru, example)) close(); else setProblem(true) }}>
      <h2>{t('words.mine.addTitle')}</h2>
      {field(t('words.mine.english'), en, setEn, 'en')}{field(t('words.mine.russian'), ru, setRu, 'ru')}{field(t('words.mine.example'), example, setExample, 'en')}
      {problem && <p className="bad small" role="alert">{t('words.mine.problem')}</p>}
      {en.trim() && myWords.some((w) => w.id === myWordId(en)) && <p className="muted small">{t('words.mine.exists')}</p>}
      <div className="actions"><Btn onClick={close}>{t('common.cancel')}</Btn><button className="btn primary" type="submit">{t('words.mine.save')}</button></div>
    </form>
  )
}

export function WordScreen({ id }: { id: string }) {
  const { t } = useI18n()
  useLearner()
  const w = library().word(id)
  if (!w) return <NotFound up="words" />
  return (
    <Page up="words">
      <div className="card"><WordCard word={w} /></div>
      {w.kind === 'mine' && <Btn kind="danger" icon="trash" onClick={() => { back('words/mine'); removeMyWord(w.id) }}>{t('words.mine.remove')}</Btn>}
    </Page>
  )
}
