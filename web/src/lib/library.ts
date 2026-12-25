import { DatabaseSync } from 'node:sqlite'
import rulings from './rulings.json'

const db = new DatabaseSync('../shared/sermons/sermons.db', { readOnly: true })
export const sermons = db
  .prepare(`SELECT s.id, s.title, s.source, e.credit, e.id AS edition
 FROM sermon s JOIN edition e ON e.sermon=s.id WHERE e.language='en' AND e.position=0 ORDER BY s.id`)
  .all() as { id: string; title: string; source: string; credit: string; edition: string }[]
export function passages(sermon: (typeof sermons)[number]) {
  return db
    .prepare(`SELECT s.text AS ar,t.text AS en FROM segment s LEFT JOIN translation t
 ON t.segment=s.id AND t.sermon=s.sermon AND t.edition=? WHERE s.sermon=? ORDER BY s.position`)
    .all(sermon.edition, sermon.id) as { ar: string; en: string | null }[]
}
export const topics = Object.entries(rulings)
export const libraryPaths = [
  'sermons',
  'rulings',
  ...sermons.map(s => 'sermons/' + s.id),
  ...topics.map(([id]) => 'rulings/' + id),
]
