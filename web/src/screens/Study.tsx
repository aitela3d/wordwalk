import { useEffect, useLayoutEffect, useRef, useState, type FormEvent, type ReactNode } from 'react'
import { library } from '../model'
import { BLANK, shuffled, type Diff } from '../core/answers'
import { ALL_BANDS, bandTitle } from '../core/library'
import { completion } from '../core/path'
import { WHOLE_BAND } from '../core/placement'
import { GAP, levelOf, rightSentence, russianFirst } from '../core/types'
import { useI18n } from '../i18n'
import type { Reactions } from '../mascot'
import { back, go } from '../router'
import { useVoices } from '../speech'
import { log } from '../store'
import { closeRunning, continuePath, getRunning } from '../study/current'
import { useObservable } from '../study/observable'
import type { PlacementController } from '../study/placement'
import type { PracticeController } from '../study/practice'
import type { QuizController } from '../study/quiz'
import type { Note, SessionController } from '../study/session'
import { Biscuit, Buddy } from '../ui/biscuit'
import { Bar, Btn, Dialog, Icon, holdKeyboard, useAboveKeyboard } from '../ui/kit'
import { Speak, WordCard } from '../ui/word'
import './study.css'

/** Whatever covers the whole screen: a session, a practice, a test. */
export function StudyScreen({ route }: { route: string }) {
  const running = getRunning()
  const here = running?.route === route
  // After a reload nothing is running: everything answered is saved, so just go home. Only on arrival: whoever
  // leaves a session is already on the way back to where it was started.
  useEffect(() => { if (getRunning()?.route !== route) go('today', true) }, [route])
  useAboveKeyboard()
  if (!running || !here) return null
  switch (running.route) {
    case 'session': return <Session c={running.c} />
    case 'practice': return <Practice c={running.c} />
    case 'quiz': return <Quiz c={running.c} />
    case 'placement': return <Placement c={running.c} />
  }
}
const leave = () => { closeRunning(); back('today') }

/* ---- The common frame: progress above, the exercise, big buttons at the thumb ---- */

function Frame({ value, count, title, exit, close, reactions, small, step, foot, children }: { value: number; count?: string; title?: string; exit: () => void; close: string; reactions?: Reactions; small?: boolean; step: unknown; foot?: ReactNode; children: ReactNode }) {
  const body = useRef<HTMLDivElement>(null)
  useLayoutEffect(() => { body.current?.scrollTo(0, 0) }, [step])
  // For a keyboard on a computer: Enter goes on, digits choose, Esc leaves.
  useEffect(() => {
    const press = (e: KeyboardEvent) => {
      if (e.repeat || e.metaKey || e.ctrlKey || e.altKey || document.querySelector('dialog[open]')) return
      if (e.key === 'Escape') { exit(); return }
      if (e.target instanceof HTMLInputElement || e.target instanceof HTMLTextAreaElement || e.target instanceof HTMLButtonElement) return
      const button = document.querySelector<HTMLButtonElement>(e.key === 'Enter' ? '.study-foot .primary' : /^[1-9]$/.test(e.key) ? `.study [data-n="${e.key}"]` : '.none')
      if (button && !button.disabled) { e.preventDefault(); button.click() }
    }
    window.addEventListener('keydown', press)
    return () => window.removeEventListener('keydown', press)
  })
  return (
    <div className="study">
      <header className="study-bar">
        <Btn kind="plain" icon="close" aria-label={close} onClick={exit} />
        <div className="grow">{title && <p className="small strong cut">{title}</p>}<Bar value={value} /></div>
        {count && <span className="num small muted">{count}</span>}
      </header>
      <div className="study-body" ref={body}><div className="study-inner">{reactions && <Buddy reactions={reactions} small={small} />}{children}</div></div>
      {foot && <footer className="study-foot" key={String(step)}>{foot}</footer>}
    </div>
  )
}
const NoteLine = ({ note }: { note: Note | null }) => { const { t } = useI18n(); return note && <p className="note" role="alert"><Icon name="info" />{note.arg === undefined ? t(note.key) : t(note.key, note.arg)}</p> }
const DiffLine = ({ diff }: { diff: Diff }) => <p className="diff" lang="en">{diff.map((d, i) => (d.kind === 'same' ? <span key={i}>{d.text}</span> : d.kind === 'extra' ? <del key={i}>{d.text}</del> : <ins key={i}>{d.text}</ins>))}</p>

