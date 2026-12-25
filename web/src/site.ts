export const site = new URL('https://منتظر.com')
export const playStore = 'https://play.google.com/store/apps/details?id=com.aljaroudi.muntathir'
export const appStore = 'https://apps.apple.com/app/muntathir/id6824304362'
export const paths = { ar: '/', en: '/en/' } as const
export type Locale = keyof typeof paths
export const isPreview = typeof process !== 'undefined' && process.env.VERCEL_ENV === 'preview'

// Bare "ar" may default to Latin digits depending on the browser's ICU data.
export function formatLocale(locale: string) {
  if (locale === 'ar') return 'ar-SA-u-nu-arab'
  return (
    (typeof navigator !== 'undefined' && navigator.languages?.find(tag => /^en-/i.test(tag))) ||
    'en'
  )
}
