import { useEffect, useMemo, useState, type MouseEvent } from 'react'
import { library, queueItem, recordStory } from '../model'
import { glossOf, isName, minutes, segments } from '../core/text'
import { LEVELS, russianFirst, type Story } from '../core/types'
import { useI18n } from '../i18n'
import { hush, speak, useStorySpeech, useVoices } from '../speech'
import { useLearner } from '../store'
import { Btn, Chip, Icon, Page, Section } from '../ui/kit'
import { NotFound } from './NotFound'
import './reading.css'

export function ReadingScreen() {
  const { t } = useI18n()
  const { stories } = useLearner()
  return (
    <Page title={t('section.reading')}>
      {LEVELS.map((level) => <Section key={level} title={t('grammar.level', level)}><div className="list">{library().storiesAt(level).map((s) => (
        <a key={s.id} href={`#/story/${s.id}`} className="li"><span className="lead"><Icon name={s.kind} /></span><span className="grow"><span className="strong block" lang="en">{s.title.en}</span><span className="muted small block" lang="ru">{s.title.ru}</span><span className="faint small block">{t('reading.meta', s.words, minutes(s))}</span></span>{stories.has(s.id) && <span className="good row"><Icon name="right" /><span className="vh">{t('reading.read')}</span></span>}<Icon name="next" size={16} /></a>
      ))}</div></Section>)}
    </Page>
  )
}

