import { useLayoutEffect, useRef, useState } from 'react'
import { library, openChest, pathPlan, pathProgress } from '../model'
import { PASS_MARK, XP, chestAfter, checkpointChest, type ChestState, type PathStep, type Unit } from '../core/path'
import { CHECKPOINT_MIX, UNIT_MIX, total } from '../core/quiz'
import type { Level } from '../core/types'
import { useI18n } from '../i18n'
import { scrollOf } from '../router'
import { useLearner } from '../store'
import { continuePath, startStep } from '../study/current'
import { Biscuit } from '../ui/biscuit'
import { Bar, Btn, Dialog, Icon, Page } from '../ui/kit'
import { NotFound } from './NotFound'
import { Ring, nextText } from './Today'
import './path.css'

export function PathScreen() {
  const i18n = useI18n()
  const { t, l, percent } = i18n
  useLearner()
  const p = pathProgress()
  const [chest, setChest] = useState<string | null>(null)
  const here = useRef<HTMLAnchorElement>(null)
  // The first look at the map starts where the learner is.
  useLayoutEffect(() => { if (!scrollOf() && p.currentIndex > 1) here.current?.scrollIntoView({ block: 'center' }) }, [])
  const chestNode = (id: string) => {
    const s = p.chest(id)
    return <button type="button" className={`node chest ${s}`} onClick={() => setChest(id)}><span className="mark-box"><Icon name="gift" size={17} /></span><span>{t(s === 'ready' ? 'path.chest.ready' : s === 'opened' ? 'path.chest.opened' : 'path.chest')}</span></button>
  }
  return (
    <Page title={t('section.path')}>
      <div className="stack sm"><Btn kind="primary" size="big" icon="path" disabled={!p.next} onClick={continuePath}>{t('today.continuePath')}</Btn><p className="muted small center">{nextText(i18n, p.next)}</p></div>
      {p.plan.levels.map((level) => (
        <section key={level} className="stack sm"><h2>{t('path.level', level)}</h2>
          <div className="map">
            {p.plan.at(level).map((u) => {
              const s = p.of(u)
              const now = p.current === u
              const c = chestAfter(u)
              const title = library().topic(u.topic)
              return <div key={u.id} className="contents">
                <a href={`#/unit/${u.id}`} ref={now ? here : undefined} className={`node ${s.status} ${now ? 'now' : ''}`} aria-current={now ? 'step' : undefined}>
                  <span className="mark-box">{s.status === 'done' ? <Icon name={s.perfect ? 'star' : 'check'} /> : s.status === 'locked' ? <Icon name="lock" size={17} /> : <><Ring value={s.fraction} size={42} /><b className="num">{u.number}</b></>}</span>
                  <span className="grow"><span className="strong">{title ? l(title.title) : u.id}</span><span className="muted small block">{now ? <span className="accent">{t('path.now')} · </span> : ''}{t('path.unitSubtitle', u.number, u.items.length)}</span></span><Icon name="next" size={16} />
                </a>
                {c && chestNode(c)}
              </div>
            })}
            <a href={`#/checkpoint/${level}`} className={`node check ${p.passed(level) ? 'done' : ''}`}><span className="mark-box square"><Icon name="flag" /></span><span className="grow"><span className="strong">{t('path.checkpoint', level)}</span>{p.best(level) !== undefined && <span className="muted small block">{t('path.bestScore', percent(p.best(level)!))}</span>}</span><Icon name="next" size={16} /></a>
            {chestNode(checkpointChest(level))}
          </div>
        </section>
      ))}
      <Dialog open={chest !== null} onClose={() => setChest(null)} label={t('path.chest.title')} sheet>{chest && <Chest id={chest} state={p.chest(chest)} close={() => setChest(null)} />}</Dialog>
    </Page>
  )
}
function Chest({ id, state, close }: { id: string; state: ChestState; close: () => void }) {
  const { t } = useI18n()
  return (
    <div className="stack center chest-card">
      {state === 'locked' ? <span className="big-gift"><Icon name="gift" size={96} /></span> : <span><Biscuit mood={state === 'opened' ? 'joy' : 'surprise'} height={170} /></span>}
      <h2>{t(state === 'opened' ? 'path.chest.openedTitle' : 'path.chest.title')}</h2>
      <p className="muted">{state === 'ready' ? t('path.chest.readyInfo', XP.chest) : t(state === 'locked' ? 'path.chest.lockedInfo' : 'path.chest.openedInfo')}</p>
      {state === 'ready' ? <Btn kind="primary" size="big" onClick={() => openChest(id)}>{t('path.chest.open')}</Btn> : <Btn size="big" onClick={close}>{t('common.close')}</Btn>}
    </div>
  )
}

