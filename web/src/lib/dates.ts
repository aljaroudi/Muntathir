import feed from '@public/calendar/corrections-v1.json'
import { calendarStarts, currentMonthIndex, occurrences, type CalendarEvent } from '@/calendar'
import { calendarYears } from '@/calendar-view'

export const start = calendarStarts(feed)
export const firstMonth = calendarYears[0]! * 12
export const endMonth = (calendarYears.at(-1)! + 1) * 12
const confirmed = new Set(
  feed.announcements
    .filter(row => row.sourceID === 'naked-eye-middle-east' && row.method === 'nakedEye')
    .map(row => row.month.year * 12 + row.month.month - 1)
)
export const dayMs = 86_400_000
export const iso = (day: number) => new Date(day * dayMs).toISOString().slice(0, 10)
export function isEstimate(month: number, today: number) {
  return start(month) > today && !confirmed.has(month)
}
export function toHijri(day: number) {
  if (!Number.isInteger(day) || day < start(firstMonth) || day >= start(endMonth)) return
  const month = currentMonthIndex(start, new Date(day * dayMs))
  return { month, day: day - start(month) + 1 }
}
export function toGregorian(month: number, day: number) {
  if (!Number.isInteger(month) || month < firstMonth || month >= endMonth) return
  if (!Number.isInteger(day) || day < 1 || day > start(month + 1) - start(month)) return
  return start(month) + day - 1
}

// A 30th may be absent for several years. Skip short months rather than rolling into the next one.
export function upcoming(events: CalendarEvent[], today: number, limit: number) {
  const current = toHijri(today)
  if (!current) return []
  const firstYear = Math.floor(current.month / 12)
  const rows = []
  for (let year = firstYear; year * 12 < endMonth && rows.length < limit; year++) {
    for (const event of occurrences(events, start, year)) {
      if (event.date >= today) rows.push({ ...event, year })
    }
  }
  return rows.slice(0, limit)
}
