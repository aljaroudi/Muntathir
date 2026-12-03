import assert from 'node:assert/strict';
import {lesson, prayers} from './lesson.mjs';

for (const [name,n] of Object.entries(prayers)) {
  const steps = lesson(name);
  assert.equal(steps.filter(s => s.label === 'Bow').length, n);
  assert.equal(steps.filter(s => /^(First|Second) prostration$/.test(s.label)).length, 2*n);
  assert.deepEqual(steps.filter(s => s.label === 'Qunūt').map(s=>s.round),[2]);
  assert.equal(steps.filter(s=>s.label.includes('four tasbīḥāt')).length,n-2);
  assert.equal(steps.filter(s=>s.label==='Tashahhud').length,Number(n>2));
  assert.equal(steps.at(-1).round,n);
  assert.equal(steps.at(-1).label,'Salām');
  for (const [i,s] of steps.entries()) {
    if (s.label === 'Qunūt') {
      assert.deepEqual([s.from, s.speakAt, s.to, s.recommended], [23,24,25,true]);
      assert.equal(steps[i+1].label, 'Takbīr');
      assert.equal(steps[i+1].start, s.time);
    }
    if (/takbīr/i.test(s.label)) assert.deepEqual([s.from,s.speakAt,s.to],[21,22,23]);
    if (i) assert.ok(s.start >= steps[i-1].time);
  }
}

const {readFileSync} = await import('node:fs');
const bundled = JSON.parse(readFileSync(new URL('../../apple/AssetPacks/PrayerGuide/PrayerLessons.json', import.meta.url)));
for (const name of Object.keys(prayers)) {
  const source = lesson(name);
  const native = bundled[name.toLowerCase()];
  assert.equal(native.length, source.length);
  source.forEach(({round, label, cue, recommended, from, to, speakAt, words}, index) => {
    const {phrases, ...step} = native[index];
    assert.deepEqual(step, {round, label, cue, recommended, from, to, ...(speakAt && {speakAt})});
    assert.equal(phrases.map(p => p.recommended ? p.text : '**' + p.text + '**').join(''), words);
  });
}
