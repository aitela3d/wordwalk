import { library, pathProgress, planOf } from '../model'
import type { PathStep, Unit } from '../core/path'
import type { Mode } from '../core/session'
import type { Level } from '../core/types'
import { t } from '../i18n'
import { go } from '../router'
import { hush } from '../speech'
import { syncSoon } from '../sync'
import { holdKeyboard, toast } from '../ui/kit'
import { PlacementController } from './placement'
import { PracticeController } from './practice'
import { QuizController } from './quiz'
import { SessionController } from './session'

/** What covers the whole screen now. It lives outside the screens, so nothing is lost when they are redrawn. */
export type Running = { route: 'session'; c: SessionController } | { route: 'practice'; c: PracticeController } | { route: 'quiz'; c: QuizController } | { route: 'placement'; c: PlacementController }
let running: Running | null = null
export const getRunning = () => running

function open(next: Running) {
  closeRunning()
  running = next
  // Inside the tap: later the phone would not show the keyboard.
  if ('typed' in next.c && next.c.typed) holdKeyboard()
  go(next.route)
}
export function closeRunning() {
  if (!running) return
  const { c } = running
  running = null
  hush()
  c.close()
  syncSoon()
}
export function startSession(mode: Mode) {
  const items = planOf(mode)
  if (!items.length) return toast(t('notice.nothingToStudy'))
  open({ route: 'session', c: new SessionController(items) })
}
export const startPractice = (topic: string) => { const x = library().topic(topic); if (x?.exercises.length) open({ route: 'practice', c: new PracticeController(x) }) }
export const startReview = (unit: Unit) => open({ route: 'quiz', c: new QuizController({ unit }) })
export const startCheckpoint = (level: Level) => open({ route: 'quiz', c: new QuizController({ level }) })
export const startPlacement = () => open({ route: 'placement', c: new PlacementController() })

export function startStep(s: PathStep) {
  switch (s.kind) {
    case 'words': return startSession({ kind: 'learn', list: { items: new Set(s.unit.items) } })
    case 'grammar': return startPractice(s.unit.topic)
    case 'story': { const story = library().storyOf(s.unit.id); if (story) go(`story/${story.id}`); return }
    case 'review': return startReview(s.unit)
    case 'checkpoint': return startCheckpoint(s.level)
  }
}
/** "Continue path": the next step of the current unit. */
export function continuePath() { const s = pathProgress().next; if (s) startStep(s); else toast(t('notice.pathDone')) }
