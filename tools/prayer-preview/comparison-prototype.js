// Throwaway study. Both treatments follow the lesson skeleton at 24 fps.
import * as T from "three";
import { GLTFLoader } from "./node_modules/three/examples/jsm/loaders/GLTFLoader.js";
const $ = (s) => document.querySelector(s);
const frames = [0, 44, 65, 125, 166, 206, 250, 271];
const labels = [
  "Stand",
  "Half bow",
  "Ruku",
  "Return upright",
  "Lower",
  "Sujud",
  "Rise to sit",
  "Sit",
];
const lesson = await fetch("steps.json").then((r) => r.json());
const model = await new GLTFLoader().loadAsync("prayer.glb");
const mixer = new T.AnimationMixer(model.scene);
mixer.clipAction(model.animations[0]).play();
import {
  V,
  camera,
  skin,
  ink,
  sage,
  dark,
  cream,
  mid,
  axis,
  xy,
  poseAt,
  illustrate,
} from "./illustration.mjs";
const [a, b, original] = document.querySelectorAll("canvas");
for (const c of [a, b, original]) {
  c.width = 800;
  c.height = 800;
}
const renderer = new T.WebGLRenderer({ alpha: true, antialias: true });
renderer.setSize(800, 800);
const scene = new T.Scene(),
  body = new T.Group();
const light = new T.DirectionalLight(0xfff5de, 2.25);
light.position.set(-3, 5, 3);
scene.add(body, light, new T.HemisphereLight(0xfffaf1, 0xd8c3b0, 1.65));
const sphere = new T.SphereGeometry(1, 32, 24);
const materials = new Map();
function mesh(geo, color, p) {
  if (!materials.has(color))
    materials.set(color, new T.MeshStandardMaterial({ color, roughness: 1 }));
  const m = new T.Mesh(geo, materials.get(color));
  m.position.copy(p);
  body.add(m);
  return m;
}
function oval(p, x, y, z, color, q) {
  const m = mesh(sphere, color, p);
  m.scale.set(x, y, z);
  if (q) m.quaternion.copy(q);
  return m;
}
function cloth(p, r, width, depth, color, rings) {
  const geo = new T.LatheGeometry(
    rings.map(([h, w]) => new T.Vector2(w, h)),
    32,
  );
  const m = mesh(geo, color, p);
  m.scale.set(width, p.distanceTo(r), depth);
  m.quaternion.copy(axis(p, r));
}
const sleeve = [
  [-0.18, 0],
  [-0.14, 0.72],
  [0, 1],
  [0.48, 0.96],
  [0.93, 0.84],
  [1, 0.8],
  [1.03, 0],
];
function segment(p, r, w, color) {
  oval(mid(p, r), w, p.distanceTo(r) / 2 + w * 0.63, w, color, axis(p, r));
}
function sculpt({ hip, neck, head, face, legs, arms }) {
  for (const m of body.children)
    if (m.geometry !== sphere) m.geometry.dispose();
  body.clear();
  for (const [h, k, f, t, end] of legs) {
    segment(f, t, 0.048, skin);
    segment(t, end, 0.031, skin);
    cloth(h, k, 0.109, 0.113, cream, sleeve);
    oval(k, 0.094, 0.094, 0.094, cream);
    cloth(k, f, 0.095, 0.098, cream, [
      [-0.1, 0],
      [0, 1],
      [0.32, 1.04],
      [0.92, 0.78],
      [0.94, 0],
    ]);
  }
  cloth(hip, neck, 0.226, 0.146, sage, [
    [-0.19, 0],
    [-0.18, 1.05],
    [0.24, 0.95],
    [0.72, 0.98],
    [0.9, 1],
    [0.97, 0.75],
    [1, 0.35],
    [1, 0],
  ]);
  cloth(hip, neck, 0.227, 0.147, dark, [
    [-0.18, 1.05],
    [-0.15, 1.05],
  ]);
  segment(neck, head, 0.071, skin);
  cloth(hip, neck, 0.09, 0.09, dark, [
    [0.95, 1],
    [1.04, 1],
    [1.04, 0],
  ]);
  for (const [s, e, w, d] of arms) {
    cloth(s, e, 0.084, 0.084, sage, sleeve);
    oval(e, 0.071, 0.071, 0.071, sage);
    cloth(e, w, 0.073, 0.073, sage, sleeve);
    cloth(e, w, 0.074, 0.074, dark, [
      [0.86, 0.88],
      [0.99, 0.84],
      [1, 0],
    ]);
    const hand = oval(
      mid(w, d),
      0.045,
      w.distanceTo(d) * 0.55,
      0.022,
      skin,
      axis(w, d),
    );
    hand.rotateY(1.57 * (1 - Math.abs(d.z - w.z) / 0.16));
  }
  const local = (x, y, z) => V(x, y, z).applyQuaternion(face).add(head);
  oval(head, 0.101, 0.137, 0.113, skin, face);
  oval(local(0, 0.056, -0.018), 0.108, 0.101, 0.119, ink, face);
  oval(local(0, 0.018, -0.063), 0.103, 0.106, 0.076, ink, face);
  oval(local(0, -0.01, 0.105), 0.018, 0.022, 0.024, skin, face);
  for (const side of [-1, 1]) {
    oval(local(0.098 * side, -0.005, -0.01), 0.018, 0.03, 0.022, skin, face);
    oval(local(0.055 * side, 0.005, 0.094), 0.014, 0.003, 0.006, ink, face);
  }
  oval(local(0, -0.066, 0.081), 0.021, 0.002, 0.008, ink, face);
}
function ellipse(ctx, p, x, y, color, angle = 0) {
  ctx.fillStyle = color;
  ctx.beginPath();
  ctx.ellipse(...xy(p), x, y, angle, 0, 7);
  ctx.fill();
}
function base(ctx) {
  ctx.clearRect(0, 0, 800, 800);
  ellipse(ctx, V(0, 0, 0.43), 305, 17, "#32524619");
  if (ctx.canvas !== original)
    ellipse(ctx, V(0, 0.009, 1.095), 25, 5, "#a36538");
}
function draw(frame) {
  const pose = poseAt(model, mixer, frame);
  if (!a.parentElement.hidden) sculpt(pose);
  for (const c of [a, b, original]) {
    if (c.parentElement.hidden) continue;
    const ctx = c.getContext("2d");
    if (c === b) {
      ctx.clearRect(0, 0, 800, 800);
      illustrate(
        {
          save: () => ctx.save(),
          restore: () => ctx.restore(),
          transform: (x, y, r) => {
            ctx.translate(x, y);
            ctx.rotate(r);
          },
          paint: (path, fill, stroke, width, opacity = 1) => {
            const shape = new Path2D(path);
            ctx.globalAlpha = opacity;
            if (fill) {
              ctx.fillStyle = fill;
              ctx.fill(shape);
            }
            if (stroke) {
              ctx.lineCap = ctx.lineJoin = "round";
              ctx.strokeStyle = stroke;
              ctx.lineWidth = width;
              ctx.stroke(shape);
            }
          },
        },
        pose,
      );
    } else {
      base(ctx);
      model.scene.visible = c === original;
      body.visible = c === a;
      renderer.render(scene, camera);
      ctx.drawImage(renderer.domElement, 0, 0);
    }
  }
}
scene.add(model.scene);
const range = $("input"),
  play = $("#play"),
  ref = $("#ref");
