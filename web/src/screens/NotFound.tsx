import { useI18n } from '../i18n'
import { Empty, Page } from '../ui/kit'
export function NotFound({ up }: { up: string }) { const { t } = useI18n(); return <Page up={up}><Empty icon="search" title={t('notFound.title')}>{t('notFound.text')}</Empty></Page> }
