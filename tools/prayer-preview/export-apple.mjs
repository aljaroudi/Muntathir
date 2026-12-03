import {writeFileSync} from 'node:fs';
import {lesson, prayers} from './lesson.mjs';

const guides = Object.fromEntries(Object.keys(prayers).map(name => [
  name.toLowerCase(),
  lesson(name).map(({round, label, cue, words, recommended, from, to, speakAt}) => ({
    round, label, cue, recommended, from, to, speakAt,
    phrases: words.split('**').map((text, i) => ({text, recommended: i % 2 === 0})).filter(p => p.text),
  })),
]));
writeFileSync(new URL('../../apple/AssetPacks/PrayerGuide/PrayerLessons.json', import.meta.url), JSON.stringify(guides));
