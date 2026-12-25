import { expect, test } from 'bun:test'
import { start, toGregorian, toHijri, firstMonth, endMonth, upcoming, iso } from '@/lib/dates'
import { occasionSlugs, occasionDescription, occasionTitle } from '@/lib/occasions'

test('every supported Hijri month begins and ends on a date that round-trips', () => {
  for (let month = firstMonth; month < endMonth; month++) {
    const days = start(month + 1) - start(month)
    for (const day of [1, days]) {
      const epoch = toGregorian(month, day)!
      expect(toHijri(epoch)).toEqual({ month, day })
    }
    expect(toGregorian(month, days + 1)).toBeUndefined()
  }
  expect(toHijri(start(firstMonth) - 1)).toBeUndefined()
  expect(toHijri(start(endMonth))).toBeUndefined()
  expect(toGregorian(firstMonth, 0)).toBeUndefined()
  expect(toHijri(NaN)).toBeUndefined()
})

test('conversion respects the published sighting correction', () => {
  expect(iso(toGregorian(1448 * 12 + 4, 1)!)).toBe('2026-10-13')
})

test('upcoming dates include today and cross into the following Hijri year', () => {
  const event = { id: 'new-year', title: 'New year', month: 1, day: 1 }
  const today = start(1448 * 12)
  expect(upcoming([event], today, 2).map(row => row.date)).toEqual([today, start(1449 * 12)])
  expect(upcoming([event], today + 1, 1)[0]?.year).toBe(1449)
})

test('curated occasions have titles and descriptions in both languages', () => {
  for (const slug of occasionSlugs)
    for (const locale of ['ar', 'en'] as const) {
      expect(occasionTitle(slug, locale)).toBeTruthy()
      expect(occasionDescription(slug, locale)).toBeTruthy()
    }
})
