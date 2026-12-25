import { search_key } from '../../shared/generated/core/index.js'

const texts: string[] = await Bun.stdin.json()
process.stdout.write(JSON.stringify(texts.map(search_key)))
