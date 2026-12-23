import * as T from "three";
const V = (...a) => new T.Vector3(...a);
const camera = new T.OrthographicCamera(-1, 1, 1, -1, 0.01, 20);
// A fixed camera keeps the feet and turbah stationary through weight shifts.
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
// Sweep the forearms forward instead of interpolating through the face.
// Angles are measured forward from the hanging arm in the side view.
function raiseHands(s, e, w, fingers, amount, cup) {
  const side = Math.sign(s.x);
  function swing(start, end, lateral, angle) {
    const delta = end.clone().sub(start);
    const x = T.MathUtils.lerp(delta.x, side * lateral, amount);
    const radius = Math.sqrt(delta.lengthSq() - x * x);
    const a = T.MathUtils.lerp(
      Math.atan2(delta.z, -delta.y),
      T.MathUtils.degToRad(angle),
      amount,
    );
    return V(x, -radius * Math.cos(a), radius * Math.sin(a));
  }
  const upper = swing(s, e, cup ? -0.065 : -0.035, cup ? 69 : 78);
  const fore = swing(e, w, cup ? -0.094 : -0.05, cup ? 168 : 234);
  // Turn the palms up early so the wrists don't droop during the lift.
  const hand = swing(w, fingers, 0, cup ? 100 + 95 * (1 - amount) : 209);
  if (!cup) s.y += 0.05 * amount;
  e.copy(s).add(upper);
  w.copy(e).add(fore);
  fingers.copy(w).add(hand);
}

