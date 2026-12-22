import { useEffect, useLayoutEffect, useRef, useSyncExternalStore, type ButtonHTMLAttributes, type KeyboardEvent, type PointerEvent, type ReactNode } from 'react'
import { useI18n } from '../i18n'
import { back } from '../router'
import { Icon, type IconName } from './icons'

export { Icon, type IconName }

type BtnProps = ButtonHTMLAttributes<HTMLButtonElement> & { kind?: 'primary' | 'plain' | 'danger'; size?: 'sm' | 'big'; icon?: IconName; on?: boolean }
export function Btn({ kind, size, icon, on, children, className, ...rest }: BtnProps) {
  return <button type="button" className={['btn', kind, size, on && 'on', icon && !children && 'icon-only', className].filter(Boolean).join(' ')} {...rest}>{icon && <Icon name={icon} />}{children}</button>
}

export function Seg<T extends string | number | boolean>({ value, options, onChange, label }: { value: T; options: readonly { value: T; label: string }[]; onChange: (v: T) => void; label: string }) {
  const move = (e: KeyboardEvent<HTMLDivElement>) => {
    const d = e.key === 'ArrowRight' ? 1 : e.key === 'ArrowLeft' ? -1 : 0
    if (!d) return
    e.preventDefault()
    const i = (options.findIndex((o) => o.value === value) + d + options.length) % options.length
    onChange(options[i]!.value)
    ;(e.currentTarget.children[i] as HTMLElement).focus()
  }
  return (
    <div className="seg" role="radiogroup" aria-label={label} onKeyDown={move}>
      {options.map((o) => <button key={String(o.value)} type="button" role="radio" aria-checked={o.value === value} tabIndex={o.value === value ? 0 : -1} onClick={() => o.value !== value && onChange(o.value)}>{o.label}</button>)}
    </div>
  )
}
export const Switch = ({ value, onChange, label }: { value: boolean; onChange: (v: boolean) => void; label: string }) => (
  <button type="button" className="switch" role="switch" aria-checked={value} aria-label={label} onClick={() => onChange(!value)} />
)

/** A page with its title. `up` is the parent page: it gives the back button a place to go when there is no way back. */
export function Page({ title, sub, up, right, children }: { title?: ReactNode; sub?: ReactNode; up?: string; right?: ReactNode; children: ReactNode }) {
  const { t } = useI18n()
  return (
    <div className="page">
      {up !== undefined && <div className="bar"><button type="button" className="btn plain back" onClick={() => back(up)}><Icon name="back" />{t('back')}</button><span className="grow" />{right}</div>}
      {title && <header className="page-head"><div className="grow"><h1>{title}</h1>{sub && <p className="muted">{sub}</p>}</div>{up === undefined && right}</header>}
      {children}
    </div>
  )
}
export const Section = ({ title, right, children }: { title: ReactNode; right?: ReactNode; children: ReactNode }) => (
  <section className="stack sm"><div className="row between"><h2>{title}</h2>{right}</div>{children}</section>
)
export const Empty = ({ icon, title, children }: { icon?: IconName; title: string; children?: ReactNode }) => (
  <div className="empty">{icon && <Icon name={icon} size={30} />}<p className="strong">{title}</p>{children && <p className="muted">{children}</p>}</div>
)
export const Bar = ({ value, label, done }: { value: number; label?: string; done?: boolean }) => (
  <div className={`progress ${done ? 'done' : ''}`} role="progressbar" aria-label={label} aria-valuemin={0} aria-valuemax={100} aria-valuenow={Math.round(value * 100)}><span style={{ transform: `scaleX(${Math.min(Math.max(value, 0), 1)})` }} /></div>
)
export const Chip = ({ icon, kind, children }: { icon?: IconName; kind?: 'accent' | 'good' | 'bad'; children: ReactNode }) => <span className={`chip ${kind ?? ''}`}>{icon && <Icon name={icon} />}{children}</span>