function Options({ options, state, onPick, disabled, lang }: { options: readonly string[]; state?: (i: number) => 'right' | 'wrong' | 'dim' | undefined; onPick: (i: number) => void; disabled?: boolean; lang?: string }) {
  return (
    <div className="options">{options.map((o, i) => {
      const s = state?.(i)
      return <button key={i} type="button" data-n={i + 1} className={`option ${s ?? ''}`} disabled={disabled} onClick={() => onPick(i)}><span className="grow" lang={lang}>{o}</span>{(s === 'right' || s === 'wrong') && <Icon name={s} size={22} />}</button>
    })}</div>
  )
}

/** One field for an answer. The Return key of the phone checks it. */
function useField(step: unknown, initial: string, submit: (text: string) => boolean | void) {
  const [value, set] = useState(initial)
  const [shown, setShown] = useState(step)
  if (shown !== step) { setShown(step); set(initial) }
  const ref = useRef<HTMLInputElement & HTMLTextAreaElement>(null)
  useLayoutEffect(() => { const el = ref.current; if (el) { el.focus({ preventScroll: true }); el.setSelectionRange(el.value.length, el.value.length) } }, [step])
  const send = () => { if (submit(value) === true) set(''); ref.current?.focus({ preventScroll: true }) }
  const field = (placeholder: string, long?: boolean) => {
    const common = { ref, value, placeholder, className: `answer ${long ? 'long' : ''}`, lang: 'en', 'aria-label': placeholder, autoComplete: 'off', autoCapitalize: 'off', autoCorrect: 'off', spellCheck: false, enterKeyHint: 'done' as const }
    return (
      <form className="answer-form" onSubmit={(e: FormEvent) => { e.preventDefault(); send() }}>
        {long ? <textarea {...common} rows={2} onChange={(e) => set(e.target.value)} onKeyDown={(e) => { if (e.key === 'Enter' && !e.nativeEvent.isComposing) { e.preventDefault(); send() } }} /> : <input {...common} type="text" onChange={(e) => set(e.target.value)} />}
      </form>
    )
  }
  return { value, set, send, field }
}

/* ---- Session ---- */

