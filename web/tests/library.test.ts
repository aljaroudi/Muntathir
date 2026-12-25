import { expect, test } from 'bun:test'
import { paths } from '@/site'
import { volumes, authorities } from '@/lib/rulings'

for (const locale of ['ar', 'en'] as const) {
  test(locale + ' library is readable without scripts or a search service', async () => {
    const root = 'dist' + paths[locale]
    const sermons = await Bun.file(root + 'sermons/index.html').text()
    expect(sermons.match(/href="[^"]*\/sermons\/(nahj-\d+|fadak)\/"/g)).toHaveLength(242)
    const first = await Bun.file(root + 'sermons/nahj-001/index.html').text()
    expect(first).toContain('id="p-1"')
    if (locale === 'en') expect(first).toContain('Sayyid Ali Reza')
    const page = await Bun.file(root + 'rulings/index.html').text()
    expect(page).not.toContain('<input')
    expect(page).not.toContain('rulings/ablution/')
    for (const volume of volumes) expect(page).toContain('href="/rulings/' + volume.key + '/"')
  })
}

test('all published volumes and source entries are in static HTML', async () => {
  expect(authorities.size).toBe(9)
  const ids = new Set<string>()
  for (const volume of volumes) {
    const root = 'dist/rulings/' + volume.key + '/'
    const index = await Bun.file(root + 'index.html').text()
    for (const [i, sections] of volume.pages.entries()) {
      expect(index).toContain('/' + (i + 1) + '/#topic-' + sections[0]!.id)
      const html = await Bun.file(root + (i + 1) + '/index.html').text()
      for (const match of html.matchAll(/id="entry-\d+-(\d+)"/g)) ids.add(match[1]!)
    }
  }
  expect(ids.size).toBe(93361)
})
test('Arabic readers can select every Fadak edition and English for Nahj', async () => {
  const page = await Bun.file('dist/sermons/fadak/index.html').text()
  expect(new Set([...page.matchAll(/data-translation="([^"]+)"/g)].map(m => m[1])).size).toBe(17)
  expect(await Bun.file('dist/sermons/nahj-001/index.html').text()).toContain(
    'data-translation="en-1"'
  )
})
