import { useEffect, useLayoutEffect, useRef } from 'react'
import type { Level } from './core/types'
import { useI18n, type Key } from './i18n'
import { usePrefs } from './prefs'
import { keepScroll, scrollOf, useRoute, type Section } from './router'
import { GrammarScreen, TopicScreen } from './screens/Grammar'
import { CheckpointScreen, PathScreen, UnitScreen } from './screens/Path'
import { ProfileScreen } from './screens/Profile'
import { ReadingScreen, StoryScreen } from './screens/Reading'
import { SettingsScreen } from './screens/Settings'
import { StatsScreen } from './screens/Stats'
import { StudyScreen } from './screens/Study'
import { TodayScreen, isNew } from './screens/Today'
import { WordScreen, WordsScreen } from './screens/Words'
import { useLearner, useSaveError } from './store'
import { closeRunning, getRunning } from './study/current'
import { useSync } from './sync'
import { needsUser } from './sync/engine'
import { Icon, KeyboardHolder, Page, ToastHost } from './ui/kit'

const TABS = ['today', 'path', 'words', 'reading', 'more'] as const
const HOME: Partial<Record<Section, (typeof TABS)[number]>> = { unit: 'path', checkpoint: 'path', word: 'words', story: 'reading', grammar: 'more', topic: 'more', stats: 'more', profile: 'more', settings: 'more' }
const MORE = ['grammar', 'stats', 'profile', 'settings'] as const
const FULL: readonly Section[] = ['session', 'practice', 'quiz', 'placement']
const name = (s: (typeof TABS)[number] | (typeof MORE)[number]): Key => (s === 'more' ? 'nav.more' : `section.${s}`)

function More({ stopped }: { stopped: boolean }) {
  const { t } = useI18n()
  return (
    <Page title={t('nav.more')}>
      <div className="list">{MORE.map((s) => <a key={s} className="li big" href={`#/${s}`}><span className="badge"><Icon name={s} size={22} /></span><span className="grow strong">{t(name(s))}</span>{stopped && s === 'settings' && <span className="flag"><span className="vh">{t('sync.attention')}</span></span>}<Icon name="next" size={16} /></a>)}</div>
    </Page>
  )
}
function Screen({ section, id, stopped }: { section: Section; id: string; stopped: boolean }) {
  switch (section) {
    case 'path': return <PathScreen />
    case 'unit': return <UnitScreen id={id} key={id} />
    case 'checkpoint': return <CheckpointScreen level={id as Level} />
    case 'words': return <WordsScreen id={id} />
    case 'word': return <WordScreen id={id} key={id} />
    case 'reading': return <ReadingScreen />
    case 'story': return <StoryScreen id={id} />
    case 'grammar': return <GrammarScreen />
    case 'topic': return <TopicScreen id={id} key={id} />
    case 'stats': return <StatsScreen />
    case 'profile': return <ProfileScreen />
    case 'settings': return <SettingsScreen />
    case 'more': return <More stopped={stopped} />
    case 'session': case 'practice': case 'quiz': case 'placement': return <StudyScreen route={section} />
    default: return <TodayScreen />
  }
}

export function App() {
  const { t } = useI18n()
  const { section, args, path } = useRoute()
  const main = useRef<HTMLElement>(null)
  const saveError = useSaveError()
  useLearner()
  // Leaving by the back gesture saves the last answer, like the cross does.
  useEffect(() => { const r = getRunning(); if (r && r.route !== section) closeRunning() }, [section])
  // Back returns to the same place of a page, any other move starts from the top.
  useLayoutEffect(() => { main.current?.scrollTo(0, scrollOf()) }, [path])
  // The welcome pages and Today share one address, but each of them starts from the top.
  const { installHidden } = usePrefs()
  const page = section !== 'today' ? '' : isNew() ? `welcome ${installHidden}` : 'today'
  useLayoutEffect(() => { if (page) main.current?.scrollTo(0, scrollOf()) }, [page])
  useEffect(() => {
    const el = main.current!
    const keep = () => keepScroll(path, el.scrollTop)
    el.addEventListener('scroll', keep, { passive: true })
    return () => el.removeEventListener('scroll', keep)
  }, [path])
  // A stopped sync must not stay unnoticed until somebody looks into the settings.
  const stopped = needsUser(useSync().error)
  const tab = HOME[section] ?? section
  const full = FULL.includes(section) || (section === 'today' && isNew())
  return (<>
    <div className="top-strip" aria-hidden="true" />
    <div className="app">
      <main className="main" ref={main} tabIndex={-1}>
        {saveError && <p className="banner" role="alert">{t('error.save')}</p>}
        <Screen section={section} id={args[0] ?? ''} stopped={stopped} />
      </main>
      {!full && <nav className="tabs" aria-label={t('nav.label')}>{TABS.map((s) => (
        <a key={s} href={`#/${s}`} aria-current={s === tab ? 'page' : undefined} onClick={(e) => { if (s === section && !args.length) { e.preventDefault(); main.current?.scrollTo({ top: 0, behavior: 'smooth' }) } }}><Icon name={s} />{t(name(s))}{stopped && s === 'more' && <span className="flag"><span className="vh">{t('sync.attention')}</span></span>}</a>
      ))}</nav>}
    </div>
    <KeyboardHolder />
    <ToastHost />
  </>)
}
