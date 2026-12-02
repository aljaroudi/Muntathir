import { lesson, prayers } from './lesson.mjs';
const viewer = document.querySelector('model-viewer');
const byId = id => document.getElementById(id);
const previous = byId('previous'), play = byId('play'), next = byId('next');
const reduced = matchMedia('(prefers-reduced-motion: reduce)');
const selector = byId("prayer");
const takbirVoice = new Audio("takbir.m4a");
const qunutVoice = new Audio("qunut.m4a");
let activeVoice;
let voicedStep = -1;
let steps, duration, current = 0, frame = 0, shown = -1;

function draw() {
  const segment = steps.findLast(step => step.start <= current);
  const elapsed = current - segment.start;
  const index = steps.indexOf(segment);
  let pose = segment.from + Math.min(elapsed, segment.to - segment.from);
  let voiceOffset = -1;
  let speaking = false;
  if (segment.speakAt !== undefined) {
    voiceOffset = elapsed - (segment.speakAt - segment.from);
    const lowerAt = segment.time - (segment.to - segment.speakAt);
    speaking = voiceOffset >= 0 && current < lowerAt;
    if (voiceOffset >= 0) pose = segment.speakAt + Math.max(0, current - lowerAt);
  }
  viewer.currentTime = reduced.matches ? (speaking ? segment.speakAt : segment.to) : pose;
  if (frame && speaking) {
    if (voicedStep !== index) {
      voicedStep = index;
      activeVoice?.pause();
      activeVoice = segment.label === 'Qunūt' ? qunutVoice : takbirVoice;
      activeVoice.currentTime = voiceOffset;
      activeVoice.play().catch(() => {});
    }
  } else {
    voicedStep = -1;
    activeVoice?.pause();
  }
  if (shown !== index) {
    shown = index;
    byId('count').textContent = `${selector.value} · Rakʿah ${segment.round} of ${prayers[selector.value]}`;
    byId('pose').textContent = steps[index].label;
    byId('cue').textContent = segment.words ? '' : segment.cue;
    byId('pose').style.opacity = segment.recommended ? '.7' : '1';
    byId('words').replaceChildren(...segment.words.split('**').map((text,i) => {
      if (i % 2 === 0) return document.createTextNode(text);
      const strong = document.createElement('strong');
      strong.textContent = text;
      return strong;
    }));
  }
  byId('words').hidden = !segment.words;
  previous.disabled = index === 0;
  next.disabled = index === steps.length - 1;
  play.textContent = frame ? 'Pause' : current >= duration ? 'Replay' : 'Play';
}

function stop() {
  cancelAnimationFrame(frame);
  frame = 0;
  draw();
}

function travel(to) {
  cancelAnimationFrame(frame);
  const start = current, began = performance.now();
  function tick(now) {
    const distance = Math.min(Math.abs(to-start), Math.max(0, now-began)/1000);
    current = start + Math.sign(to-start)*distance;
    if (distance >= Math.abs(to-start)) {
      current = to;
      stop();
    } else {
      frame = requestAnimationFrame(tick);
      draw();
    }
  }
  tick(began);
}

function advance(direction) {
  const step = steps[shown + direction];
  if (!step) return;
  current = step.speakAt === undefined ? step.time : step.start + step.speakAt - step.from;
  stop();
}

function error() {
  byId('pose').textContent = 'Couldn’t load the prayer preview';
  byId('cue').textContent = 'Check that the model and local viewer files are available, then reload.';
}
viewer.addEventListener('error', error);
try {
  for (const [name, rounds] of Object.entries(prayers)) selector.add(new Option(name+' · '+rounds+' rakʿahs',name));
  await customElements.whenDefined('model-viewer');
  if (!viewer.loaded) await new Promise(resolve => viewer.addEventListener('load', resolve, {once:true}));
  viewer.pause();
  play.disabled = false;
  previous.onclick = () => advance(-1);
  next.onclick = () => advance(1);
  play.onclick = () => {
    if (frame) return stop();
    if (current >= duration) current = 0;
    travel(duration);
  };
  selector.onchange = () => {
    cancelAnimationFrame(frame);
    frame = current = 0;
    shown = -1;
    steps = lesson(selector.value);
    duration = steps.at(-1).time + 8;
    draw();
  };
  selector.onchange();
} catch { error(); }
