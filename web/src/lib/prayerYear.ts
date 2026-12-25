import { currentMonthIndex } from '@/calendar'
import { monthName } from '@/calendar-view'
import { dayMs, iso, start } from './dates'
import { schedule, type Place } from './prayer'
import { formatLocale, type Locale } from '@/site'

const curves = ['fajr', 'dhuhr', 'maghrib'] as const
const colors = ['#57ebff', '#ffe55c', '#fff']
type Reading = { at: number; hour: number }
type Day = Partial<Record<(typeof curves)[number] | 'sunrise' | 'sunset', Reading>>

export function prayerYear(place: Place, day: number, lunar: boolean) {
  const date = new Date(day * dayMs)
  const year = lunar ? Math.floor(currentMonthIndex(start, date) / 12) : date.getUTCFullYear()
  const boundary = (month: number) =>
    lunar ? start(year * 12 + month) : Date.UTC(year, month, 1) / dayMs
  const first = boundary(0)
  const wall = new Intl.DateTimeFormat('en-GB', {
    timeZone: place.zone,
    hour: '2-digit',
    minute: '2-digit',
    hourCycle: 'h23',
  })
  const days = Array.from({ length: boundary(12) - first }, (_, index) => {
    const readings: Day = {}
    for (const { name, at } of schedule(place, iso(first + index))) {
      if (name === 'imsak' || name === 'isha' || name === 'midnight' || name === 'asr') continue
      const [h, m] = wall.format(at).split(':').map(Number)
      readings[name] = { at, hour: h! + m! / 60 }
    }
    return readings
  })
  return { year, first, days, quarters: [0, 3, 6, 9].map(boundary) }
}

type Year = ReturnType<typeof prayerYear>

function draw(canvas: HTMLCanvasElement, year: Year, compact: boolean) {
  const ctx = canvas.getContext('2d')!
  const { width, height } = canvas
  const step = width / (year.days.length - 1)
  const y = (hour: number) => (hour * height) / 24
  ctx.clearRect(0, 0, width, height)
  year.days.forEach(({ sunrise, sunset, dhuhr }, i) => {
    if (!sunrise || !sunset || !dhuhr) return
    const sky = ctx.createLinearGradient(0, 0, 0, height)
    const stop = (hour: number, color: string) =>
      sky.addColorStop(Math.max(0, Math.min(1, hour / 24)), color)
    stop(sunrise.hour - 2, '#0b122b')
    stop(sunrise.hour - 0.6, '#524e92')
    stop(sunrise.hour, '#ee8e87')
    stop(sunrise.hour + 1, '#5ba4d4')
    stop(dhuhr.hour, '#1e5da8')
    stop(sunset.hour - 1, '#5ba4d4')
    stop(sunset.hour, '#f9844a')
    stop(sunset.hour + 0.6, '#524e92')
    stop(sunset.hour + 2, '#0b122b')
    ctx.fillStyle = sky
    ctx.fillRect(Math.floor((i - 0.5) * step), 0, Math.ceil(step) + 1, height)
  })
  if (!compact) {
    ctx.fillStyle = '#ffffff55'
    for (const day of year.quarters.slice(1)) ctx.fillRect((day - year.first) * step, 0, 2, height)
  }
  ctx.lineJoin = 'round'
  curves.forEach((name, index) => {
    ctx.beginPath()
    year.days.forEach((day, i) => {
      const current = day[name],
        previous = year.days[i - 1]?.[name]
      if (!current) return
      if (!previous || Math.abs(previous.hour - current.hour) > 12)
        ctx.moveTo(i * step, y(current.hour))
      else ctx.lineTo(i * step, y(current.hour))
    })
    ctx.lineWidth = compact ? 6 : 8
    ctx.strokeStyle = '#000b'
    ctx.stroke()
    ctx.lineWidth -= 3
    ctx.strokeStyle = colors[index]!
    ctx.stroke()
  })
}

function mark(canvas: HTMLCanvasElement, year: Year, day: number) {
  canvas.parentElement!.style.setProperty(
    '--day',
    (100 * (day - year.first)) / (year.days.length - 1) + '%'
  )
}

