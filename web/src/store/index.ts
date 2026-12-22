import { useSyncExternalStore } from 'react'
import { IdbBackend } from './backend'
import { EventLog } from './log'

/** The one log of the app. */
export const log = new EventLog(new IdbBackend())
/** Redraws a screen after every change and gives what the learner has reached. */
export function useLearner() { useSyncExternalStore(log.subscribe, () => log.rev); return log.learner }
export const useSaveError = () => useSyncExternalStore(log.subscribe, () => log.saveError)
