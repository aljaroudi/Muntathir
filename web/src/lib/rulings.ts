import { readFileSync } from 'node:fs'
import { gunzipSync } from 'node:zlib'

type Section = {
  id: number
  title: string
  notes: string[]
  entries: [number, string, string, string, string[]][]
}
type Volume = {
  code: string
  key: string
  name_ar: string
  name_en: string
  name: string
  lang: string
  direction: 'rtl' | 'ltr'
  pages: Section[][]
}
export const volumes: Volume[] = JSON.parse(
  gunzipSync(readFileSync('content/rulings.json.gz')).toString()
)
export const authorities = Map.groupBy(volumes, v => v.code)
export const volumePaths = volumes.flatMap(v => [
  v.key,
  ...v.pages.map((_, i) => v.key + '/' + (i + 1)),
])