export function setupPrayerYear(locale: Locale) {
  const root = document.querySelector<HTMLElement>('#prayer-year')!
  const preview = root.querySelector('button')!
  const mini = preview.querySelector('canvas')!
  const dialog = root.querySelector('dialog')!
  const plot = dialog.querySelector('canvas')!
  const slider = dialog.querySelector('input')!
  const buttons = dialog.querySelectorAll<HTMLButtonElement>('.toggle button')
  const lang = formatLocale(locale)
  // These are wall-clock labels, independent of the selected day's UTC offset.
  const axis = new Intl.DateTimeFormat(lang, { timeZone: 'UTC', timeStyle: 'short' })
  const hours = dialog.querySelector('.hours')!
  hours.replaceChildren(
    ...[0, 6, 12, 18, 24].map(hour => {
      const tick = document.createElement('span')
      tick.textContent = axis.format(Date.UTC(2000, 0, 1, hour))
      return tick
    })
  )
  const number = new Intl.NumberFormat(lang, { useGrouping: false })
  const civil = new Intl.DateTimeFormat(lang, {
    calendar: 'gregory',
    timeZone: 'UTC',
    dateStyle: 'full',
  })
  const month = new Intl.DateTimeFormat(lang, {
    calendar: 'gregory',
    timeZone: 'UTC',
    month: 'short',
  })
  const labels = dialog.querySelectorAll('dt')
  const values = dialog.querySelectorAll('dd')
  labels.forEach((el, i) => el.style.setProperty('--curve', colors[i]!))
  // Keep one year per calendar for the current location, including while scrubbing across January.
  const years = new Map<boolean, Year>()
  function yearFor(place: Place, day: number, lunar: boolean) {
    const cached = years.get(lunar)
    if (cached && day >= cached.first && day < cached.first + cached.days.length) return cached
    const year = prayerYear(place, day, lunar)
    years.set(lunar, year)
    return year
  }

  function show(place: Place, day: number, lunar: boolean) {
    const clock = new Intl.DateTimeFormat(lang, { timeZone: place.zone, timeStyle: 'short' })
    const year = yearFor(place, day, lunar)
    buttons.forEach((button, i) => {
      button.setAttribute('aria-pressed', String(Boolean(i) === lunar))
      button.onclick = () => show(place, slider.valueAsNumber, Boolean(i))
    })
    draw(plot, year, false)
    dialog.querySelectorAll('.months span').forEach((el, i) => {
      const first = year.quarters[i]!
      el.textContent = lunar ? monthName(first, locale) : month.format(first * dayMs)
    })
    slider.min = String(year.first)
    slider.max = String(year.first + year.days.length - 1)
    slider.valueAsNumber = day
    function select() {
      const selected = slider.valueAsNumber
      mark(plot, year, selected)
      const date = new Date(selected * dayMs)
      const h = currentMonthIndex(start, date)
      const hijri = [
        number.format(selected - start(h) + 1),
        monthName(start(h), locale),
        number.format(Math.floor(h / 12)),
        locale === 'ar' ? 'هـ' : 'AH',
      ].join(' ')
      const gregorian = civil.format(date)
      dialog.querySelector('[data-primary]')!.textContent = lunar ? hijri : gregorian
      dialog.querySelector('[data-secondary]')!.textContent = lunar ? gregorian : hijri
      const spoken = curves.map((name, i) => {
        const time = year.days[selected - year.first]![name]
        const value = time ? clock.format(time.at) : '—'
        values[i]!.textContent = value
        return labels[i]!.textContent + ' ' + value
      })
      slider.setAttribute('aria-valuetext', [gregorian, hijri, ...spoken].join(', '))
    }
    slider.oninput = select
    select()
  }

  let placeKey = ''
  let previousDate = ''
  let render: (() => void) | undefined
  let visible = false
  const observer = new IntersectionObserver(entries => {
    visible = entries.some(entry => entry.isIntersecting)
    if (visible) render?.()
  })
  observer.observe(root)
  return (place: Place, date: string) => {
    const key = [place.latitude, place.longitude, place.zone].join('/')
    if (placeKey === key && previousDate === date) return
    if (placeKey !== key) {
      dialog.close()
      years.clear()
    }
    placeKey = key
    previousDate = date
    const initial = Date.parse(date) / dayMs
    root.hidden = false
    preview.querySelector('[data-year]')!.textContent = number.format(
      new Date(initial * dayMs).getUTCFullYear()
    )
    preview.disabled = true
    render = () => {
      if (!preview.disabled) return
      const base = yearFor(place, initial, false)
      draw(mini, base, true)
      mark(mini, base, initial)
      preview.disabled = false
      preview.onclick = () => {
        show(place, initial, false)
        dialog.showModal()
      }
    }
    if (visible) render?.()
  }
}
