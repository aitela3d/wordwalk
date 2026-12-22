import { library } from '../model'
import { completion, topicDone } from '../core/path'
import { LEVELS, type Topic } from '../core/types'
import { useI18n } from '../i18n'
import { useLearner } from '../store'
import { startPractice } from '../study/current'
import { Btn, Icon, Page, Section } from '../ui/kit'
import { PairRow, Speak } from '../ui/word'
import { NotFound } from './NotFound'
import { Ring } from './Today'

function Badge({ topic }: { topic: Topic }) {
  const { t } = useI18n()
  const g = useLearner().grammar.get(topic.id)
  if (!g?.answers) return null
  return topicDone(topic, g) ? <span className="good row"><Icon name="right" /><span className="vh">{t('grammar.topicDone')}</span></span> : <><Ring value={completion(topic, g)} size={20} /><span className="vh">{t('grammar.topicStarted')}</span></>
}
export function GrammarScreen() {
  const { t, l } = useI18n()
  return (
    <Page up="more" title={t('section.grammar')}>
      {LEVELS.map((level) => <Section key={level} title={t('grammar.level', level)}><div className="list">{library().topicsAt(level).map((x) => (
        <a key={x.id} href={`#/topic/${x.id}`} className="li"><span className="grow"><span className="strong block">{l(x.title)}</span><span className="muted small two">{x.summary}</span></span><Badge topic={x} /><Icon name="next" size={16} /></a>
      ))}</div></Section>)}
    </Page>
  )
}
export function TopicScreen({ id }: { id: string }) {
  const { t, l } = useI18n()
  const { grammar } = useLearner()
  const x = library().topic(id)
  if (!x) return <NotFound up="grammar" />
  const g = grammar.get(id)
  const practice = <Btn kind="primary" size="big" icon="pencil" onClick={() => startPractice(id)}>{t('grammar.practice')}</Btn>
  return (
    <Page up="grammar" title={l(x.title)} sub={t('grammar.topicNumber', x.level, x.order)}>
      <div className="stack sm"><p className="muted">{x.summary}</p>{g && g.answers > 0 && <p className="row small muted"><Badge topic={x} />{t('grammar.progress', g.correct.size, x.exercises.length)}</p>}{practice}</div>
      <Section title={t('grammar.explanation')}>{x.explanation.map((p, i) => <p key={i} lang="ru">{p}</p>)}</Section>
      <Section title={t('grammar.pattern')}>
        <div className="table"><table><thead><tr>{x.table.columns.map((c, i) => <th key={i}>{c}</th>)}</tr></thead><tbody>{x.table.rows.map((r, i) => <tr key={i}>{r.map((c, j) => <td key={j}>{c}</td>)}</tr>)}</tbody></table></div>
        {x.table.caption && <p className="muted small">{x.table.caption}</p>}
      </Section>
      <Section title={t('grammar.examples')}><div className="card stack sm">{x.examples.map((p) => <PairRow key={p.en} pair={p} level={x.level} />)}</div></Section>
      <Section title={t('grammar.mistakes')}><div className="card stack">{x.mistakes.map((m) => (
        <div key={m.wrong} className="stack xs"><p className="mark bad"><Icon name="wrong" /><s lang="en">{m.wrong}</s></p><div className="mark good"><Icon name="right" /><span className="ink strong grow" lang="en">{m.right}</span><Speak text={m.right} /></div><p className="muted small" lang="ru">{m.note}</p></div>
      ))}</div></Section>
      {practice}
    </Page>
  )
}