function Session({ c }: { c: SessionController }) {
  const { t, percent } = useI18n()
  useObservable(c)
  const { engine: e, phase, step, word: w, kind, feedback: f } = c
  const field = useField(step?.n, '', (x) => c.submit(x))
  const frame = { value: e.fraction, count: `${e.doneCount}/${e.itemCount}`, exit: leave, close: t('session.leave') }
  // The keyboard for the next word must be asked for inside this very tap.
  const go = (move: () => void) => () => { move(); if (c.phase === 'question' && c.typed) holdKeyboard() }

  if (phase === 'summary' || !w || !kind) {
    return (
      <Frame {...frame} value={1} step="end" foot={<><Btn size="big" onClick={() => { closeRunning(); back('today'); setTimeout(continuePath, 80) }}>{t('today.continuePath')}</Btn><Btn kind="primary" size="big" onClick={leave}>{t('session.done.finish')}</Btn></>}>
        <Biscuit mood="joy" height={230} />
        <h1 className="center">{t('session.done.title')}</h1>
        <div className="tiles">
          <Tile value={String(e.answerCount)} label={t('session.done.answers')} /><Tile value={e.answerCount ? percent(e.correctCount / e.answerCount) : '—'} label={t('session.done.accuracy')} />
          <Tile value={String(e.newLearned.length)} label={t('session.done.newWords')} /><Tile value={`+${c.earnedXP}`} label={t('session.done.xp')} />
        </div>
      </Frame>
    )
  }
  const more = <>{f?.correct && <Btn size="big" onClick={go(() => c.next(true))}>{t('session.tooEasy')}</Btn>}<Btn kind="primary" size="big" onClick={go(() => c.next())}>{t('session.continue')}</Btn></>

  if (kind === 'intro') {
    return (
      <Frame {...frame} step={step!.n} reactions={c.reactions} small foot={<><Btn size="big" onClick={go(() => c.known())}>{t('session.iKnowThis')}</Btn><Btn kind="primary" size="big" onClick={go(() => c.gotIt())}>{t('session.gotIt')}</Btn></>}>
        <p className="ask accent">{t(w.kind === 'phrase' ? 'session.newPhrase' : w.kind === 'contraction' ? 'session.newContraction' : 'session.newWord')}</p>
        <div className="card"><WordCard word={w} compact /></div>
      </Frame>
    )
  }
  if (kind === 'chooseMeaning') {
    return (
      <Frame {...frame} step={step!.n} reactions={c.reactions} foot={f ? more : <Btn size="big" onClick={() => c.giveUp()}>{t('session.dontKnow')}</Btn>}>
        <p className="ask">{t(w.kind === 'contraction' ? 'session.chooseFullForm' : 'session.chooseMeaning')}</p>
        <div className="row center-row"><p className="lemma" lang="en">{w.lemma}</p><Speak text={w.lemma} big /></div>
        <Options options={c.choice.options} disabled={!!f} lang={w.kind === 'contraction' ? 'en' : 'ru'} onPick={(i) => c.choose(i)} state={(i) => (!f ? undefined : i === c.choice.correct ? 'right' : i === f.chosen ? 'wrong' : 'dim')} />
      </Frame>
    )
  }
  const contraction = w.kind === 'contraction'
  const prompt = kind === 'listenType' ? (
    <button type="button" className="listen" aria-label={t('session.replay')} onClick={() => c.replay()}><Icon name="sound" size={44} /></button>
  ) : kind === 'cloze' ? (
    <div className="stack xs center"><p className="sentence" lang="en">{c.cloze?.sentence}</p>{russianFirst(levelOf(w)) && c.cloze?.translation && <p className="muted" lang="ru">{c.cloze.translation}</p>}</div>
  ) : (
    <div className="stack xs center"><p className="lemma" lang={contraction ? 'en' : 'ru'}>{w.full?.[0] ?? w.meanings[0]?.ru}</p><p className="muted" lang="ru">{contraction ? w.meanings[0]?.ru : w.meanings[0]?.hint}</p></div>
  )
  const ask = kind === 'listenType' ? 'session.listenAndType' : kind === 'cloze' ? (w.kind === 'phrase' ? 'session.fillTheGapPhrase' : contraction ? 'session.fillTheGapContraction' : 'session.fillTheGap') : contraction ? 'session.typeContraction' : 'session.typeInEnglish'
  return (
    <Frame {...frame} step={`${step!.n}${phase}`} reactions={c.reactions} small={!!f} foot={f ? more : <>
      <Btn onClick={() => c.help()}>{t('session.hint')}</Btn><Btn onClick={() => c.giveUp()}>{t('session.dontKnow')}</Btn><Btn kind="primary" disabled={!field.value.trim()} onClick={field.send}>{t('session.check')}</Btn>
    </>}>
      {f ? <>
        <div className={`verdict ${f.correct ? 'good' : 'bad'}`} role="status"><Icon name={f.correct ? 'right' : 'wrong'} size={28} />
          <div className="grow stack xs"><p className="strong">{t(f.correct ? 'session.correct' : 'session.wrong')}</p>
            {f.informal && <p className="ink">{t('session.informalNote', f.informal)}</p>}{!f.correct && f.diff.length > 0 && <DiffLine diff={f.diff} />}{!f.correct && <p className="ink">{t('session.rightAnswer', f.expected)}</p>}
          </div>
        </div>
        {kind === 'cloze' && <p className="center" lang="en">{c.cloze?.sentence.replace(BLANK, c.cloze.answer)}</p>}
        <div className="card"><WordCard word={w} compact /></div>
      </> : <>
        <p className="ask">{t(ask)}</p>
        {prompt}
        {field.field(t('session.answerPlaceholder'))}
        {c.hintText && <p className="center muted">{t('session.hintShown', c.hintText)}</p>}
        <NoteLine note={c.note} />
      </>}
    </Frame>
  )
}
const Tile = ({ value, label }: { value: string; label: string }) => <div className="card tile"><p className="num big">{value}</p><p className="muted small">{label}</p></div>

/* ---- Grammar practice ---- */

