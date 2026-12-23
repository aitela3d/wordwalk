import { useEffect, useRef, useState, type ReactNode } from 'react'
import { version } from '../../package.json'
import { setStudy, unlock, unlockedAccents } from '../model'
import { isoDate, today } from '../core/day'
import { GOALS, NEW_ITEMS } from '../core/settings'
import { exportJson, parseImport, saveFile } from '../data/transfer'
import { useI18n } from '../i18n'
import { isInstalled } from '../platform'
import { ACCENTS, setPrefs, usePrefs } from '../prefs'
import { useOffline, useUpdate } from '../pwa'
import { play } from '../sound'
import { speak, systemVoice, useVoices } from '../speech'
import { log, useLearner } from '../store'
import { sync, syncNow, useSync } from '../sync'
import { PASSING } from '../sync/engine'
import { Btn, Dialog, Icon, Page, Section, Seg, Switch, toast } from '../ui/kit'

/** Name, rights and a year of validity are filled in; the owner picks the repository. */
const NEW_KEY = 'https://github.com/settings/personal-access-tokens/new?name=Wordwalk&description=Wordwalk+sync&expires_in=365&contents=write'
const CODE = 'https://github.com/aitela3d/wordwalk'

const Row = ({ label, note, tall, children }: { label: string; note?: string; tall?: boolean; children?: ReactNode }) => (
  <div className={`li ${tall ? 'tall' : ''}`}><div className="grow"><div>{label}</div>{note && <div className="muted small">{note}</div>}</div>{children}</div>
)
const Group = ({ title, note, children }: { title: string; note?: string; children: ReactNode }) => <Section title={title}>{note && <p className="muted small">{note}</p>}<div className="list">{children}</div></Section>

export function SettingsScreen() {
  const { t, percent } = useI18n()
  const p = usePrefs()
  const { settings: s } = useLearner()
  const open = unlockedAccents()
  // An expired key has to be replaced right here.
  const dead = useSync().error === 'token'
  return (
    <Page up="more" title={t('section.settings')}>
      <Group title={t('sync.title')}><SyncState />{(!sync.connected || dead) && <SyncForm />}</Group>
      <Group title={t('settings.section.learning')} note={t('set.shared')}>
        <Row tall label={t('settings.newItemsPerDay')}><Seg label={t('settings.newItemsPerDay')} value={s.newItemsPerDay} onChange={(v) => setStudy('newItemsPerDay', v)} options={NEW_ITEMS.map((v) => ({ value: v, label: String(v) }))} /></Row>
        <Row tall label={t('settings.dailyGoal')}><Seg label={t('settings.dailyGoal')} value={s.dailyGoalXP} onChange={(v) => setStudy('dailyGoalXP', v)} options={GOALS.map((v) => ({ value: v, label: t('settings.xpValue', v) }))} /></Row>
        <Row tall label={t('settings.retention')} note={t('settings.retention.help')}><Seg label={t('settings.retention')} value={Math.round(s.desiredRetention * 100)} onChange={(v) => setStudy('desiredRetention', v / 100)} options={[...new Set([85, 88, 90, 92, 95, Math.round(s.desiredRetention * 100)])].sort((a, b) => a - b).map((v) => ({ value: v, label: percent(v / 100) }))} /></Row>
      </Group>
      <Group title={t('settings.section.interface')}>
        <Row tall label={t('settings.language')}><Seg label={t('settings.language')} value={p.lang} onChange={(lang) => setPrefs({ lang })} options={[{ value: 'ru', label: 'Русский' }, { value: 'en', label: 'English' }]} /></Row>
        <Row tall label={t('settings.appearance')}><Seg label={t('settings.appearance')} value={p.theme} onChange={(theme) => setPrefs({ theme })} options={(['dark', 'light', 'system'] as const).map((v) => ({ value: v, label: t(`settings.appearance.${v}`) }))} /></Row>
        <Row tall label={t('settings.accent')} note={open.length < ACCENTS.length ? t('settings.accent.help') : t(`accent.${p.accent}`)}>
          <div className="swatches" role="radiogroup" aria-label={t('settings.accent')}>{ACCENTS.map((a) => { const free = open.includes(a); return <button key={a} type="button" role="radio" data-swatch={a} disabled={!free} aria-checked={p.accent === a} aria-label={free ? t(`accent.${a}`) : `${t(`accent.${a}`)}. ${t('settings.accent.locked')}`} onClick={() => setPrefs({ accent: a })}>{!free && <Icon name="lock" size={17} />}</button> })}</div>
        </Row>
      </Group>
      <VoiceGroup />
      <DataGroup />
      <About />
    </Page>
  )
}

