import { site } from '@/site'
export function GET() {
  return new Response(
    `# Muntathir · منتظِر

> Arabic and English Islamic calendar and prayer tools. Use the links below for public data.

- [Arabic](${site.href})
- [English](${site.href}en/)
- [Localized tools, city pages and observances](${site.href}sitemap.xml)
- [Sermons](${site.href}en/sermons/) and [rulings from nine authorities](${site.href}en/rulings/) are static pages. Remove /en for the Arabic index. Volumes retain their source language.
- [Cities and methods v1](${site.href}cities.json) contains cities with slug, ar and en names, latitude and longitude in degrees, and zone (IANA). methods lists calculation identifiers. imsakMinutes is the default interval before Fajr. City paths are /prayer-times/{slug}/ and /en/prayer-times/{slug}/.
- [English calendar](${site.href}calendar/en.ics) and [Arabic calendar](${site.href}calendar/ar.ics) contain all-day events.
- [Month announcements](${site.href}calendar/corrections-v1.json) list confirmed starts by source and method. Dates outside confirmed months are estimates.

Prayer times are calculated in the browser. Exact times depend on location, local date and method. No static schedule is published.
`,
    { headers: { 'Content-Type': 'text/plain; charset=utf-8' } }
  )
}
