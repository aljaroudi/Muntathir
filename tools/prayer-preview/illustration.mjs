import * as T from "three";
const V = (...a) => new T.Vector3(...a);
const camera = new T.OrthographicCamera(-1, 1, 1, -1, 0.01, 20);
camera.position.set(-6, 1.28, 1.85);
camera.lookAt(0, 0.88, 0.36);
camera.updateMatrixWorld();
const skin = "#bb7854",
  ink = "#302e2b",
  sage = "#609280",
  dark = "#34675e",
  cream = "#e3d5b8";
const mid = (p, r, t = 0.5) => p.clone().lerp(r, t);
const axis = (p, r) =>
  new T.Quaternion().setFromUnitVectors(
    V(0, 1, 0),
    r.clone().sub(p).normalize(),
  );
const xy = (p) => {
  const v = p.clone().project(camera);
  return [400 + 400 * v.x, 400 - 400 * v.y];
};
export { V, camera, skin, ink, sage, dark, cream, mid, axis, xy };
export function poseAt(model, mixer, frame) {
  const joint = (name) =>
    model.scene.getObjectByName(name).getWorldPosition(V());
  mixer.setTime(frame / 24);
  model.scene.updateMatrixWorld();
  const hip = joint("Torso"),
    neck = joint("Head"),
    face = axis(hip, neck);
  const head = V(0, 0.154, 0.015).applyQuaternion(face).add(neck);
  const legs = [],
    arms = [];
  for (const side of ["R", "L"]) {
    const [h, k, f, t, s, e, w, d] = [
      "Thigh",
      "Shin",
      "Foot",
      "Toes",
      "Upper_arm",
      "Forearm",
      "Hand",
      "Middle0",
    ].map((n) => joint(n + side));
    const tip = model.scene
      .getObjectByName("Toes" + side)
      .localToWorld(V(0, 0.05, 0));
    legs.push([h, k, f, t, tip]);
    arms.push([s, e, w, mid(w, d, 1.9)]);
  }
  // Follow the torso gradually while keeping both views registered.
  const center =
    0.19 +
    0.32 * T.MathUtils.smoothstep(0.91 - hip.y, 0, 0.41) -
    0.19 * T.MathUtils.smoothstep(0.44 - hip.y, 0, 0.255);
  camera.position.z = center + 1.49;
  camera.updateMatrixWorld();
  const pose = { hip, neck, head, face, legs, arms };
  return pose;
}

// Roll around the ball of the foot. A level sole meets the floor at both ends.
export function footPose(ankle, ball) {
  const [x, y] = xy(V(ball.x, 0, ball.z));
  const pitch = Math.max(
    0,
    Math.atan2(ankle.y - ball.y, ball.z - ankle.z) - Math.atan2(0.059, 0.158),
  );
  return { x, y, pitch };
}
export function illustrate(ctx, { hip, neck, head, legs, arms }) {
  const { paint } = ctx;
  const [gx, gy] = xy(V(0, 0, 0.43));
  paint(
    `M${gx - 305} ${gy} q305 -32 610 0 q-305 32 -610 0`,
    "#325246",
    null,
    0,
    0.12,
  );
  const [tx, ty] = xy(V(0, 0.009, 1.095));
  paint(`M${tx - 25} ${ty} q25 -10 50 0 q-25 10 -50 0`, "#a36538");
  function line(p, r, width, color) {
    paint(`M${xy(p)} L${xy(r)}`, null, color, width);
  }
  function garment(p, r, w, v, color) {
    const [x, y] = xy(p),
      [u, l] = xy(r),
      len = Math.hypot(u - x, l - y);
    ctx.save();
    ctx.transform(x, y, Math.atan2(l - y, u - x));
    paint(
      `M0 ${-w} Q${-w * 1.6} 0 0 ${w} C${len * 0.3} ${w} ${len * 0.7} ${v * 0.9} ${len} ${v} Q${len + 6} 0 ${len} ${-v} Q${len * 0.4} ${-w * 1.12} 0 ${-w} Z`,
      color,
      "#35473f",
      2,
    );
    paint(
      `M0 ${w} L${len} ${v} L${len} ${v * 0.65}Z`,
      "#253631",
      null,
      0,
      0.13,
    );
    ctx.restore();
  }
  function arm([s, e, w, d], color) {
    line(w, d, 18, skin);
    line(mid(w, d, 0.18), mid(w, d, 0.53), 24, skin);
    garment(s, e, 34, 29, color);
    garment(e, w, 29, 21, color);
    garment(mid(e, w, 0.95), w, 21, 21, dark);
  }
  arm(arms[0], dark);
  function leg([h, k, f, t, end], i) {
    // The mesh rig uses interior pivots. Offset the drawn contours by their radii.
    k = k.clone();
    k.y = Math.max(0.1, k.y);
    end = end.clone();
    end.y = Math.max(0.032, end.y);
    const color = i ? cream : "#b4a78d",
      foot = i ? skin : "#91583f";
    const { x, y, pitch } = footPose(f, t);
    const seated = T.MathUtils.smoothstep(0.44 - hip.y, 0, 0.255);
    ctx.save();
    ctx.transform(x, y, 0);
    paint(
      "M-87 0 Q-40 -5 28 0 Q-40 8 -87 0",
      "#243c32",
      null,
      0,
      0.22 * (1 - seated),
    );
    ctx.transform(0, 0, pitch);
    paint(
      "M-78 -46 L-45 -46 Q-50 -27 -32 -22 L1 -14 Q11 -9 3 0 L-13 0 Q-36 -4 -51 0 L-74 0 Q-86 0 -82 -15 Z",
      foot,
      null,
      0,
      1 - seated,
    );
    ctx.restore();
    ctx.save();
    ctx.transform(x, y, 0);
    paint(
      "M-7 -14 Q8 -15 22 -11 Q31 -10 28 -3 Q27 0 21 0 L-7 0 Z",
      foot,
      null,
      0,
      1 - seated,
    );
    ctx.restore();
    if (seated) {
      paint(
        `M${xy(f)} L${xy(V(t.x, Math.max(0.032, t.y), t.z))} L${xy(end)}`,
        null,
        foot,
        25,
        seated,
      );
    }
    garment(k, mid(k, f, 0.94), 39, 28, color);
    garment(k, mid(k, h, 0.89), 39, 43, color);
  }
  leg(legs[0], 0);
  line(neck, head, 54, skin);
  const sitting = hip.y < 0.4;
  if (!sitting) leg(legs[1], 1);
  garment(mid(neck, hip, 0.08), mid(neck, hip, 1.16), 52, 66, sage);
  if (sitting) leg(legs[1], 1);
  const [x, y] = xy(head),
    [u, v] = xy(neck);
  ctx.save();
  ctx.transform(x, y, Math.atan2(x - u, v - y));
  paint(
    "M-38 0 Q-40 -55 0 -54 Q43 -54 42 -9 L51 5 L42 9 Q42 58 13 51 Q-39 42 -38 0",
    skin,
  );
  paint(
    "M-38 26 Q-64 -42 -17 -56 Q22 -71 44 -34 Q28 -18 1 -21 L-12 7 Q-30 -6 -26 16 Z",
    ink,
  );
  paint("M-12 12 Q-34 10 -24 -5 Q-10 -10 -12 12", skin);
  paint("M20 0 Q26 5 32 0 M26 28 L38 27", null, ink, 3);
  ctx.restore();
  arm(arms[1], sage);
}