export function poseAt(model, mixer, frame) {
  const joint = (name) =>
    model.scene.getObjectByName(name).getWorldPosition(V());
  const smooth = T.MathUtils.smoothstep;
  const cup = frame >= 552;
  const lift = smooth(24 - Math.abs(frame - (cup ? 576 : 528)), 0, 24);
  // Hinge and reach while the feet are still planted. Let the knees
  // follow, blending back into the rig before the palms take weight.
  const descent = frame > 144 && frame < 182;
  const delay =
    Math.min(8, Math.max(0, frame - 144)) * (1 - smooth(frame, 152, 177));
  const fall = smooth(frame, 165, 182) * (1 - smooth(frame, 185, 206));
  mixer.setTime(frame >= 504 ? 0 : (frame - delay + 3 * fall) / 24);
  model.scene.updateMatrixWorld();
  const hip = joint("Torso"),
    neck = joint("Head"),
    face = model.scene
      .getObjectByName("Head")
      .getWorldQuaternion(new T.Quaternion());
  const bow = frame < 144 ? smooth(neck.z - hip.z, 0.32, 0.535) : 0;
  // Keep the torso moving through the squat instead of pausing at the
  // intermediate leg key. Match the rig again at hand contact.
  const pitch = descent
    ? T.MathUtils.degToRad(91 * smooth(frame, 144, 182)) -
      Math.atan2(neck.z - hip.z, neck.y - hip.y)
    : T.MathUtils.degToRad(7 * bow);
  const tilt = new T.Quaternion().setFromAxisAngle(V(1, 0, 0), pitch);
  const level = (point) => point.sub(hip).applyQuaternion(tilt).add(hip);
  level(neck);
  face.premultiply(tilt);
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
    const fingers = mid(w, d, 1.9);
    // Turn the hands inward against the thighs at rest.
    const rest = 1 - smooth(neck.z - hip.z, 0.03, 0.23);
    fingers.z = T.MathUtils.lerp(
      fingers.z,
      w.z,
      rest * smooth(hip.y, 0.8, 0.96),
    );
    if (descent) {
      const shift = level(s.clone()).sub(s);
      for (const point of [s, e, w, fingers]) point.add(shift);
    }
    if (bow) {
      const upper = e.clone().sub(s),
        fore = w.clone().sub(e);
      level(s);
      const direction = k
        .clone()
        .add(V(0, 0.035, 0.02))
        .sub(s)
        .normalize();
      // Interpolate directions so the arms straighten without shortening.
      const straighten = (segment) => {
        const length = segment.length();
        return segment.normalize().lerp(direction, bow).setLength(length);
      };
      fingers.sub(w).lerp(V(0, -0.145, 0.045), bow);
      e.copy(s).add(straighten(upper));
      w.copy(e).add(straighten(fore));
      fingers.add(w);
    }
    if (lift) raiseHands(s, e, w, fingers, lift, cup);
    // Reach before contact and keep the palms planted until the torso lifts.
    if (frame < 401 && w.y < 0.22) {
      const reach =
        (0.79 - w.z) * (1 - T.MathUtils.smoothstep(w.y, 0.045, 0.22));
      const upper = s.distanceTo(e),
        lower = e.distanceTo(w);
      w.z += reach;
      fingers.z += reach;
      // Solve the elbow in its original bend plane, preserving bone lengths.
      const direction = w.clone().sub(s);
      // A forward lean can put the floor target beyond full extension.
      // Stop at arm length until the shoulder catches up.
      direction.clampLength(0, upper + lower);
      fingers.sub(w);
      w.copy(s).add(direction);
      fingers.add(w);
      const distance = direction.length();
      direction.normalize();
      const bend = e.clone().sub(s).projectOnPlane(direction).normalize();
      const along = (upper ** 2 - lower ** 2 + distance ** 2) / (2 * distance);
      e.copy(s)
        .addScaledVector(direction, along)
        .addScaledVector(bend, Math.sqrt(Math.max(0, upper ** 2 - along ** 2)));
    }
    // Keep knees down between prostrations and until the hands take weight.
    if (frame >= 206 && frame <= 440)
      k.y = Math.min(k.y, 0.1 + 0.07 * T.MathUtils.smoothstep(frame, 435, 440));
    legs.push([h, k, f, t, tip]);
    const flat = 1 - smooth(w.y, 0.045, 0.22);
    fingers.y = T.MathUtils.lerp(fingers.y, w.y, flat);
    arms.push([s, e, w, fingers]);
  }
  const [x, y] = xy(head),
    [u, v] = xy(neck);
  // The head center sits in front of the neck even with a level gaze.
  const upright = T.MathUtils.smoothstep(v - y, 40, 60);
  const gaze = T.MathUtils.lerp(
    Math.atan2(x - u, v - y) - upright * Math.atan2(0.015, 0.154),
    Math.PI / 2,
    bow,
  );
  // Roll the face toward the floor as the neck settles in either sujūd.
  // The nose rests one tablet height below the forehead.
  const contact = 1 - smooth(head.y, 0.146, 0.34);
  const headAngle = T.MathUtils.lerp(gaze, T.MathUtils.degToRad(82), contact);
  const headCenter = [x, y + 11 * contact];
  return {
    hip,
    neck,
    head,
    headCenter,
    headAngle,
    contact,
    face,
    legs,
    arms,
    lift,
    cup,
  };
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
export const turbah = xy(V(0, 0.009, 1.122));