const Card = ({ n, title, done, note, children }: { n: number; title: string; done: boolean; note: string; children?: React.ReactNode }) => (
  <div className="card step"><span className={`step-n ${done ? 'done' : ''}`}>{done ? <Icon name="check" size={16} /> : n}</span><div className="grow stack sm"><div><h2>{title}</h2><p className="muted">{note}</p></div>{children}</div></div>
)
export function UnitScreen({ id }: { id: string }) {
  const { t, l, percent } = useI18n()
  const { cards } = useLearner()
  const [all, setAll] = useState(false)
  const unit = pathPlan().unit(id)
  if (!unit) return <NotFound up="path" />
  const p = pathProgress()
  const s = p.of(unit)
  const lib = library()
  const topic = lib.topic(unit.topic)
  const story = lib.storyOf(unit.id)
  const locked = s.status === 'locked'
  const run = (kind: Exclude<PathStep['kind'], 'checkpoint'>) => () => startStep({ kind, unit: unit as Unit })
  return (
    <Page up="path" title={topic ? l(topic.title) : unit.id} sub={t('path.unitHeader', unit.number, unit.level)}>
      <Bar value={s.fraction} done={s.status === 'done'} />
      {locked && <p className="row muted"><Icon name="lock" />{t('path.locked')}</p>}
      <Card n={1} title={t('path.step.words')} done={s.wordsDone} note={t('path.wordsProgress', s.introduced, s.total)}>
        {!s.wordsDone && <Btn kind="primary" disabled={locked} onClick={run('words')}>{t('path.learn')}</Btn>}
        <div className="tags chips">{unit.items.slice(0, all ? undefined : 24).map((w) => <a key={w} href={`#/word/${encodeURIComponent(w)}`} lang="en" className={`mini ${cards.has(w) ? 'on' : ''}`}>{lib.word(w)?.lemma}</a>)}</div>
        {unit.items.length > 24 && <button type="button" className="link" onClick={() => setAll(!all)}>{t(all ? 'path.showLess' : 'path.showAll')}</button>}
      </Card>
      <Card n={2} title={t('path.step.grammar')} done={s.grammarDone} note={topic?.summary ?? ''}>
        {s.grammar > 0 && !s.grammarDone && <Bar value={s.grammar} />}
        <div className="row wrap"><a className="btn" href={`#/topic/${unit.topic}`}>{t('path.reference')}</a><Btn kind={s.wordsDone && !s.grammarDone ? 'primary' : undefined} disabled={locked} onClick={run('grammar')}>{t('grammar.practice')}</Btn></div>
      </Card>
      <Card n={3} title={t('path.step.story')} done={s.storyRead} note={story ? `${story.title.en} · ${story.title.ru}` : t('path.storyLater')}>{story && <div><Btn disabled={locked} onClick={run('story')}>{t('path.read')}</Btn></div>}</Card>
      <Card n={4} title={t('path.step.review')} done={s.status === 'done'} note={s.best !== undefined ? t('path.reviewBest', percent(s.best)) : s.canReview ? t('path.reviewInfo', total(UNIT_MIX), PASS_MARK * 100) : t('path.reviewLocked')}>
        <div><Btn kind={s.canReview ? 'primary' : undefined} disabled={!s.canReview} onClick={run('review')}>{t('path.startReview')}</Btn></div>
      </Card>
    </Page>
  )
}
export function CheckpointScreen({ level }: { level: Level }) {
  const { t, percent } = useI18n()
  useLearner()
  const p = pathProgress()
  if (!p.plan.levels.includes(level)) return <NotFound up="path" />
  const passed = p.passed(level)
  const can = p.canCheckpoint(level)
  return (
    <Page up="path">
      <div className="stack center"><span><Biscuit mood={passed ? 'pride' : 'thinking'} height={210} /></span><h1>{t('path.checkpoint', level)}</h1>
        {passed && <p className="good row center-row"><Icon name="right" />{t('path.checkpointPassed')}</p>}
        <p>{t('path.checkpointInfo', total(CHECKPOINT_MIX), PASS_MARK * 100)}</p>
        {p.best(level) !== undefined && <p className="muted">{t('path.bestScore', percent(p.best(level)!))}</p>}
        <Btn kind="primary" size="big" disabled={!can} onClick={() => startStep({ kind: 'checkpoint', level })}>{t(passed ? 'path.retakeCheckpoint' : 'path.startCheckpoint')}</Btn>
        {!can && <p className="muted small">{t('path.checkpointLocked')}</p>}
      </div>
    </Page>
  )
}
