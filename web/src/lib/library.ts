import { DatabaseSync } from 'node:sqlite'
import rulings from './rulings.json'

const db = new DatabaseSync('../shared/sermons/sermons.db', { readOnly: true })
export const sermons = db
  .prepare(`SELECT s.id, s.title, s.source, e.credit, e.id AS edition
 FROM sermon s JOIN edition e ON e.sermon=s.id WHERE e.language='en' AND e.position=0 ORDER BY s.id`)
  .all() as { id: string; title: string; source: string; credit: string; edition: string }[]
export function passages(sermon: (typeof sermons)[number]) {
  return db
    .prepare('SELECT id,text AS ar FROM segment WHERE sermon=? ORDER BY position')
    .all(sermon.id) as { id: string; ar: string }[]
}
export const topics = Object.entries(rulings)
export const libraryPaths = [
  'sermons',
  'rulings',
  ...sermons.map(s => 'sermons/' + s.id),
  ...topics.map(([id]) => 'rulings/' + id),
]

export function translationsFor(id: string) {
  return db
    .prepare(`SELECT e.id,e.language,e.kind,e.credit,t.segment,t.text
 FROM edition e JOIN translation t ON e.sermon=t.sermon AND e.id=t.edition
 WHERE e.sermon=? ORDER BY e.position`)
    .all(id) as {
    id: string
    language: string
    kind: string
    credit: string | null
    segment: string
    text: string
  }[]
}