interface Spot { sentence: number; segment: number }
export function StoryScreen({ id }: { id: string }) {
  const s = library().story(id)
  return s ? <Reader key={id} s={s} /> : <NotFound up="reading" />
}
function Reader({ s }: { s: Story }) {
  const { t } = useI18n()
  const speech = useStorySpeech()
  const sound = useVoices().length > 0
  const [spot, setSpot] = useState<Spot | null>(null)
  const [translated, setTranslated] = useState(false)
  useEffect(() => hush, [])
  const both = russianFirst(s.level) || translated
  const lines = useMemo(() => s.paragraphs.flat(), [s])
  const parts = useMemo(() => lines.map((x) => segments(x.en)), [lines])
  const starts = useMemo(() => s.paragraphs.map((_, i) => s.paragraphs.slice(0, i).reduce((n, p) => n + p.length, 0)), [s])
  const pick = (e: MouseEvent) => {
    const at = (e.target as HTMLElement).dataset?.w?.split('/').map(Number)
    if (at) setSpot(spot?.sentence === at[0] && spot?.segment === at[1] ? null : { sentence: at[0]!, segment: at[1]! })
  }
  const sentence = (n: number) => (
    <span className={speech.sentence === n ? 'spoken' : ''} lang="en">{parts[n]!.map((x, i) => (!x.isWord ? x.text : (
      <span key={i} data-w={`${n}/${i}`} className={['w', glossOf(s, x.text) && 'gloss', spot?.sentence === n && spot.segment === i ? 'on' : speech.sentence === n && speech.word !== null && speech.word >= x.start && speech.word < x.end && 'said'].filter(Boolean).join(' ')}>{x.text}</span>
    )))}</span>
  )
  return (
    <Page up="reading" title={<span lang="en">{s.title.en}</span>} sub={<><span lang="ru">{s.title.ru}</span><br /><span className="small">{s.level} · {t(`reading.kind.${s.kind}`)} · {t('reading.meta', s.words, minutes(s))}</span></>}>
      <div className="row wrap">
        {sound && <Btn icon={speech.active && !speech.paused ? 'pause' : 'play'} onClick={() => (speech.active ? speech.toggle() : speech.play(lines.map((x) => x.en), spot?.sentence ?? 0))}>{t(speech.active && !speech.paused ? 'reading.pause' : 'reading.listen')}</Btn>}
        {speech.active && <Btn icon="stop" onClick={hush}>{t('reading.stop')}</Btn>}
        {!russianFirst(s.level) && <Btn icon="translate" on={translated} aria-pressed={translated} onClick={() => setTranslated(!translated)}>{t('reading.translation')}</Btn>}
      </div>
      <div className={`story ${both ? 'both' : ''}`} onClick={pick}>{s.paragraphs.map((p, i) => {
        const who = p[0]?.speaker
        return both ? <div key={i} className="para">{p.map((x, j) => <div key={j}><p>{j === 0 && who && <b>{who}: </b>}{sentence(starts[i]! + j)}</p><p className="ru" lang="ru">{x.ru}</p></div>)}</div>
          : <p key={i} className="para">{who && <b>{who}: </b>}{p.map((_, j) => <span key={j}>{sentence(starts[i]! + j)} </span>)}</p>
      })}</div>
      <p className="faint small">{t('reading.tapHint')}</p>
      <Questions s={s} />
      {spot && <><div className="word-space" /><WordPanel s={s} spot={spot} text={parts[spot.sentence]![spot.segment]!.text} ru={both ? null : lines[spot.sentence]!.ru} close={() => setSpot(null)} /></>}
    </Page>
  )
}
/** The card of a tapped word stays above the tabs, so the text is never covered as a whole. */
function WordPanel({ s, text, ru, close }: { s: Story; spot: Spot; text: string; ru: string | null; close: () => void }) {
  const { t } = useI18n()
  const l = useLearner()
  const sound = useVoices().length > 0
  const item = isName(s, text) ? undefined : library().itemOf(text)
  const meaning = glossOf(s, text) ?? item?.meanings[0]?.ru
  return (
    <div className="word-panel" role="dialog" aria-label={text}>
      <div className="row">
        <p className="grow"><b className="lemma" lang="en">{text}</b>{item && item.lemma.toLowerCase() !== text.toLowerCase() && <span className="muted" lang="en"> → {item.lemma}</span>}</p>
        {sound && <button type="button" className="speak" aria-label={t('session.listen')} onClick={() => speak(item?.lemma ?? text)}><Icon name="sound" /></button>}
        <Btn kind="plain" icon="close" aria-label={t('common.close')} onClick={close} />
      </div>
      <p className="strong" lang="ru">{meaning ?? (isName(s, text) ? <span className="muted">{t('reading.name')}</span> : null)}</p>
      {item && !russianFirst(s.level) && item.definition && <p className="muted small" lang="en">{item.definition}</p>}
      {ru && <p className="muted small" lang="ru">{ru}</p>}
      {item && (l.cards.has(item.id) ? <div><Chip icon="check">{t('reading.inReviews')}</Chip></div> : l.isQueued(item.id) ? <div><Chip icon="clock">{t('reading.queued')}</Chip></div> : <Btn kind="primary" onClick={() => queueItem(item.id)}>{t('reading.addToReviews')}</Btn>)}
    </div>
  )
}
function Questions({ s }: { s: Story }) {
  const { t } = useI18n()
  const [answers, setAnswers] = useState<Record<number, number>>({})
  const [ru, setRu] = useState<Record<number, boolean>>({})
  const right = (a: Record<number, number>) => s.questions.filter((q, i) => a[i] === q.answer).length
  const all = Object.keys(answers).length === s.questions.length
  const choose = (q: number, o: number) => {
    if (answers[q] !== undefined) return
    const next = { ...answers, [q]: o }
    setAnswers(next)
    if (Object.keys(next).length === s.questions.length) recordStory(s, right(next))
  }
  return (
    <Section title={t('reading.questions')}>
      {s.questions.map((q, i) => (
        <div key={i} className="stack sm question"><div className="row top"><p className="strong grow" lang="en">{i + 1}. {q.prompt.en}</p>{!russianFirst(s.level) && <Btn kind="plain" icon="translate" aria-label={t('reading.translation')} aria-pressed={!!ru[i]} onClick={() => setRu({ ...ru, [i]: !ru[i] })} />}</div>
          {(russianFirst(s.level) || ru[i]) && <p className="muted" lang="ru">{q.prompt.ru}</p>}
          <div className="options">{q.options.map((o, j) => {
            const a = answers[i]
            const state = a === undefined ? '' : j === q.answer ? 'right' : j === a ? 'wrong' : ''
            return <button key={j} type="button" className={`option ${state}`} disabled={a !== undefined} onClick={() => choose(i, j)}><span className="grow" lang="en">{o}</span>{state && <Icon name={state as 'right'} size={22} />}</button>
          })}</div>
        </div>
      ))}
      {all && <div className="card row"><span className="good row"><Icon name="right" size={30} /></span><div className="grow"><p className="strong">{t('reading.done')}</p><p className="muted small">{t('reading.score', right(answers), s.questions.length)}</p></div><Btn onClick={() => setAnswers({})}>{t('reading.again')}</Btn></div>}
    </Section>
  )
}