if (location.search === "?sheet") {
  $("main").style.display = "none";
  $("a").href = "comparison-prototype.html";
  $("a").textContent = "Motion preview";
  for (let j = 0; j < 8; j++) {
    draw(frames[j]);
    for (const c of [a, b]) {
      const tile = document.createElement("article"),
        copy = c.cloneNode();
      tile.innerHTML =
        "<h2>" + (c === a ? "A" : "B") + " · " + labels[j] + "</h2>";
      copy.getContext("2d").drawImage(c, 0, 0);
      tile.append(copy);
      $("#sheet").append(tile);
    }
  }
} else {
  a.parentElement.hidden = true;
  let last = 0,
    time = 0;
  function stop() {
    last = 0;
    play.textContent = "Play";
  }
  function show(f) {
    range.value = f;
    draw(f);
    $("output").textContent = (f / 24).toFixed(2) + " s";
    $("p").textContent =
      lesson[[24, 86, 144, 230].filter((end) => f > end).length].cue;
    Array.from($("#steps").children).forEach((button, i) =>
      button.setAttribute("aria-pressed", f === frames[i]),
    );
  }
  function seek(f) {
    stop();
    time = f;
    show(f);
  }
  labels.forEach((label, i) => {
    const button = document.createElement("button");
    button.textContent = i + 1 + " · " + label;
    button.onclick = () => seek(frames[i]);
    $("#steps").append(button);
  });
  function tick(now) {
    if (!last) return;
    time = Math.min(
      290,
      time + Math.max(0, now - last) * 0.024 * $("select").value,
    );
    last = now;
    if (Math.round(time) !== +range.value) show(Math.round(time));
    if (time === 290) stop();
    else requestAnimationFrame(tick);
  }
  play.onclick = () => {
    if (last) return stop();
    if (time === 290) time = 0;
    last = performance.now();
    play.textContent = "Pause";
    requestAnimationFrame(tick);
  };
  ref.onclick = () => {
    original.parentElement.hidden = !original.parentElement.hidden;
    ref.setAttribute("aria-pressed", !original.parentElement.hidden);
    draw(+range.value);
  };
  range.oninput = () => seek(+range.value);
  seek(0);
}
