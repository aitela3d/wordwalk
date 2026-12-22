/** Study days start at 04:00 local time (SPEC §7.1); every event carries the UTC offset of its moment. */
export const dayOf = (ts: number, tz: number) => Math.floor((Math.floor(ts / 1000) + tz - 4 * 3600) / 86_400)
export const tzNow = (at: number) => -new Date(at).getTimezoneOffset() * 60
export const today = (now = Date.now()) => dayOf(now, tzNow(now))
/** Noon of a study day in UTC, for showing its date. */
export const dateOfDay = (day: number) => new Date(day * 86_400_000 + 43_200_000)
export const isoDate = (day: number) => dateOfDay(day).toISOString().slice(0, 10)
