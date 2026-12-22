import { useSyncExternalStore } from 'react'

/** An object outside the screens that tells them when to redraw. */
export class Observable {
  rev = 0
  private subs = new Set<() => void>()
  subscribe = (f: () => void) => { this.subs.add(f); return () => { this.subs.delete(f) } }
  protected emit() { this.rev++; this.subs.forEach((f) => f()) }
}
export function useObservable<T extends Observable>(o: T): T { useSyncExternalStore(o.subscribe, () => o.rev); return o }
