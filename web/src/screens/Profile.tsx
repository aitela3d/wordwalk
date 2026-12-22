import { freshCelebration, library, useToday } from '../model'
import { ACHIEVEMENTS, GROUPS, meter, type Achievement } from '../core/achievements'
import { dateOfDay } from '../core/day'
import { playerLevel } from '../core/learner'
import { useI18n, type Key } from '../i18n'
import { lineOf, moodOf } from '../mascot'
import { useLearner } from '../store'
import { Biscuit, Bubble } from '../ui/biscuit'
import { Bar, Icon, Page, Section, type IconName } from '../ui/kit'
import './study.css'
import './stats.css'

const ICON: Record<Achievement['group'], IconName> = { words: 'words', collections: 'dialogue', streak: 'flame', checkpoints: 'flag', reviews: 'sync', reading: 'reading', path: 'path' }
export function ProfileScreen() {
  const { t, num, date } = useI18n()
  const l = useLearner()
  const today = useToday()
  const level = playerLevel(l.totalXP)
  const measure = meter(l, library())
  const party = freshCelebration()
  const moment = party?.moment ?? 'profile'
  const got = ACHIEVEMENTS.filter((a) => l.achievements.has(a.id)).length
  const tiles: [string, Key][] = [[num(l.streak(today)), 'profile.streak'], [num(l.bestStreak), 'profile.bestStreak'], [`${got}/${ACHIEVEMENTS.length}`, 'profile.achievements'], [num(l.stories.size), 'profile.stories']]
  return (
    <Page up="more" title={t('section.profile')}>
      <div className="card stack sm">
        <div className="buddy small"><Biscuit mood={moodOf(moment)} /><Bubble tail="left" text={t(lineOf(moment, party?.seed ?? today))} /></div>
        <p className="level-n">{t('profile.level', level.level)}</p><Bar value={level.fraction} />
        <div className="row between small muted"><span>{t('profile.toNext', level.size - level.into, level.level + 1)}</span><span>{t('profile.totalXP', l.totalXP)}</span></div>
      </div>
      <div className="tiles two">{tiles.map(([v, k]) => <div key={k} className="card tile"><p className="num big">{v}</p><p className="muted small">{t(k)}</p></div>)}</div>
      {GROUPS.map((g) => <Section key={g} title={t(`profile.group.${g}`)}><div className="awards">{ACHIEVEMENTS.filter((a) => a.group === g).map((a) => {
        const day = l.achievements.get(a.id)
        const p = measure(a)
        return (
          <div key={a.id} className={`card award ${day === undefined ? 'off' : ''}`}><span className="badge"><Icon name={day === undefined ? 'lock' : ICON[g]} size={22} /></span>
            <div className="grow stack xs"><p className="strong">{t(`achievement.${a.id}` as Key)}</p><p className="muted small">{t(`achievement.${a.id}.detail` as Key)}</p>
              {day !== undefined ? <p className="small accent">{t('profile.unlocked', date(dateOfDay(day), { day: 'numeric', month: 'long', year: 'numeric' }))}</p> : p.target > 1 && <><Bar value={p.current / p.target} /><p className="small muted num">{num(p.current)} / {num(p.target)}</p></>}
            </div></div>
        )
      })}</div></Section>)}
    </Page>
  )
}
