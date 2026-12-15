// node export-illustration.mjs — one vector page per 24 fps lesson frame.
import { readFileSync, createWriteStream } from "node:fs";
import assert from "node:assert/strict";
import PDFDocument from "pdfkit";
import { GLTFLoader } from "three/addons/loaders/GLTFLoader.js";
import { AnimationMixer, LoopOnce } from "three";
import { poseAt, illustrate, footPose } from "./illustration.mjs";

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
doc.pipe(
  createWriteStream(
    new URL(
      "../../apple/Muntathir/Features/PrayerPostures.pdf",
      import.meta.url,
    ),
  ),
);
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
  doc.addPage({ size: [800, 800] });
  illustrate(ctx, pose);
}
doc.end();
