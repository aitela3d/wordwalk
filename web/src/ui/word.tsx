import { useState, type ReactNode } from 'react'
import { useToday } from '../model'
import { bandOf, bandTitle } from '../core/library'
import { dueDay, isLearned, isWeak, type Card } from '../core/memory'
import { levelOf, russianFirst, type Level, type Pair, type Word } from '../core/types'
import { useI18n, type Key } from '../i18n'
import { speak, useVoices } from '../speech'
import { useLearner } from '../store'
import { Chip, Icon } from './kit'

export function Speak({ text, big }: { text: string; big?: boolean }) {
  const { t } = useI18n()
  if (!useVoices().length) return null
  return <button type="button" className={`speak ${big ? 'big' : ''}`} aria-label={`${t('word.listen')}: ${text}`} onClick={() => speak(text)}><Icon name="sound" /></button>
}
/** English with Russian: always visible at A1–A2, from B1 after a tap (SPEC §6.6). */
export function PairRow({ pair, level }: { pair: Pair; level: Level }) {
  const { t } = useI18n()
  const [shown, show] = useState(false)
  return (
    <div className="pair"><Speak text={pair.en} />
      <div className="grow"><p lang="en">{pair.en}</p>{pair.ru && (russianFirst(level) || shown ? <p className="muted" lang="ru">{pair.ru}</p> : <button type="button" className="link small" onClick={() => show(true)}>{t('word.showTranslation')}</button>)}</div>
    </div>
  )
}
const Part = ({ title, children }: { title: string; children: ReactNode }) => <div className="stack xs part"><h4 className="caps">{title}</h4>{children}</div>

export function Status({ card }: { card: Card | undefined }) {
  const { t } = useI18n()
  const today = useToday()
  const { settings } = useLearner()
  if (!card) return <Chip>{t('word.status.new')}</Chip>
  if (isLearned(card)) return <Chip icon="check" kind="good">{t('word.status.learned')}</Chip>
  const days = dueDay(card, settings.desiredRetention) - today
  return days <= 0 ? <Chip icon="clock" kind="accent">{t('word.status.due')}</Chip> : <Chip icon="clock">{t('word.status.inDays', days)}</Chip>
}
const REGISTER = { formal: 'register.formal', informal: 'register.informal', 'very-informal': 'register.veryInformal' } as const

/** The word card (SPEC §6.3). `compact` is the short card of a session; a leech keeps all its examples there. */
export function WordCard({ word: w, compact }: { word: Word; compact?: boolean }) {
  const { t } = useI18n()
  const card = useLearner().cards.get(w.id)
  const weak = isWeak(card)
  const full = !compact || weak
  const level = levelOf(w)
  const facts = [
    w.kind === 'word' ? `#${w.rank} · ${bandTitle(bandOf(w.rank))}` : w.kind === 'spoken' ? t('word.spokenRank', w.spokenRank ?? 0) : w.kind === 'mine' ? t('word.mine') : w.category && t(`category.${w.category}`),
    w.kind !== 'mine' && level, ...w.pos.map((p) => t(`pos.${p}` as Key)),
  ].filter(Boolean)
  const register = w.register && w.register !== 'neutral' ? t(REGISTER[w.register]) : null
  const tags = w.tags.filter((x) => x === 'spoken' || (x === 'informal' && !w.register)).map((x) => t(`tag.${x}` as Key))
  return (
    <div className="stack word-card">
      <div className="stack xs">
        <div className="row"><h2 className="lemma grow" lang="en">{w.lemma}</h2><Speak text={w.lemma} big /></div>
        <p className="muted small">{facts.join(' · ')}</p>
        <div className="tags tight"><Status card={card} />{register && <Chip>{register}</Chip>}{tags.map((x) => <Chip key={x}>{x}</Chip>)}{weak && <Chip kind="bad">{t('tag.weak')}</Chip>}</div>
      </div>
      {w.full && <Part title={t('word.fullForm')}><p className="strong" lang="en">{w.full.join(' · ')}</p></Part>}
      <ol className="meanings">{w.meanings.map((m, i) => <li key={i}><span className="strong">{m.ru}</span>{m.hint && <span className="muted"> {m.hint}</span>}</li>)}</ol>
      {w.note && <p className="row top muted small"><Icon name="tip" />{w.note}</p>}
      {w.verb && <Part title={t('word.verbForms')}><p lang="en">{[w.lemma, w.verb.past.join(' / '), w.verb.participle.join(' / ')].map((x, i) => <span key={i}>{i > 0 && <span className="faint"> – </span>}<span className={i && w.verb!.irregular ? 'accent strong' : ''}>{x}</span></span>)} {w.verb.irregular && <span className="muted small">({t('word.irregular')})</span>}</p></Part>}
      {full && w.collocations.length > 0 && <Part title={t('word.collocations')}>{w.collocations.map((p) => <PairRow key={p.en} pair={p} level={level} />)}</Part>}
      {!compact && w.synonyms.length > 0 && <Part title={t('word.synonyms')}><p lang="en">{w.synonyms.join(', ')}</p></Part>}
      {w.examples.length > 0 && <Part title={t('word.examples')}>{weak && compact && <p className="muted small">{t('session.leech')}</p>}{w.examples.slice(0, full ? undefined : 1).map((p) => <PairRow key={p.en} pair={p} level={level} />)}</Part>}
      {!compact && level >= 'B1' && w.definition && <Part title={t('word.definition')}><p className="muted" lang="en">{w.definition}</p></Part>}
    </div>
  )
}
