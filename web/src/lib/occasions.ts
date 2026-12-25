import events from '@shared/generated/events.json'
import type { Locale } from '@/site'

const details: Record<string, Record<Locale, string>> = {
  'husayn-death': {
    en: 'On Ashura, communities remember Imam Husayn and his companions who were killed at Karbala in 61 AH. Arbaeen follows in the month of Safar.',
    ar: 'في يوم عاشوراء يستذكر المؤمنون استشهاد الإمام الحسين وأصحابه في كربلاء سنة ٦١ هـ. وتأتي زيارة الأربعين في شهر صفر.',
  },
  arbaeen: {
    en: 'Arbaeen marks forty days since Ashura. Pilgrims travel to Karbala to visit the shrine of Imam Husayn, many making the journey on foot.',
    ar: 'يحلّ الأربعين بعد أربعين يومًا من عاشوراء. يقصد الزوّار كربلاء لزيارة مرقد الإمام الحسين، ويسير كثيرون منهم مشيًا على الأقدام.',
  },
  'mahdi-birth': {
    en: 'On the fifteenth of Sha’ban, Twelver Shia Muslims celebrate the birth of Imam Muhammad al-Mahdi. The occasion falls midway through the month before Ramadan.',
    ar: 'في النصف من شعبان يحتفل الشيعة الإمامية بذكرى ولادة الإمام محمد المهدي، وذلك في الشهر الذي يسبق رمضان.',
  },
  fitr: {
    en: 'Eid al-Fitr opens Shawwal and marks the end of the Ramadan fast. The first day depends on when the new lunar month begins, so dates can vary between communities.',
    ar: 'يأتي عيد الفطر في أول شوّال بعد انتهاء صيام شهر رمضان. وقد يختلف يوم العيد بين البلدان تبعًا لثبوت هلال الشهر الجديد.',
  },
  arafah: {
    en: 'Pilgrims gather on the plain of Arafat during Hajj. The Day of Arafah falls one day before Eid al-Adha.',
    ar: 'يجتمع الحجّاج في صعيد عرفات للوقوف والدعاء ضمن مناسك الحجّ. ويأتي يوم عرفة قبل عيد الأضحى بيوم واحد.',
  },
  adha: {
    en: 'Eid al-Adha follows the Day of Arafah during Hajj. It commemorates the willingness of Prophet Ibrahim to sacrifice his son.',
    ar: 'يأتي عيد الأضحى بعد يوم عرفة في موسم الحجّ، وفيه يستذكر المسلمون امتثال النبي إبراهيم لأمر الله بذبح ابنه.',
  },
  ghadir: {
    en: 'Eid al-Ghadir commemorates the Prophet Muhammad’s address at Ghadir Khumm on his return from the Farewell Pilgrimage. Shia Muslims celebrate the declaration of Imam Ali’s leadership.',
    ar: 'يستذكر المسلمون الشيعة في عيد الغدير إعلان النبي محمد ﷺ ولاية الإمام علي في غدير خمّ عند عودته من حجّة الوداع.',
  },
}
export const occasionSlugs = Object.keys(details)
export function occasionTitle(slug: string, locale: Locale): string {
  return events.find(event => event.id === slug)!.title[locale]
}
export function occasionDescription(slug: string, locale: Locale): string {
  return details[slug]![locale]
}
