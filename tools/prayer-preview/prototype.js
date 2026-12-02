const viewer = document.querySelector('model-viewer');
const figure = document.querySelector('#figure');
const play = document.querySelector('#play');
const angle = document.querySelector('#angle');
const end = 176 / 24;
let time = 0, frame = 0, previous = 0;

// Compare matching postures even though the lesson uses a different timeline.
const anchors = [[0,16.7083],[1,16.7083],[3,20],[4,20],[124/24,22],[148/24,22],[end,20]];
function draw() {
  let sample = time;
  if (figure.value === 'prayer.glb') {
    const i = anchors.findIndex(([t]) => t >= time);
    const [a,x] = anchors[Math.max(0,i-1)], [b,y] = anchors[i];
    sample = b === a ? x : x+(y-x)*(time-a)/(b-a);
  }
  viewer.currentTime = sample;
  // Both models face forward, but the lesson figure travels across the floor.
  const seated = Math.max(0,Math.min(1,(3-time)/2));
  viewer.cameraTarget = '0m '+(.84-.34*seated)+'m '+(figure.value === 'prayer.glb' ? .5*seated : 0)+'m';
}
function stop() {
  cancelAnimationFrame(frame);
  frame = 0;
  play.textContent = 'Play';
}
function tick(now) {
  time = Math.min(end,time+(now-previous)/1000);
  previous = now;
  draw();
  if (time >= end) stop();
  else frame = requestAnimationFrame(tick);
}
play.onclick = () => {
  if (frame) return stop();
  if (time >= end) time = 0;
  previous = performance.now();
  frame = requestAnimationFrame(tick);
  play.textContent = 'Pause';
};
document.querySelectorAll('[data-time]').forEach(button => button.onclick = () => {
  stop();
  time = Number(button.dataset.time);
  draw();
  viewer.jumpCameraToGoal();
});
angle.onchange = () => {
  viewer.cameraOrbit = angle.value+'deg 85deg 3.3m';
  viewer.jumpCameraToGoal();
};
figure.onchange = () => {
  if (viewer.getAttribute("src") === figure.value) return;
  stop();
  play.disabled = true;
  viewer.animationName = figure.value === "prototype.glb" ? "Pose review" : "One rakʿah";
  viewer.src = figure.value;
};
function ready() {
  viewer.pause();
  play.disabled = false;
  draw();
  viewer.jumpCameraToGoal();
}
viewer.addEventListener('load',ready);
viewer.addEventListener('error',() => {stop(); play.disabled = true; play.textContent = 'Model unavailable';});
if (viewer.loaded) ready();