export function illustrate(
  ctx,
  { hip, neck, head, headCenter, headAngle, contact, legs, arms, lift, cup },
) {
  const { paint } = ctx;
  const green = "#104b35",
    seam = "#fff9eb";
  const [tx, ty] = turbah;
  paint(`M${tx - 25} ${ty} q25 -10 50 0 q-25 10 -50 0`, "#a36538");
  function line(p, r, width, color) {
    paint(`M${xy(p)} L${xy(r)}`, null, color, width);
  }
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
  // Taper both halves into one rounded joint. Only the near limb needs
  // a fine separation line where it crosses another part of the silhouette.
  function cloth(a, b, c, r, m, n, near) {
    function panel(start, end, w, h, cuff, color) {
      along(start, end, (L) => {
        const tip = cuff ? 3 : h * 1.33;
        paint(
          `M${-w} 0 C${-w} ${-1.33 * w} ${w} ${-1.33 * w} ${w} 0
           Q${w} ${L * 0.35} ${h} ${L}
           C${h} ${L + tip} ${-h} ${L + tip} ${-h} ${L}
           Q${-w} ${L * 0.35} ${-w} 0Z`,
          color,
        );
      });
    }
    for (const pad of near ? [2, 0] : [0]) {
      const color = pad ? seam : green;
      panel(a, b, r + pad, m + pad, false, color);
      panel(b, c, m + pad, n + pad, true, color);
    }
    along(b, c, (L) => paint(`M${-n} ${L}q${n} 4 ${2 * n} 0`, null, seam, 2));
  }
  function arm([s, e, w, d], near) {
    line(mid(e, w, 0.82), w, 19, green);
    const flat = 1 - T.MathUtils.smoothstep(w.y, 0.045, 0.16);
    along(w, d, (L) => {
      // Local +x points up for a horizontal palm. Keep the underside
      // flat on the floor, and curl the fingertips up for qunūt.
      const seated = 1 - T.MathUtils.smoothstep(hip.y, 0.2, 0.42);
      const curl = cup ? lift : 0;
      const width = 15 - 5 * Math.max(flat, seated, lift);
      const base = width + 5 * flat;
      const tip = 15 * curl;
      const thumb = 1 - Math.max(flat, seated);
      paint(
        `M${-10 + 12 * flat} ${-8 - 10 * flat} Q${-base} ${4 - 13 * flat} ${-base} ${L * 0.32}
         Q${-base} ${L * 0.8} ${tip - base + 2 * thumb} ${L - 5}
         C${tip - base + 2 * thumb} ${L + 2} ${tip + width - 2 - 18 * flat} ${L + 2} ${tip + width - 2 - 15 * flat} ${L - 4}
         Q${width - 4 - 10 * flat} ${L * 0.65} ${width - 9 * flat} ${L * 0.48}
         Q${width + 8 * thumb - 7 * flat} ${L * (0.6 + 0.13 * lift)} ${width + 5 * thumb - 5 * flat} ${L * (0.36 + 0.13 * lift)} L10 -7 L${10 + 10 * flat} ${-7 - 4 * flat}Z`,
        green,
        near ? seam : null,
        1.8,
      );
      if (near) {
        for (const offset of [-0.35, 0.3])
          paint(
            `M${tip + offset * width} ${L - 1} Q${offset * width} ${L * 0.8} ${offset * width} ${L * 0.63}`,
            null,
            seam,
            1.2,
            1 - flat,
          );
      }
    });
    cloth(s, e, mid(e, w, 0.96 - 0.08 * flat), 29, 22, 17, near);
  }
  arm(arms[0], false);
  function leg([h, k, f, t, end], i) {
    // The mesh rig uses interior pivots. Offset the drawn contours by their radii.
    k = k.clone();
    k.y = Math.max(0.1, k.y);
    end = end.clone();
    end.y = Math.max(0.032, end.y);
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
    line(mid(k, f, 0.76), f, 29, green);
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
      green,
      i ? seam : null,
      1.8,
    );
    cloth(h, k, mid(k, f, 0.94), 46, 38, 29, i);
  }
  leg(legs[0], 0);
  leg(legs[1], 1);
  line(neck, head, 46, green);
  along(neck, hip, (L) => {
    const hem = L + 8;
    paint(
      `M-26 -5 C-68 6 -58 75 -54 122 Q-51 ${L - 20} -50 ${hem - 10} Q-49 ${hem} -42 ${hem}
       Q0 ${hem + 10} 42 ${hem} Q50 ${hem} 50 ${hem - 10} Q50 ${L - 20} 55 122 C63 65 65 13 25 -5Z`,
      green,
    );
    paint(
      `M-42 ${hem} Q0 ${hem + 10} 42 ${hem} M-27 -5 Q0 9 26 -5`,
      null,
      seam,
      2,
    );
  });
  ctx.save();
  ctx.transform(...headCenter, headAngle);
  paint(
    "M-31 24 C-55 -16 -32 -53 3 -50 Q28 -52 39 -34 Q45 -28 42 -21 L38 -18 L37 -5 L46 10 Q48 14 39 15 L36 32 Q36 43 26 44 Q0 44 -31 24Z",
    green,
  );
  // Separate the chin from the far fingertips in profile.
  if (contact)
    paint("M39 15 L36 32 Q36 43 26 44 Q18 44 10 42", null, seam, 2, contact);
  ctx.restore();
  arm(arms[1], true);
}