function VoiceGroup() {
  const { t } = useI18n()
  const p = usePrefs()
  const voices = useVoices()
  return (
    <Group title={t('settings.section.voice')}>
      {voices.length > 0 ? <>
        {systemVoice() ? <Row label={t('settings.voice')} note={t('voice.system')} />
          : <Row tall label={t('settings.voice')}><select className="field" aria-label={t('settings.voice')} value={voices.some((v) => v.id === p.voice) ? p.voice! : ''} onChange={(e) => { setPrefs({ voice: e.target.value || null }); speak('A few words a day is the trick.') }}><option value="">{t('voice.auto')}</option>{voices.map((v) => <option key={v.id} value={v.id}>{v.name}{v.quality === 3 ? ' (Premium)' : v.quality === 2 ? ' (Enhanced)' : ''}</option>)}</select></Row>}
        <Row tall label={t('settings.speechRate')}><Seg label={t('settings.speechRate')} value={p.slow} onChange={(slow) => { setPrefs({ slow }); speak('A few words a day is the trick.') }} options={[{ value: false, label: t('settings.speechRate.normal') }, { value: true, label: t('settings.speechRate.slow') }]} /></Row>
        <Row label={t('settings.voice.testLabel')}><Btn size="sm" icon="sound" onClick={() => speak('A few words a day is the trick.')}>{t('settings.voice.test')}</Btn></Row>
      </> : <Row label={t('voice.none')} />}
      {systemVoice() && <div className="li"><p className="muted small">{t('voice.better')}</p></div>}
      <Row label={t('settings.sounds')}><Switch label={t('settings.sounds')} value={p.sounds} onChange={(sounds) => { setPrefs({ sounds }); play('correct') }} /></Row>
    </Group>
  )
}

/* ---- Sync ---- */

function useAgo() {
  const { t } = useI18n()
  return (ms: number) => { const m = Math.floor(ms / 60_000); return m < 1 ? t('ago.now') : m < 60 ? t('ago.min', m) : m < 1440 ? t('ago.hour', Math.floor(m / 60)) : t('ago.day', Math.floor(m / 1440)) }
}
/** Rows of a list: when it last worked, what is wrong, "sync now". Nothing while there is no key. */
export function SyncState() {
  const { t } = useI18n()
  const ago = useAgo()
  const st = useSync()
  const [, tick] = useState(0)
  useEffect(() => { const i = setInterval(() => tick((n) => n + 1), 30_000); return () => clearInterval(i) }, [])
  if (st.state === 'off') return null
  return <>
    <div className="li tall">
      <div className="row"><span className="lead"><Icon name="sync" /></span><span className="grow">{st.state === 'busy' ? t('sync.busy') : st.lastSync ? t('sync.last', ago(Date.now() - st.lastSync)) : t('sync.never')}</span></div>
      {st.error && <p className="small bad" role="alert">{t(`err.${st.error}`)}</p>}
      {st.error !== 'token' && <Btn disabled={st.state === 'busy'} onClick={() => void syncNow()}>{t('sync.go')}</Btn>}
    </div>
    <button type="button" className="li muted" onClick={() => { void sync.disconnect(); toast(t('sync.off')) }}>{t('sync.disconnect')}</button>
  </>
}
export function SyncForm() {
  const { t } = useI18n()
  const dead = useSync().error === 'token'
  const [key, setKey] = useState('')
  const [busy, setBusy] = useState(false)
  const [error, setError] = useState<string | null>(null)
  const connect = async () => {
    setBusy(true)
    setError(null)
    const code = await sync.connect(key)
    if (code) setError(t(PASSING.includes(code) ? 'keyErr.passing' : `err.${code}`))
    else { setKey(''); toast(t('sync.connected')); void syncNow() }
    setBusy(false)
  }
  return (
    <div className="li tall">
      <p>{t(dead ? 'sync.newKey' : 'sync.about')}</p>
      <form className="stack sm" onSubmit={(e) => { e.preventDefault(); if (key.trim() && !busy) void connect() }}>
        <input className="field" type="password" name="wordwalk-key" autoComplete="off" autoCapitalize="off" autoCorrect="off" spellCheck={false} value={key} onChange={(e) => { setKey(e.target.value); setError(null) }} placeholder={t('sync.key')} aria-label={t('sync.key')} />
        {error && <p role="alert" className="bad small">{error}</p>}
        <button className="btn primary" type="submit" disabled={!key.trim() || busy}>{t(busy ? 'sync.checking' : 'sync.connect')}</button>
      </form>
      <a href={NEW_KEY} target="_blank" rel="noreferrer" className="center" style={{ padding: 8 }}>{t('sync.create')}</a>
    </div>
  )
}