function Practice({ c }: { c: PracticeController }) {
  const { t, l, percent } = useI18n()
  useObservable(c)
  const { exercise: e, phase, feedback: f, run } = c
  const step = `${run.position}:${run.queue.length === run.position ? 'end' : ''}`
  const field = useField(step, e?.type === 'fix' ? e.wrong : '', (x) => c.submit(x))
  const frame = { value: c.fraction, count: `${Math.min(run.position + 1, run.queue.length)}/${run.queue.length}`, title: l(c.topic.title), exit: leave, close: t('session.leave') }
  const go = (move: () => void) => () => { move(); if (c.phase === 'question' && c.typed) holdKeyboard() }
  if (phase === 'summary' || !e) {
    return (
      <Frame {...frame} value={1} step="end" foot={<><Btn size="big" onClick={go(() => c.again())}>{t('grammar.again')}</Btn><Btn kind="primary" size="big" onClick={leave}>{t('session.done.finish')}</Btn></>}>
        <Biscuit mood="joy" height={210} />
        <h1 className="center">{t('grammar.done.title')}</h1>
        <div className="tiles">
          <Tile value={`${run.firstTry}/${run.answered}`} label={t('grammar.done.firstTry')} /><Tile value={percent(completion(c.topic, log.learner.grammar.get(c.topic.id)))} label={t('grammar.done.topic')} /><Tile value={`+${c.earnedXP}`} label={t('session.done.xp')} />
        </div>
      </Frame>
    )
  }
  const right = f?.expected ?? rightSentence(e)
  return (
    <Frame {...frame} step={`${step}${phase}`} reactions={c.reactions} small={!!f || e.type === 'fix'} foot={f ? <Btn kind="primary" size="big" onClick={go(() => c.next())}>{t('session.continue')}</Btn> : e.type === 'fix'
      ? <><Btn onClick={() => c.giveUp()}>{t('session.dontKnow')}</Btn><Btn kind="primary" disabled={!field.value.trim()} onClick={field.send}>{t('session.check')}</Btn></> : <Btn size="big" onClick={() => c.giveUp()}>{t('session.dontKnow')}</Btn>}>
      <p className="ask">{t(e.type === 'fix' ? 'grammar.fixMistake' : 'grammar.chooseForm')}</p>
      <div className="stack xs center"><p className="sentence" lang="en">{e.type === 'fix' ? e.wrong : e.prompt.replaceAll(GAP, BLANK)}</p>{(russianFirst(c.topic.level) || f) && <p className="muted" lang="ru">{e.ru}</p>}</div>
      {e.type === 'choose' && <Options options={e.options} lang="en" disabled={!!f} onPick={(i) => c.choose(i)} state={(i) => (!f ? undefined : i === e.answer ? 'right' : i === f.chosen ? 'wrong' : 'dim')} />}
      {e.type === 'fix' && !f && field.field(t('grammar.fixPlaceholder'), true)}
      {!f && <NoteLine note={c.note} />}
      {f && <div className={`verdict ${f.correct ? 'good' : 'bad'}`} role="status"><Icon name={f.correct ? 'right' : 'wrong'} size={28} />
        <div className="grow stack xs"><p className="strong">{t(f.correct ? 'session.correct' : 'session.wrong')}</p>
          {f.informal && <p className="ink">{t('session.informalNote', f.informal)}</p>}{f.diff.length > 0 && <DiffLine diff={f.diff} />}
          <div className="row"><p className="ink strong grow" lang="en">{right}</p><Speak text={right} /></div><p className="ink muted" lang="ru">{e.explain}</p>
        </div>
      </div>}
    </Frame>
  )
}

/* ---- Unit review and checkpoint ---- */

