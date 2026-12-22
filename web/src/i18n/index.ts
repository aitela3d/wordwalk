import catalog from '../../generated/strings.json'
import { getPrefs, usePrefs, type Lang } from '../prefs'
import { WEB } from './web'

export type Key = keyof typeof catalog.ru | keyof typeof WEB
type Text = string | Record<string, string>
export type Arg = string | number
const locale = (lang: Lang) => (lang === 'ru' ? 'ru-RU' : 'en-US')
const number = (lang: Lang, x: number, digits = 0) => x.toLocaleString(locale(lang), { maximumFractionDigits: digits })

/** The placeholders of the String Catalog: %@, %lld, %1$lld, %%. */
export function format(lang: Lang, text: string, args: readonly Arg[] = []): string {
  let next = 0
  return text.replace(/%(?:%|(?:(\d+)\$)?(?:@|lld))/g, (m, at?: string) => {
    if (m === '%%') return '%'
    const v = args[at ? Number(at) - 1 : next++]
    return typeof v === 'number' ? number(lang, v) : v ?? ''
  })
}
export function translate(lang: Lang, key: Key, ...args: Arg[]): string {
  const web = (WEB as Record<string, readonly [string, string]>)[key]
  const text: Text = web ? web[lang === 'ru' ? 0 : 1] : (catalog[lang] as Record<string, Text>)[key] ?? key
  if (typeof text === 'string') return format(lang, text, args)
  const form = new Intl.PluralRules(lang).select(Number(args[0]))
  return format(lang, text[form] ?? text.other ?? '', args)
}
export const t = (key: Key, ...args: Arg[]): string => translate(getPrefs().lang, key, ...args)

const make = (lang: Lang) => ({
  lang,
  t: (key: Key, ...args: Arg[]) => translate(lang, key, ...args),
  /** The title of a topic or a story in the language of the interface. */
  l: (x: { ru: string; en: string }) => x[lang],
  num: (x: number, digits = 0) => number(lang, x, digits),
  percent: (x: number, digits = 0) => x.toLocaleString(locale(lang), { style: 'percent', minimumFractionDigits: digits, maximumFractionDigits: digits }),
  date: (d: Date, o: Intl.DateTimeFormatOptions) => d.toLocaleDateString(locale(lang), { timeZone: 'UTC', ...o }),
})
export type I18n = ReturnType<typeof make>
const both = { ru: make('ru'), en: make('en') }
export const useI18n = (): I18n => both[usePrefs().lang]
