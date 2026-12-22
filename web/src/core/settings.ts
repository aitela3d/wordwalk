import type { Ev } from './types'

export const NEW_ITEMS = [5, 10, 15, 20, 30] as const
export const GOALS = [30, 50, 100] as const
/** The study settings: shared by the Mac and the phone. Everything about look and sound stays on its device. */
export interface StudySettings { newItemsPerDay: number; dailyGoalXP: number; desiredRetention: number }
export const DEFAULT_SETTINGS: StudySettings = { newItemsPerDay: 10, dailyGoalXP: 50, desiredRetention: 0.9 }

/** Returns the settings after one change; unknown keys and wrong values change nothing. */
export function applySetting(s: StudySettings, payload: unknown): StudySettings {
  const { key, value } = (payload ?? {}) as { key?: unknown; value?: unknown }
  if (typeof value !== 'number') return s
  if (key === 'newItemsPerDay' && (NEW_ITEMS as readonly number[]).includes(value)) return { ...s, newItemsPerDay: value }
  if (key === 'dailyGoalXP' && (GOALS as readonly number[]).includes(value)) return { ...s, dailyGoalXP: value }
  if (key === 'desiredRetention' && value >= 0.85 && value <= 0.95) return { ...s, desiredRetention: value }
  return s
}
export const settingsOf = (events: readonly Ev[]) => events.reduce((s, e) => (e.type === 'settings.changed' ? applySetting(s, e.payload) : s), DEFAULT_SETTINGS)