/** A window over the page: small and centred, or a sheet from the bottom edge that can be pulled down. */
export function Dialog({ open, onClose, label, sheet, children }: { open: boolean; onClose: () => void; label: string; sheet?: boolean; children: ReactNode }) {
  const ref = useRef<HTMLDialogElement>(null)
  const from = useRef<number | null>(null)
  useEffect(() => {
    const d = ref.current
    if (!d || !open) return
    d.showModal()
    // Not the first button: a ring around it would look like a choice already made.
    d.focus()
    return () => d.close()
  }, [open])
  if (!open) return null
  const pull = (e: PointerEvent) => { if (from.current !== null) ref.current!.style.transform = `translateY(${Math.max(e.clientY - from.current, 0)}px)` }
  const drop = (e: PointerEvent) => {
    if (from.current === null) return
    const far = e.type === 'pointerup' && e.clientY - from.current > 90
    from.current = null
    ref.current!.style.transform = ''
    if (far) onClose()
  }
  return (
    <dialog ref={ref} tabIndex={-1} className={sheet ? 'sheet' : ''} aria-label={label} onCancel={(e) => { e.preventDefault(); onClose() }} onClick={(e) => { if (e.target === ref.current) onClose() }}>
      {sheet && <div className="grip" onPointerDown={(e) => { from.current = e.clientY; e.currentTarget.setPointerCapture(e.pointerId) }} onPointerMove={pull} onPointerUp={drop} onPointerCancel={drop}><span /></div>}
      <div className="dialog-body">{children}</div>
    </dialog>
  )
}

/* ---- One message at a time, optionally with an action ---- */
interface ToastMsg { text: string; action?: { label: string; run: () => void } }
let current: ToastMsg | null = null
let timer: ReturnType<typeof setTimeout> | undefined
const subs = new Set<() => void>()
const show = (m: ToastMsg | null) => { current = m; subs.forEach((f) => f()) }
export function toast(text: string, action?: ToastMsg['action'], seconds = action ? 7 : 3) {
  clearTimeout(timer)
  timer = setTimeout(() => show(null), seconds * 1000)
  show(action ? { text, action } : { text })
}
export function ToastHost() {
  const m = useSyncExternalStore((f) => (subs.add(f), () => subs.delete(f)), () => current)
  return (
    <div role="status" aria-live="polite">
      {m && <div className="toast" key={m.text}><span>{m.text}</span>{m.action && <button type="button" onClick={() => { const { run } = m.action!; show(null); run() }}>{m.action.label}</button>}</div>}
    </div>
  )
}

/* ---- The keyboard of the phone ---- */

/**
 * iPhone shows the keyboard only for a field focused inside a tap, and the next exercise is drawn a moment later.
 * This invisible field takes the focus first and hands it over to the real one: the keyboard stays.
 */
let holder: HTMLInputElement | null = null
export const holdKeyboard = () => holder?.focus({ preventScroll: true })
export const KeyboardHolder = () => <input ref={(el) => { holder = el }} className="kb-holder" aria-hidden="true" tabIndex={-1} autoComplete="off" autoCapitalize="off" />

/** The part of the screen above the keyboard, for screens with typing: --vvh is its height, --vvo how far iPhone moved the page. */
export function useAboveKeyboard() {
  useLayoutEffect(() => {
    const v = window.visualViewport
    const d = document.documentElement
    if (!v) return
    const fit = () => {
      d.style.setProperty('--vvh', `${Math.round(v.height)}px`)
      d.style.setProperty('--vvo', `${Math.round(v.offsetTop)}px`)
      const kb = d.clientHeight - v.height > 120
      d.toggleAttribute('data-kb', kb)
      // With a long question the answer field must not stay below the edge.
      if (kb) document.querySelector('.study-body .answer')?.scrollIntoView({ block: 'nearest' })
    }
    fit()
    v.addEventListener('resize', fit)
    v.addEventListener('scroll', fit)
    return () => { v.removeEventListener('resize', fit); v.removeEventListener('scroll', fit); d.style.removeProperty('--vvh'); d.style.removeProperty('--vvo'); d.removeAttribute('data-kb') }
  }, [])
}
