import * as T from "three";
const V = (...a) => new T.Vector3(...a);
const camera = new T.OrthographicCamera(-1, 1, 1, -1, 0.01, 20);
camera.position.set(-6, 1.28, 1.85);
camera.lookAt(0, 0.88, 0.36);
camera.updateMatrixWorld();
const skin = "#e6a16b",
  ink = "#39261f",
  sage = "#aca878",
  dark = "#77754f",
  cream = "#f9e4bd";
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
  ctx.save();
  ctx.transform(Math.min(421, gx), gy - 5, 0);
  paint("M-326 -23H364L332 24H-356Z", "#d6ae80", "#95673f", 1.8);
  paint("M-312 -18H353L328 18H-337Z", "#f6dcb3", "#fff0d6", 2);
  paint("M-304 -15H343L323 15H-326Z", null, "#aa7951", 1.8);
  for (let i = 0; i < 9; i++)
    paint(
      `M${-326 - i * 3.6} ${i * 5.4 - 21}l-11 0m701 0h10`,
      null,
      "#b98d64",
      2,
    );
  ctx.restore();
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
  const outline = "#513c2a";
  // Local y follows the bone. Draw both outlines before either fill so
  // the fabric continues across a bent elbow or knee.
  function along(a, b, draw) {
    const [x, y] = xy(a),
      [u, v] = xy(b);
    ctx.save();
    ctx.transform(x, y, Math.atan2(x - u, v - y));
    draw(Math.hypot(x - u, y - v));
    ctx.restore();
  }
  function cloth(a, b, c, r, m, n, color, shade, sleeve) {
    for (const border of [true, false]) {
      const fill = border ? outline : color;
      function panel(start, end, p, q, last) {
        const w = p + (border ? 2 : 0),
          h = q + (border ? 2 : 0);
        along(start, end, (L) => {
          const tip = last ? 5 : h * 1.29;
          paint(
            `M${-w} 0 C${-w} ${-1.28 * w} ${w} ${-1.28 * w} ${w} 0 Q${w + 3} ${L * 0.34} ${h} ${L} C${h} ${L + tip} ${-h} ${L + tip} ${-h} ${L} Q${-w + 2} ${L * 0.4} ${-w} 0`,
            fill,
          );
          if (border) return;
          paint(
            `M${-w + 1} 0Q${-w + 3} ${L * 0.4} ${-h} ${L}l${h * 0.53} 0Q${-w * 0.33} ${L * 0.44} ${-w + 1} 0`,
            shade,
          );
          paint(
            `M${w * 0.48} -5 Q${w} 5 ${q * 0.67} ${L * 0.8} Q${w * 0.66} ${L * 0.36} ${w * 0.48} -5`,
            "#fff4d9",
            null,
            0,
            0.42,
          );
          if (last) {
            paint(
              `M${-h} ${L - 12}q${h} 8 ${2 * h} 0M${-h} ${L - 16}q${h} 8 ${2 * h} 0`,
              null,
              shade,
              1.6,
            );
            paint(
              `M${-w + 2} 1q${w} 14 ${w * 1.56} 2q${-w * 0.66} 18 ${-w * 1.56} -2m3 16q${w * 0.62} 9 ${w} 5q${-w * 0.75} 11 ${-w} -5`,
              shade,
            );
          }
        });
      }
      panel(b, c, m, n, true);
      panel(a, b, r, m, false);
    }
    along(b, c, (L) => {
      paint(
        `M${-m * 0.8} -6 q${m} -6 ${m * 1.54} 10q${-m} -7 ${-m * 1.54} -10`,
        shade,
      );
      if (sleeve) paint(`M${-n} ${L - 6}q${n} 6 ${2 * n} 0`, null, shade, 2);
    });
  }
  function arm([s, e, w, d], color) {
    // Extend the wrist inside the cuff even when the palm bends back.
    line(mid(e, w, 0.82), w, 22, skin);
    along(w, d, (L) => {
      paint(
        `M-11 -9 Q-15 11 -11 ${L * 0.58} L-8 ${L * 0.91} Q-6 ${L + 2} -2 ${L - 2} Q1 ${L + 5} 5 ${L} Q11 ${L + 2} 11 ${L - 8} L13 ${L * 0.51} Q19 ${L * 0.65} 20 ${L * 0.52} L12 9 L11 -8Z`,
        skin,
        outline,
        1.8,
      );
      paint(`M-10 5L-7 ${L * 0.85} Q-6 ${L * 0.56} -1 9Z`, "#c77948");
      paint(
        `M-2 ${L - 2}l-2 ${-L * 0.37}M5 ${L}l-1 ${-L * 0.42} M13 ${L * 0.51}l-2 -8`,
        null,
        "#844327",
        1.4,
      );
    });
    cloth(
      s,
      e,
      mid(e, w, 0.96),
      34,
      26,
      21,
      color,
      color === sage ? dark : "#545439",
      true,
    );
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
    // Anchor the ankle to the shin, including while the toes roll underneath.
    // Blending independent standing and sitting feet left ghost limbs mid-pose.
    const [ax, ay] = xy(f),
      [ballX, ballY] = xy(t),
      [ex, ey] = xy(end);
    const floor = footPose(f, t).y;
    // When the toes turn under, project the foreshortened instep onto the mat.
    const tucked = T.MathUtils.smoothstep(ax - ballX, 4, 30);
    const bx = ballX - 33 * tucked,
      by = T.MathUtils.lerp(ballY, floor - 10, tucked);
    const toeY = T.MathUtils.lerp(Math.min(floor - 8, ey), floor - 8, tucked);
    const toeX = ex + 7 - 55 * tucked;
    line(mid(k, f, 0.76), f, 33, foot);
    // Keep the heel pad perpendicular to the ankle-to-ball axis.
    const angle = Math.atan2(by - ay, bx - ax);
    const heelX = ax - 20 * Math.sin(angle),
      heelY = T.MathUtils.lerp(
        Math.min(floor, ay + 32 * Math.cos(angle)),
        floor - 2,
        tucked,
      );
    const instepX = ax + 16 * Math.sin(angle),
      instepY = ay - 16 * Math.cos(angle);
    const outerX = bx - 15 * Math.sin(angle) + 30 * tucked;
    paint(
      `M${ax - 16} ${ay - 8}
      Q${heelX - 7} ${heelY} ${heelX} ${heelY}
      Q${outerX - 18 + 20 * tucked} ${Math.min(floor, by + 11)} ${outerX} ${Math.min(floor, by + 9)}
      L${toeX} ${toeY + 8}q${10 - 20 * tucked} -5 0 -14
      Q${bx} ${by - 5 - 6 * tucked} ${bx + 5} ${by - 9 - 8 * tucked}
      Q${instepX + 21 - 73 * tucked} ${instepY + 16 - 29 * tucked} ${instepX} ${instepY}Z`,
      foot,
      outline,
      1.8,
    );
    paint(
      `M${toeX - 4 + 13 * tucked} ${toeY - 5} q${-8 + 16 * tucked} 1 ${-6 + 12 * tucked} 7`,
      null,
      "#a05e38",
      1.4,
    );
    cloth(
      h,
      k,
      mid(k, f, 0.92),
      47,
      38,
      31,
      color,
      i ? "#dfbb8d" : "#a08261",
      false,
    );
  }
  leg(legs[0], 0);
  line(neck, head, 53, "#ba7147");
  leg(legs[1], 1);
  along(neck, hip, (L) => {
    const bend = T.MathUtils.smoothstep(0.91 - hip.y, 0, 0.33);
    const hem = L + 63 - 4 * bend;
    const drop = 31 * bend;
    paint(
      `M-32 -6C-81 4 -64 95 -66 147C-68 ${L} -64 ${hem} ${-69 + drop} ${hem}Q-14 ${hem + 15} 69 ${hem - 1 - drop}Q56 ${L - 17} 66 125C77 42 64 9 30 -6Z`,
      sage,
      outline,
      2,
    );
    paint(
      `M-51 17Q-58 87 -48 146C-57 ${L} -59 ${hem - 4} ${-64 + drop} ${hem - 3}L${-34 + drop} ${hem + 2}Q-14 213 -22 104Z`,
      dark,
    );
    paint(
      `M-45 163Q-17 193 40 163Q2 199 -45 163M-42 147Q-28 150 28 121Q-10 158 -42 147M-24 203Q38 186 57 153Q51 196 -24 203`,
      "#89885d",
    );
    paint(
      `M${-67 + drop} ${hem - 9}Q0 ${hem + 4} 66 ${hem - 10 - drop}M${-37 + drop} ${hem + 4}l-6 -36`,
      null,
      dark,
      2,
    );
    paint("M-34 -12 Q-3 -1 31 -11L38 7Q8 22 -38 6Z", "#999765", outline, 2);
    paint("M32 8Q51 51 40 86", null, dark, 2);
  });
  const [x, y] = xy(head),
    [u, v] = xy(neck);
  ctx.save();
  ctx.transform(x, y, Math.atan2(x - u, v - y) + 0.09);
  paint(
    "M-36 13C-46 -54 34 -61 39 -12L38 -3Q39 4 46 12Q48 15 39 17L36 33Q36 43 27 45Q-4 48 -36 13Z",
    skin,
    outline,
    1.8,
  );
  paint(
    "M-10 7Q0 25 15 24Q21 15 39 18L38 22Q22 19 23 28Q28 34 37 30Q39 49 25 49Q0 46 -15 22Z",
    "#503326",
  );
  paint(
    "M-32 25C-56 5 -50 -47 -19 -49Q1 -61 28 -48Q45 -42 43 -23Q23 -15 6 -28Q4 -12 -9 0L-16 10Z",
    ink,
    "#322018",
    2,
  );
  paint(
    "M-41 -14Q-37 -44 -13 -40Q9 -54 28 -36Q12 -42 0 -34Q-28 -40 -41 -14",
    "#604331",
  );
  paint("M-8 6Q-13 -7 -24 1Q-32 14 -16 22Q-10 24 -8 19", skin, outline, 1.7);
  paint("M-21 11Q-21 3 -15 9L-18 14M27 24Q32 26 37 24", null, "#924a30", 1.9);
  paint("M12 -6Q21 -12 32 -8M15 1Q23 7 31 1", null, ink, 2.6);
  ctx.restore();
  arm(arms[1], sage);
}
