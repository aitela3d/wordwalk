import { readFileSync } from 'node:fs'
import { Library } from '../src/core/library'
import type { Story, Topic, Word } from '../src/core/types'

const read = <T>(path: string) => JSON.parse(readFileSync(new URL(path, import.meta.url), 'utf8')) as T
export const generated = <T>(name: string) => read<T>(`../generated/${name}.json`)
export const fixture = <T>(name: string) => read<T>(`fixtures/${name}.json`)
export const library = new Library(generated<Word[]>('items'), generated<Topic[]>('grammar'), generated<Story[]>('stories'))
