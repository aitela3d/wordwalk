import { useMemo, useState } from 'react'
import { library, pathPlan, pathProgress, useToday } from '../model'
import { dateOfDay } from '../core/day'
import { playerLevel } from '../core/learner'
import { dueDay, isLearned, isWeak } from '../core/memory'
import { LEVELS, type ItemKind } from '../core/types'
import { useI18n } from '../i18n'
import { useLearner } from '../store'
import { startSession } from '../study/current'
import { Bar, Btn, Page } from '../ui/kit'
import './stats.css'

/** Bars for the days in a row. A tap shows the exact number under the chart. */
function Bars({ days, label }: { days: { name: string; full: string; value: number; strong: boolean }[]; label: string }) {
  const [at, setAt] = useState(days.length - 1)
  const top = Math.max(...days.map((d) => d.value), 1)
  return (
    <div className="stack xs">
      <div className="bars" role="group" aria-label={label} style={{ gridTemplateColumns: `repeat(${days.length}, 1fr)` }}>{days.map((d, i) => (
        <button key={i} type="button" className={`${d.strong ? 'strong-bar' : ''} ${i === at ? 'at' : ''}`} aria-label={d.full} aria-pressed={i === at} onClick={() => setAt(i)}><span className="track"><i style={{ height: d.value ? `max(4px, ${(d.value / top) * 100}%)` : 0 }} /></span><span className="tick num">{d.name}</span></button>
      ))}</div>
      <p className="small strong center" aria-live="polite">{days[at]?.full}</p>
    </div>
  )
}

export function StatsScreen() {
  const { t, num, percent, date } = useI18n()
  const l = useLearner()
  const today = useToday()
  const lib = library()
  const { cards, settings } = l
  const count = (kind: ItemKind) => { const all = lib.words.filter((w) => w.kind === kind); return [all.filter((w) => isLearned(cards.get(w.id))).length, all.length] as const }
  const ngsl = lib.ngsl
  const learned = ngsl.filter((w) => isLearned(cards.get(w.id)))
  const freq = useMemo(() => ngsl.reduce((n, w) => n + w.freq, 0), [lib])
  const share = (x: number | null) => (x === null ? '—' : percent(x))
  const of = (kind: ItemKind) => count(kind).map((x) => num(x)).join('/')
  const tiles: [string, string][] = [
    [num([...cards].filter(([id, c]) => lib.word(id) && !isLearned(c)).length), t('stats.inProgress')], [percent(freq ? learned.reduce((n, w) => n + w.freq, 0) / freq : 0, 1), t('stats.coverage')],
    [of('phrase'), t('stats.phrasesLearned')], [of('contraction'), t('stats.contractionsLearned')], [of('spoken'), t('stats.spokenLearned')], [num([...cards.values()].filter(isWeak).length), t('stats.weak')],
    [share(l.accuracy(7, today)), t('stats.accuracy7')], [share(l.accuracy(30, today)), t('stats.accuracy30')], [num(l.streak(today)), t('stats.streak')], [num(l.bestStreak), t('stats.bestStreak')],
    [num(l.totalReviews), t('stats.reviews')], [num(l.stories.size), t('stats.stories')], [num(playerLevel(l.totalXP).level), t('stats.playerLevel')], [`${num(l.completedUnits.size)}/${num(pathPlan().units.length)}`, t('stats.units')],
  ]
  const xp = Array.from({ length: 14 }, (_, i) => {
    const d = today - 13 + i
    const day = dateOfDay(d)
    return { name: String(day.getUTCDate()), full: t('stats.xpDay', date(day, { day: 'numeric', month: 'long' }), l.xp(d)), value: l.xp(d), strong: l.goalMet(d) }
  })
  const due = Array<number>(7).fill(0)
  for (const [id, c] of cards) { const k = Math.max(dueDay(c, settings.desiredRetention) - today, 0); if (k < 7 && lib.word(id)) due[k]!++ }
  const weak = [...cards].filter(([, c]) => isWeak(c)).sort(([a, x], [b, y]) => y.lapses - x.lapses || (a < b ? -1 : 1)).flatMap(([id]) => lib.word(id) ?? []).slice(0, 12)
  const level = pathProgress().level
  return (
    <Page up="more" title={t('section.stats')}>
      <div className="card stack sm"><h2>{t('stats.ngsl')}</h2><p><span className="num hero-n">{num(learned.length)}</span> <span className="muted">{t('stats.ofWords', ngsl.length)}</span></p><Bar value={learned.length / Math.max(ngsl.length, 1)} label={t('stats.ngsl')} /><p className="muted small">{t('stats.learnedHint')}</p></div>
      <div className="tiles two">{tiles.map(([v, label]) => <div key={label} className="card tile"><p className="num big">{v}</p><p className="muted small">{label}</p></div>)}</div>
      <div className="card stack sm"><div className="row between"><h2>{t('stats.levelTitle')}</h2>{level && <span className="accent strong">{t('stats.currentLevel', level)}</span>}</div>
        <div className="levels">{LEVELS.map((x) => {
          const best = l.bestCheckpointScore.get(x)
          const ok = l.passedCheckpoints.has(x)
          return <div key={x}><p className="strong">{x}</p><p className={`num strong ${best === undefined ? 'faint' : ok ? 'good' : 'bad'}`}>{best === undefined ? '—' : percent(best)}</p><p className="muted tiny">{t(best === undefined ? 'stats.checkpointNotTaken' : ok ? 'stats.checkpointPassed' : 'stats.checkpointFailed')}</p></div>
        })}</div>
      </div>
      <div className="card stack sm"><h2>{t('stats.xpTitle')}</h2><Bars label={t('stats.xpTitle')} days={xp} /><p className="muted small">{t('stats.xpHint')}</p></div>
      <div className="card stack sm"><h2>{t('stats.forecast')}</h2>
        <div className="bars seven">{due.map((n, i) => { const day = dateOfDay(today + i); return <div key={i} className="strong-bar"><span className="small num muted">{num(n)}</span><span className="track"><i style={{ height: n ? `max(4px, ${(n / Math.max(...due, 1)) * 100}%)` : 0 }} /></span><span className="tick">{i ? date(day, { weekday: 'short' }) : t('stats.today')}</span></div> })}</div>
      </div>
      <div className="card stack sm"><div className="row between"><h2>{t('stats.weakTitle')}</h2>{weak.length > 0 && <Btn size="sm" onClick={() => startSession({ kind: 'weak' })}>{t('stats.weakPractice')}</Btn>}</div>
        {weak.length ? weak.map((w) => <a key={w.id} href={`#/word/${encodeURIComponent(w.id)}`} className="weak-row"><b lang="en">{w.lemma}</b> <span className="muted" lang="ru">{w.meanings[0]?.ru}</span></a>) : <p className="muted small">{t('stats.weakEmpty')}</p>}
      </div>
    </Page>
  )
}
