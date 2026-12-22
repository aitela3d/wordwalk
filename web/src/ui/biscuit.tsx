import { useEffect } from 'react'
import { useI18n, type Key } from '../i18n'
import type { Mood, Reactions } from '../mascot'

const file = (m: Mood) => `${import.meta.env.BASE_URL}biscuit/${m}.webp`
/** Biscuit on a soft floor shadow. He breathes, and jumps when he is happy. */
export function Biscuit({ mood, height, hidden }: { mood: Mood; height?: number; hidden?: boolean }) {
  const { t } = useI18n()
  return <span className={`biscuit ${mood}`} style={height ? { height } : undefined}><img key={mood} src={file(mood)} alt={hidden ? '' : t('mascot.name')} draggable={false} /></span>
}
export const Bubble = ({ text, tail = 'down' }: { text: string; tail?: 'down' | 'left' }) => <p className={`bubble ${tail}`}>{text}</p>

/** Biscuit beside an exercise. His place never changes its height, so nothing jumps under a finger. */
export function Buddy({ reactions, small }: { reactions: Reactions; small?: boolean }) {
  const { t } = useI18n()
  // So that a new mood appears at once.
  useEffect(() => { for (const m of ['neutral', 'joy', 'oops', 'thinking'] as const) new Image().src = file(m) }, [])
  return (
    <div className={`buddy ${small ? 'small' : ''}`} aria-hidden="true">
      <Biscuit mood={reactions.mood} hidden />
      {reactions.line && <Bubble text={t(reactions.line as Key)} tail="left" />}
    </div>
  )
}
