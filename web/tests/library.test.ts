import { expect, test } from 'bun:test'
import { paths } from '@/site'
import rulings from '@/lib/rulings.json'

for (const locale of ['ar', 'en'] as const) {
  test(locale + ' library is readable without scripts or a search service', async () => {
    const root = 'dist' + paths[locale]
    const sermons = await Bun.file(root + 'sermons/index.html').text()
    expect(sermons.match(/href="[^"]*\/sermons\/(nahj-\d+|fadak)\/"/g)).toHaveLength(242)
    const first = await Bun.file(root + 'sermons/nahj-001/index.html').text()
    expect(first).toContain('id="p-1"')
    if (locale === 'en') expect(first).toContain('Sayyid Ali Reza')
    for (const [id, topic] of Object.entries(rulings)) {
      const page = await Bun.file(root + 'rulings/' + id + '/index.html').text()
      expect(page).not.toContain('<input')
      for (const entry of topic[locale].entries) expect(page).toContain('href="' + entry.url + '"')
    }
  })
}