function Quiz({ c }: { c: QuizController }) {
  const { t, percent } = useI18n()
  useObservable(c)
  const [ask, setAsk] = useState(false)
  const { question: q, phase } = c
  const e = c.exercise()
  const field = useField(`${c.index}${phase}`, e?.type === 'fix' ? e.wrong : '', (x) => { const clear = c.submit(x); if (c.typed) holdKeyboard(); return clear })
  const title = 'unit' in c.kind ? t('quiz.unitTitle', c.kind.unit.number) : t('quiz.checkpointTitle', c.kind.level)
  const frame = {
    value: c.index / c.questions.length, count: `${Math.min(c.index + 1, c.questions.length)}/${c.questions.length}`, title, close: t('quiz.leave'),
    // Nothing is saved until the end, so ask before throwing answers away.
    exit: () => { if (phase === 'question' && c.answers.length) setAsk(true); else leave() },
  }
  const go = (move: () => void) => () => { move(); if (c.phase === 'question' && c.typed) holdKeyboard() }
  if (phase === 'summary' || !q) {
    const wrong = c.answers.filter((a) => !a.correct)
    return (
      <Frame {...frame} value={1} step="end" foot={<><Btn size="big" onClick={go(() => c.again())}>{t('quiz.again')}</Btn><Btn kind="primary" size="big" onClick={leave}>{t('session.done.finish')}</Btn></>}>
        <Biscuit mood={c.passed ? 'pride' : 'thinking'} height={200} />
        <div className="center stack xs"><h1>{t(c.passed ? 'quiz.passed' : 'quiz.notYet')}</h1><p className="muted">{t('quiz.passMark', 80)}</p></div>
        <div className="tiles"><Tile value={percent(c.score)} label={t('quiz.score')} /><Tile value={`${c.correct}/${c.total}`} label={t('quiz.right')} /><Tile value={`+${c.earnedXP}`} label={t('session.done.xp')} /></div>
        {wrong.length > 0 && <div className="card stack"><h2>{t('quiz.mistakes')}</h2>{wrong.map((a, i) => (
          <div key={i} className="stack xs"><p className="muted">{a.prompt.replaceAll(GAP, BLANK)}</p>{a.given && <p className="mark bad"><Icon name="wrong" /><s lang="en">{a.given}</s></p>}<div className="mark good"><Icon name="right" /><span className="ink strong grow" lang="en">{a.expected}</span><Speak text={a.expected} /></div></div>
        ))}</div>}
      </Frame>
    )
  }
  const ru = russianFirst(c.level)
  let ask2: string, prompt: ReactNode, below: ReactNode = null
  if (q.kind === 'type') { const w = library().word(q.id)!; ask2 = t('session.typeInEnglish'); prompt = <><p className="lemma" lang="ru">{w.meanings[0]?.ru}</p><p className="muted" lang="ru">{w.meanings[0]?.hint}</p></> }
  else if (q.kind === 'cloze') { ask2 = t('session.fillTheGap'); prompt = <><p className="sentence" lang="en">{q.cloze.sentence}</p>{ru && <p className="muted" lang="ru">{q.cloze.translation}</p>}</> }
  else if (q.kind === 'tiles') {
    ask2 = t('quiz.buildSentence')
    prompt = <p className="sentence" lang="ru">{q.tiles.ru}</p>
    const typed = field.value.toLowerCase().split(' ').filter(Boolean)
    const count = (list: string[], x: string) => list.filter((y) => y.toLowerCase() === x.toLowerCase()).length
    below = <>
      <div className="tags tiles-row">{q.tiles.tiles.map((x, i) => <button key={i} type="button" lang="en" className={`tag ${count(typed, x) >= count(q.tiles.tiles, x) ? 'used' : ''}`} onClick={() => field.set(field.value.trim() ? `${field.value.trim()} ${x}` : x)}>{x}</button>)}</div>
      <button type="button" className="link small center" disabled={!field.value} onClick={() => field.set(field.value.trim().split(' ').slice(0, -1).join(' '))}>{t('quiz.removeWord')}</button>
    </>
  } else if (q.kind === 'grammar' && e) { ask2 = t(e.type === 'fix' ? 'grammar.fixMistake' : 'grammar.chooseForm'); prompt = <><p className="sentence" lang="en">{e.type === 'fix' ? e.wrong : e.prompt.replaceAll(GAP, BLANK)}</p>{ru && <p className="muted" lang="ru">{e.ru}</p>}</> }
  else ask2 = t('quiz.matchPairs')
  const tiles = q.kind === 'tiles'
  return (
    <Frame {...frame} step={c.index} foot={q.kind === 'pairs' ? undefined : c.typed
      ? <><Btn onClick={go(() => c.giveUp())}>{t('session.dontKnow')}</Btn><Btn kind="primary" disabled={!field.value.trim()} onClick={field.send}>{t('session.check')}</Btn></> : <Btn size="big" onClick={go(() => c.giveUp())}>{t('session.dontKnow')}</Btn>}>
      <p className="ask">{ask2}</p>
      {prompt && <div className="stack xs center">{prompt}</div>}
      {e?.type === 'choose' && <Options options={e.options} lang="en" onPick={(i) => go(() => c.choose(i))()} />}
      {c.typed && field.field(t(tiles ? 'quiz.tilesPlaceholder' : e ? 'grammar.fixPlaceholder' : 'session.answerPlaceholder'), tiles || !!e)}
      <NoteLine note={c.note} />
      {below}
      {q.kind === 'pairs' && <Pairs c={c} ids={q.ids} pick={(f) => go(f)()} />}
      <Dialog open={ask} onClose={() => setAsk(false)} label={t('quiz.leaveTitle')}>
        <h2>{t('quiz.leaveTitle')}</h2><p className="muted">{t('quiz.leaveMessage')}</p>
        <div className="actions"><Btn onClick={() => setAsk(false)}>{t('quiz.keepGoing')}</Btn><Btn kind="danger" onClick={leave}>{t('quiz.leaveConfirm')}</Btn></div>
      </Dialog>
    </Frame>
  )
}
function Pairs({ c, ids, pick }: { c: QuizController; ids: string[]; pick: (f: () => void) => void }) {
  const { t } = useI18n()
  const button = (id: string, text: string, lang: string, on: boolean, wrong: boolean, run: () => void) => (
    <button key={id} type="button" lang={lang} className={`option ${c.matched.has(id) ? 'right' : wrong ? 'wrong' : ''} ${on ? 'on' : ''}`} aria-pressed={on} disabled={c.matched.has(id)} onClick={() => pick(run)}>{text}</button>
  )
  return <>
    <div className="pairs">
      <div className="options">{ids.map((id) => button(id, library().word(id)!.lemma, 'en', c.left === id, false, () => c.pickLeft(id)))}</div>
      <div className="options">{shuffled(ids, 5 + c.index * 31).map((id) => button(id, library().word(id)!.meanings[0]?.ru ?? '', 'ru', false, c.wrong === id, () => c.pickRight(id)))}</div>
    </div>
    <p className="center muted small">{t('quiz.pairsHint')}</p>
  </>
}

