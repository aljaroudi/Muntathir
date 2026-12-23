// node export-illustration.mjs — one vector page per 24 fps lesson frame.
import { readFileSync, createWriteStream } from "node:fs";
import assert from "node:assert/strict";
import PDFDocument from "pdfkit";
import { GLTFLoader } from "three/addons/loaders/GLTFLoader.js";
import { AnimationMixer, LoopOnce } from "three";
import {
  poseAt,
  illustrate,
  footPose,
  xy,
  V,
  turbah,
} from "./illustration.mjs";

const file = readFileSync(new URL("prayer.glb", import.meta.url));
// Keep the skeleton and timeline, skip textures and geometry in Node.
const json = JSON.parse(file.toString("utf8", 20, 20 + file.readUInt32LE(12)));
for (const node of json.nodes) delete node.mesh;
json.buffers[0].uri =
  "data:application/octet-stream;base64," +
  file.subarray(28 + file.readUInt32LE(12)).toString("base64");
globalThis.ProgressEvent ??= class {};
const model = await new GLTFLoader().parseAsync(JSON.stringify(json), "");
const mixer = new AnimationMixer(model.scene);
const action = mixer.clipAction(model.animations[0]).setLoop(LoopOnce, 1);
action.clampWhenFinished = true;
action.play();
const doc = new PDFDocument({
  autoFirstPage: false,
  info: { CreationDate: new Date(0) },
});
const ctx = {
  save: () => doc.save(),
  restore: () => doc.restore(),
  transform: (x, y, r) => doc.translate(x, y).rotate((r * 180) / Math.PI),
  paint(path, fill, stroke, width, opacity = 1) {
    doc.opacity(opacity).path(path);
    if (stroke) doc.lineWidth(width).lineCap("round").lineJoin("round");
    if (fill && stroke) doc.fillAndStroke(fill, stroke);
    else if (fill) doc.fill(fill);
    else doc.stroke(stroke);
  },
};
for (let frame = 0; frame <= 600; frame++) {
  const pose = poseAt(model, mixer, frame);
  if (frame <= 144 || frame >= 480)
    for (const [, , f, t] of pose.legs) {
      const { pitch } = footPose(f, t);
      assert(Math.abs(t.z - 0.158) < 0.001, `Foot slid at frame ${frame}`);
      assert(pitch < 0.01, `Heel lifted at frame ${frame}: ${pitch}`);
    }
  if (frame === 152) {
    assert(
      pose.neck.z > 0.08 && pose.arms.every(([, , w]) => w.z > 0.12),
      "Lean and reach before bending the knees",
    );
    assert(
      pose.legs.every(
        ([, k]) => Math.abs(k.y - 0.5) < 0.002 && Math.abs(k.z) < 0.01,
      ),
      "Keep legs still during the initial reach",
    );
  }
  if (frame === 65) {
    assert(Math.abs(pose.headAngle - Math.PI / 2) < 0.05, "Look down in rukūʿ");
    assert(Math.abs(pose.neck.y - pose.hip.y) < 0.005, "Level back in rukūʿ");
  }
  if (frame === 271 || frame === 401)
    assert(Math.abs(pose.headAngle) < 0.06, "Sit with head upright");
  for (const [shoulder, elbow, wrist, fingers] of pose.arms) {
    assert(
      Math.abs(shoulder.distanceTo(elbow) - 0.296) < 0.002 &&
        Math.abs(elbow.distanceTo(wrist) - 0.254) < 0.002,
      `Arm length changed at frame ${frame}`,
    );
    if (frame === 65)
      assert(shoulder.distanceTo(wrist) > 0.548, "Straight arms in rukūʿ");
    if (frame === 181)
      assert(
        wrist.y < 0.045 && pose.legs.every(([, k]) => k.y > 0.15),
        "Hands land before knees",
      );
    if ((frame >= 181 && frame <= 206) || frame === 336) {
      assert(Math.abs(wrist.z - 0.79) < 0.001, `Palm slid at frame ${frame}`);
      assert(Math.abs(wrist.y - fingers.y) < 0.001, "Flat hands in sujūd");
    }
    if (frame === 528)
      assert(
        elbow.y < shoulder.y &&
          Math.abs(fingers.z - pose.head.z) < 0.04 &&
          wrist.y < pose.head.y &&
          fingers.y > pose.head.y + 0.05 &&
          Math.abs(wrist.x) < 0.12,
        "Raise hands beside the ears",
      );
    if (frame === 576)
      assert(
        Math.abs(wrist.x) < 0.05 &&
          fingers.y > wrist.y &&
          fingers.y > pose.neck.y + 0.1,
        "Cup hands together at face height",
      );
  }
  if ((frame >= 206 && frame <= 230) || (frame >= 336 && frame <= 360)) {
    const [x, y] = pose.headCenter;
    const [tx, ty] = turbah;
    // Forehead point on the silhouette in head-local coordinates.
    const c = Math.cos(pose.headAngle),
      s = Math.sin(pose.headAngle);
    assert(Math.abs(x + 43 * c + 24 * s - tx) < 12);
    assert(
      Math.abs(y + 43 * s - 24 * c - (ty - 5)) < 3,
      "Forehead must meet the turbah",
    );
    const floor = xy(V(0, 0, 1.03))[1];
    assert(
      Math.abs(y + 46.4 * s + 11 * c - floor) < 1,
      "Nose must touch the floor",
    );
  }
  doc.addPage({ size: [800, 800] });
  illustrate(ctx, pose);
}
doc.pipe(
  createWriteStream(
    new URL(
      "../../apple/Muntathir/Features/PrayerPostures.pdf",
      import.meta.url,
    ),
  ),
);
doc.end();