/* ---- Progress ---- */

function DataGroup() {
  const { t } = useI18n()
  const [ask, setAsk] = useState(false)
  const [kept, setKept] = useState<boolean | null>(null)
  const synced = useSync().state !== 'off'
  const file = useRef<HTMLInputElement>(null)
  useEffect(() => { void navigator.storage?.persisted?.().then(setKept, () => {}) }, [])
  const save = async () => {
    try { if (await saveFile(`Wordwalk-${isoDate(today())}.json`, exportJson(log.all(), log.learner.settings, version), 'application/json')) toast(t('data.saved')) } catch { toast(t('data.failed')) }
  }
  const load = async (f: File | undefined) => {
    if (!f) return
    const r = parseImport(await f.text())
    if (!r.ok) { toast(t(`error.${r.reason}`), undefined, 5); return }
    try { await log.backend.backup('before-import') } catch { toast(t('data.failed')); return }
    const added = log.merge(r.events)
    unlock()
    // "Done" is said only when everything is on the disk. If that failed, the app says so itself and tries again.
    if (!(await log.flush())) return
    toast(t('notice.importDone', added, r.events.length - added), undefined, 5)
  }
  const wipe = async () => { setAsk(false); await sync.disconnect(); await log.wipe(); toast(t('data.wiped')) }
  const line = (title: string, note: string, run: () => void) => <button type="button" className="li" onClick={run}><span className="grow">{title}<span className="muted small" style={{ display: 'block' }}>{note}</span></span><Icon name="next" size={16} /></button>
  return (
    <Group title={t('data.title')}>
      <Row label={t('data.kept')} note={t(synced ? 'data.synced' : kept || isInstalled() ? 'data.persisted' : 'data.risky')} />
      {line(t('data.export'), t('data.exportHint'), () => void save())}
      {line(t('data.import'), t('data.importHint'), () => file.current?.click())}
      <button type="button" className="li bad" onClick={() => setAsk(true)}>{t('data.wipe')}</button>
      <input ref={file} type="file" accept="application/json,.json" hidden onChange={(e) => { void load(e.target.files?.[0]); e.target.value = '' }} />
      <Dialog open={ask} onClose={() => setAsk(false)} label={t('data.wipeTitle')}>
        <h2>{t('data.wipeTitle')}</h2><p className="muted">{t('data.wipeText')}</p>
        <div className="actions"><Btn onClick={() => setAsk(false)}>{t('common.cancel')}</Btn><Btn kind="danger" onClick={() => void wipe()}>{t('data.wipeGo')}</Btn></div>
      </Dialog>
    </Group>
  )
}

const CREDITS = [
  ['NGSL 1.2, NGSL-Spoken 1.2', '© Charles Browne, Brent Culligan, Joseph Phillips · CC BY-SA 4.0', 'https://www.newgeneralservicelist.com'],
  ['Tatoeba', 'tatoeba.org · CC BY 2.0 FR', 'https://tatoeba.org'],
  ['FSRS-6', 'Open Spaced Repetition · MIT License', 'https://github.com/open-spaced-repetition'],
] as const
function About() {
  const { t } = useI18n()
  const install = useUpdate()
  const offline = useOffline()
  return <>
    <Group title={t('about.title')}>
      <div className="li"><p className="small">{t('about.private')}</p></div>
      <div className="li"><p className="small muted">{t('about.macOnly')}</p></div>
      {CREDITS.map(([name, by, url]) => <a key={name} className="li" href={url} target="_blank" rel="noreferrer"><span className="grow">{name}<span className="muted small" style={{ display: 'block' }}>{by}</span></span></a>)}
      <div className="li"><p className="small muted">{t('about.credit.mascot')}. {t('about.credit.generated')}</p></div>
    </Group>
    <div className="stack sm center">
      {install && <Btn kind="primary" onClick={install}>{t('app.updateGo')}</Btn>}
      {import.meta.env.PROD && <p className="small muted">{t(offline ? 'app.offline' : 'app.offlineNo')}</p>}
      <p className="small faint">Wordwalk · {t('about.version', version)}</p>
      <p className="small"><a href={CODE} target="_blank" rel="noreferrer">{t('app.code')}</a> · <a href="licenses.txt" target="_blank" rel="noreferrer">{t('app.licenses')}</a></p>
    </div>
  </>
}