/* ---- Placement test ---- */

function Placement({ c }: { c: PlacementController }) {
  const { t, percent } = useI18n()
  useObservable(c)
  const { phase, test, word } = c
  const sound = useVoices().length > 0
  const frame = { value: phase === 'intro' ? 0 : test.fraction, exit: leave, close: t('common.close') }
  if (phase === 'intro') {
    return (
      <Frame {...frame} step="intro" foot={<><Btn size="big" onClick={() => { c.skip(); leave() }}>{t('placement.skip')}</Btn><Btn kind="primary" size="big" onClick={() => c.begin()}>{t('placement.start')}</Btn></>}>
        <Biscuit mood="greeting" height={250} /><h1 className="center">{t('placement.title')}</h1><p className="muted center">{t('placement.body')}</p>
      </Frame>
    )
  }
  if (phase === 'result') {
    return (
      <Frame {...frame} value={1} step="end" foot={<Btn kind="primary" size="big" onClick={() => { c.finish(); leave() }}>{t('placement.result.done')}</Btn>}>
        <Biscuit mood="pride" height={190} /><h1 className="center">{t('placement.result.title')}</h1><p className="center">{t('placement.result.known', test.knownIds.length)}</p>
        <div className="card stack sm">{ALL_BANDS.map((b) => {
          const share = test.tested.includes(b) ? test.share(b) : null
          return <div key={b} className="row"><span className="num small band">{bandTitle(b)}</span><div className="grow"><Bar value={share ?? 0} done={(share ?? 0) >= WHOLE_BAND} label={bandTitle(b)} /></div><span className="num small muted share">{share === null ? '—' : percent(share)}</span></div>
        })}</div>
        <p className="muted small center">{t('placement.result.note')}</p>
      </Frame>
    )
  }
  if (!word) return null
  return (
    <Frame {...frame} step={word.id} foot={c.verifying ? undefined : <><Btn size="big" onClick={() => c.answer(false)}>{t('placement.dontKnow')}</Btn><Btn kind="primary" size="big" onClick={() => c.answer(true)}>{t('placement.know')}</Btn></>}>
      <div className="middle">
        <p className="ask">{t(c.verifying ? 'placement.verify' : 'placement.question')}</p>
        <div className="row center-row"><p className="lemma huge" lang="en">{word.lemma}</p>{sound && <Speak text={word.lemma} big />}</div>
        {c.verifying && <Options options={c.choice.options} lang="ru" disabled={c.picked !== null} onPick={(i) => c.pick(i)} state={(i) => (c.picked === null ? undefined : i === c.choice.correct ? 'right' : i === c.picked ? 'wrong' : 'dim')} />}
      </div>
    </Frame>
  )
}
