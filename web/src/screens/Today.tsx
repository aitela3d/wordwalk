import { useState } from 'react'
import { freshCelebration, pathProgress, planOf, skipPlacement, useToday } from '../model'
import type { PathStep } from '../core/path'
import { useI18n, type I18n, type Key } from '../i18n'
import { lineOf, moodOf, type Moment } from '../mascot'
import { isIOS, isInstalled } from '../platform'
import { setPrefs, usePrefs } from '../prefs'
import { log, useLearner } from '../store'
import { continuePath, startPlacement, startSession } from '../study/current'
import { useSync } from '../sync'
import { Biscuit, Bubble } from '../ui/biscuit'
import { Btn, Icon, type IconName } from '../ui/kit'
import { SyncForm, SyncState } from './Settings'
import './today.css'

/** Nothing was ever studied here: the first visit. */
export const isNew = () => log.learner.placement === null && log.learner.cards.size === 0 && log.learner.days.size === 0

export function nextText({ t }: I18n, s: PathStep | null) {
  return !s ? t('notice.pathDone') : s.kind === 'checkpoint' ? t('path.next.checkpoint', s.level) : t(`path.next.${s.kind}`, s.unit.number)
}

export function TodayScreen() {
  const i18n = useI18n()
  const { t, num } = i18n
  const day = useToday()
  const l = useLearner()
  if (isNew()) return <Welcome />
  const plan = planOf({ kind: 'walk' })
  const reviews = plan.filter((x) => x.stage === 'review').length
  const weak = planOf({ kind: 'weak' }).length
  const next = pathProgress().next
  const party = freshCelebration()
  const moment: Moment = party?.moment ?? (l.streakLost(day) ? 'streakLost' : new Date().getHours() >= 18 && !l.days.has(day) ? 'evening' : l.goalMet(day) ? 'goalMet' : plan.length ? 'greeting' : 'allDone')
  const xp = l.xp(day)
  const goal = l.settings.dailyGoalXP
  const streak = l.streak(day)
  const line = (icon: IconName, title: string, note: string | null, run: () => void, off = false) => (
    <button type="button" className="li" disabled={off} onClick={run}><span className="lead"><Icon name={icon} /></span><span className="grow">{title}{note && <span className="muted small" style={{ display: 'block' }}>{note}</span>}</span><Icon name="next" size={16} /></button>
  )
  return (
    <div className="page today">
      <h1 className="vh">{t('section.today')}</h1>
      <div className="hero"><Bubble text={t(lineOf(moment, party?.seed ?? day))} /><Biscuit mood={moodOf(moment)} /></div>
      <div className="pairbox">
        <div className="card stat"><span className={streak ? 'flame on' : 'flame'}><Icon name="flame" size={34} /></span><div><p className="strong">{t('today.streakDays', streak)}</p><p className="muted small">{t('today.bestStreak', l.bestStreak)}</p></div></div>
        <div className="card stat"><Ring value={goal ? xp / goal : 0} /><div><p className="strong num">{num(xp)} / {num(goal)} XP</p><p className="muted small">{t('today.goalCaption')}</p></div></div>
      </div>
      <div className="stack sm">
        <Btn kind="primary" size="big" icon="today" disabled={!plan.length} onClick={() => startSession({ kind: 'walk' })}>{t('today.startWalk')}</Btn>
        <p className="muted small center">{plan.length ? t('today.planSummary', reviews, plan.length - reviews) : t('today.allDone')}</p>
      </div>
      <div className="list">
        {line('path', t('today.continuePath'), nextText(i18n, next), continuePath)}
        {line('sync', t('today.reviewsOnly'), null, () => startSession({ kind: 'reviews' }), !reviews)}
        {line('weak', t('today.weakWords'), null, () => startSession({ kind: 'weak' }), !weak)}
        {l.placement?.skipped !== false && l.cards.size < 50 && line('stats', t('today.takePlacement'), null, startPlacement)}
      </div>
      <InstallCard />
    </div>
  )
}
export function Ring({ value, size = 38 }: { value: number; size?: number }) {
  const r = 15.5, c = 2 * Math.PI * r
  return <svg className="ring" viewBox="0 0 38 38" width={size} height={size} aria-hidden="true"><circle cx="19" cy="19" r={r} /><circle cx="19" cy="19" r={r} className="on" strokeDasharray={c} strokeDashoffset={c * (1 - Math.min(Math.max(value, 0), 1))} style={value > 0 ? undefined : { opacity: 0 }} /></svg>
}

/* ---- Adding to the Home Screen ---- */

const STEPS = ['install.step1', 'install.step2', 'install.step3', 'install.step4'] as const
const InstallSteps = () => { const { t } = useI18n(); return isIOS() ? <ol className="steps">{STEPS.map((k, i) => <li key={k}><span>{t(k)}{i === 1 && <Icon name="share" />}</span></li>)}</ol> : <p>{t('install.other')}</p> }
function InstallCard() {
  const { t } = useI18n()
  if (usePrefs().installHidden || isInstalled()) return null
  return <div className="card stack sm"><h2>{t('install.title')}</h2><p className="muted">{t('install.why')}</p><InstallSteps /><Btn onClick={() => setPrefs({ installHidden: true })}>{t('install.hide')}</Btn></div>
}

/* ---- First visit ---- */

function Welcome() {
  const { t } = useI18n()
  const [mac, setMac] = useState(false)
  const st = useSync()
  // The page in Safari and the app on the Home Screen keep separate progress, so the icon comes first.
  if (isIOS() && !isInstalled() && !usePrefs().installHidden) {
    return (
      <div className="page today">
        <div className="hero"><Biscuit mood="greeting" /></div>
        <div className="stack sm"><h1 className="center">{t('install.title')}</h1><p className="muted center">{t('install.why')}</p></div>
        <div className="card"><InstallSteps /></div>
        <Btn kind="plain" onClick={() => setPrefs({ installHidden: true })}>{t('install.later')}</Btn>
      </div>
    )
  }
  const choice = (icon: IconName, key: 'mac' | 'test' | 'zero', run: () => void) => <button type="button" className="li big" onClick={run}><span className="badge"><Icon name={icon} size={22} /></span><span className="grow"><span className="strong">{t(`welcome.${key}`)}</span><span className="muted small" style={{ display: 'block' }}>{t(`welcome.${key}Hint` as Key)}</span></span><Icon name="next" size={16} /></button>
  const on = st.state !== 'off'
  return (
    <div className="page today">
      <div className="hero"><Biscuit mood="greeting" /></div>
      <div className="stack xs center"><h1>{t('welcome.title')}</h1><p className="muted">{t('welcome.text')}</p></div>
      {mac || on ? <>
        <div className="list">{on && st.error !== 'token' ? <SyncState /> : <SyncForm />}</div>
        {on && st.state === 'idle' && <p className="muted small center">{t('welcome.waiting')}</p>}
        {!on && <Btn kind="plain" onClick={() => setMac(false)}>{t('back')}</Btn>}
      </> : <div className="list">{choice('sync', 'mac', () => setMac(true))}{choice('stats', 'test', startPlacement)}{choice('today', 'zero', skipPlacement)}</div>}
      <p className="center small"><button type="button" className="link" onClick={() => setPrefs({ lang: t('back') === 'Back' ? 'ru' : 'en' })}>{t('back') === 'Back' ? 'Русский' : 'English'}</button></p>
    </div>
  )
}
