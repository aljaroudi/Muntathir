import { cities } from './cities'
import { occasionSlugs } from './occasions'

export const tools = {
  'prayer-times': {
    en: 'Prayer times',
    ar: 'مواقيت الصلاة',
    description: {
      en: 'Find the next prayer and daily times from Imsak to midnight. Choose a city or use your location.',
      ar: 'اعرف وقت الصلاة القادمة ومواقيت اليوم من الإمساك إلى منتصف الليل. اختر مدينة أو استخدم موقعك.',
    },
  },
  qibla: {
    en: 'Qibla direction',
    ar: 'اتجاه القبلة',
    description: {
      en: 'Find the direction of the Kaaba from your location, measured clockwise from true north.',
      ar: 'اعرف اتجاه الكعبة من موقعك بالدرجات مع عقارب الساعة بدءًا من الشمال الحقيقي.',
    },
  },
  converter: {
    en: 'Date converter',
    ar: 'تحويل التاريخ',
    description: {
      en: 'Convert between Hijri and Gregorian dates using the same month starts as the Muntathir calendar.',
      ar: 'حوّل بين التاريخين الهجري والميلادي وفق بدايات الشهور في تقويم منتظِر.',
    },
  },
  occasions: {
    en: 'Islamic occasions',
    ar: 'المناسبات الإسلامية',
    description: {
      en: 'Explore the Hijri year by occasion and find corresponding Gregorian dates.',
      ar: 'تصفّح مناسبات السنة الهجرية واعرف تواريخها الميلادية.',
    },
  },
}
export type Tool = keyof typeof tools
export const toolPaths = [
  ...Object.keys(tools),
  ...cities.map(city => 'prayer-times/' + city.slug),
  ...occasionSlugs.map(slug => 'occasions/' + slug),
]
