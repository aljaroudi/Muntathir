import { DatabaseSync } from 'node:sqlite'

const db = new DatabaseSync('../shared/sermons/sermons.db', { readOnly: true })
export const sermons = db
  .prepare(`SELECT s.id, s.title, s.source, e.credit, e.id AS edition
 FROM sermon s LEFT JOIN edition e ON e.sermon=s.id AND e.language='en' AND e.position=0 ORDER BY s.id`)
  .all() as {
  id: string
  title: string
  source: string
  credit: string | null
  edition: string | null
}[]
export function passages(sermon: (typeof sermons)[number]) {
  return db
    .prepare('SELECT id,text AS ar FROM segment WHERE sermon=? ORDER BY position')
    .all(sermon.id) as { id: string; ar: string }[]
}
export const libraryPaths = ['sermons', 'rulings', ...sermons.map(s => 'sermons/' + s.id)]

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
