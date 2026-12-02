// Clip coordinates are the settled Blender keyframes, sampled at 24 fps.
const key = seconds => Math.round(seconds * 24) / 24;
export const prayers = { Fajr: 2, Dhuhr: 4, Asr: 4, Maghrib: 3, Isha: 4 };
const takbir = 'اللَّهُ أَكْبَرُ';
const praise = 'اللَّهُمَّ صَلِّ عَلَىٰ مُحَمَّدٍ وَآلِ مُحَمَّدٍ';
const testimony = '**أَشْهَدُ أَنْ لَا إِلَٰهَ إِلَّا اللَّهُ وَحْدَهُ لَا شَرِيكَ لَهُ وَأَشْهَدُ أَنَّ مُحَمَّدًا عَبْدُهُ وَرَسُولُهُ اللَّهُمَّ صَلِّ عَلَىٰ مُحَمَّدٍ وَآلِ مُحَمَّدٍ**';
const tasbih = 'سُبْحَانَ اللَّهِ وَالْحَمْدُ لِلَّهِ وَلَا إِلَٰهَ إِلَّا اللَّهُ وَاللَّهُ أَكْبَرُ.';
const bow = '**سُبْحَانَ رَبِّيَ الْعَظِيمِ** وَبِحَمْدِهِ. ' + praise;
const prostration = '**سُبْحَانَ رَبِّيَ الْأَعْلَىٰ** وَبِحَمْدِهِ. ' + praise;

export function lesson(prayer) {
  const rounds = prayers[prayer];
  const steps = [];
  for (let round = 1; round <= rounds; round++) {
    function add(label, cue, words, from, to = from, recommended = false) {
      const previous = steps.at(-1);
      const hold = previous?.speakAt ? 0 : previous ? Math.max(1.4, previous.words.split(/\s+/u).length * .65) : 0;
      const start = previous ? previous.time + hold : 0;
      steps.push({round, label, cue, words, recommended, start, from:key(from), to:key(to),
        time: start + Math.abs(key(to)-key(from))});
    }
    function raise(opening = false) {
      add(opening ? 'Opening takbīr' : 'Takbīr', '', opening ? '**'+takbir+'**' : takbir, 21, 23, !opening);
      const step = steps.at(-1);
      step.speakAt = 22;
      step.time += 1.4; // Reading time between raising and lowering in the silent preview.
    }
    if (round === 1) {
      add('Stand', 'Stand with hands on the thighs and fingers together.', '', 0);
      raise(true);
    } else {
      add('Rise to stand', 'Press the hands against the floor as you rise.', '',16.7,20);
    }
    if (round <= 2) {
      add('Recite al-Fātiḥah', 'Recite the opening chapter while standing.', '**الفاتحة**',0);
      add('Example sūrah · Al-Ikhlāṣ (112)', 'Recite a complete sūrah while standing.', '**بِسْمِ اللَّهِ الرَّحْمَٰنِ الرَّحِيمِ. قُلْ هُوَ اللَّهُ أَحَدٌ. اللَّهُ الصَّمَدُ. لَمْ يَلِدْ وَلَمْ يُولَدْ. وَلَمْ يَكُنْ لَهُ كُفُوًا أَحَدٌ**',0);
    } else {
      add('Recite the four tasbīḥāt', 'Recite once. Two further repetitions are recommended.',
        '**'+tasbih+'** '+tasbih+' '+tasbih,0);
    }
    if (round === 2) {
      add('Qunūt', '', 'اللهُمَّ صَلِّ عَلَى مُحَمَّدٍ وَآلِ مُحَمَّد',23,25,true);
      steps.at(-1).speakAt = 24;
      steps.at(-1).time += 3.498667; // Bundled qunūt recitation.
    }
    raise();
    add('Bow','Settle in rukūʿ before reciting.',bow,1,2.7);
    add('Stand upright','Straighten fully after rukūʿ.', 'سَمِعَ اللَّهُ لِمَنْ حَمِدَهُ.',3.6,5.2);
    raise();
    add('First prostration','Receive the floor with the hands first, then settle into sujūd.',prostration,6,8.6);
    add('Sit upright','Sit low, right foot over left.', 'أَسْتَغْفِرُ اللَّهَ رَبِّي وَأَتُوبُ إِلَيْهِ',9.6,11.3);
    add('Second prostration','Return to the same prostration posture.',prostration,12.3,14);
    add('Sit after prostration','Settle upright before continuing.', '',15,16.7);
    if (round === rounds) {
      add('Final tashahhud','Remain seated for the testimony.', 'بِسْمِ اللَّهِ وَبِاللَّهِ وَخَيْرُ الْأَسْمَاءِ لِلَّهِ. '+testimony,16.7);
      add('Salām','Conclude the prayer while seated.',
        'السَّلَامُ عَلَيْكَ أَيُّهَا النَّبِيُّ وَرَحْمَةُ اللَّهِ وَبَرَكَاتُهُ. السَّلَامُ عَلَيْنَا وَعَلَىٰ عِبَادِ اللَّهِ الصَّالِحِينَ. **السَّلَامُ عَلَيْكُمْ وَرَحْمَةُ اللَّهِ وَبَرَكَاتُهُ**',16.7);
    } else if (round === 2) {
      add('Tashahhud','Remain seated for the testimony.', 'الْحَمْدُ لِلَّهِ. '+testimony+' وَتَقَبَّلْ شَفَاعَتَهُ فِي أُمَّتِهِ وَارْفَعْ دَرَجَتَهُ.',16.7);
      add('Prepare to rise','Continue into the next rakʿah.', 'بِحَوْلِ اللَّهِ وَقُوَّتِهِ أَقُومُ وَأَقْعُدُ وَأَرْكَعُ وَأَسْجُدُ',16.7,16.7,true);
    }
  }
  return steps;
}
