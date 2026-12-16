// node export-wudhu.mjs — four two-second vector demonstrations at 24 fps.
import { createWriteStream } from "node:fs";
import PDFDocument from "pdfkit";

const d = new PDFDocument({
  autoFirstPage: false,
  info: { CreationDate: new Date(0) },
});
d.pipe(
  createWriteStream(
    new URL("../../apple/Muntathir/Features/Wudhu.pdf", import.meta.url),
  ),
);
const skin = "#e6a16b",
  edge = "#683820",
  hair = "#39261f",
  green = "#aca878";
function shape(path, fill = skin, stroke = edge, width = 2) {
  d.path(path).lineWidth(width);
  if (fill && stroke) d.fillAndStroke(fill, stroke);
  else if (fill) d.fill(fill);
  else d.stroke(stroke);
}
const line = (path, color = edge, width = 2) => shape(path, null, color, width);
function arrow(x, y, length, angle = 0) {
  d.save().translate(x, y).rotate(angle);
  const path = `M0 0V${length}m-15 -16l15 16 15 -16`;
  line(path, "white", 13);
  line(path, "#126984", 7);
  d.restore();
}
// One silhouette from the sleeve through the fingertips. The arm being
// washed includes the bend and taper from the elbow to the wrist.
function hand(x, y, angle, scale, side = 1, pose) {
  const open = pose === "open",
    raised = pose === "raised",
    extended = pose === "extended";
  d.save()
    .translate(x, y)
    .rotate(angle)
    .scale(scale * side, scale);
  const forearm = raised
    ? "M-340 -340L-235 -395C-97 -240 3 -74 28 -13"
    : extended
      ? "M-54 -510L55 -510L53 -261C66 -183 27 -86 28 -13"
      : "M-65 -820L68 -820C64 -470 30 -147 28 -13";
  const outside = raised
    ? "C-74 -66 -252 -193 -340 -340Z"
    : extended
      ? "C-29 -65 -60 -178 -55 -239L-54 -510Z"
      : "C-33 -158 -63 -496 -65 -820Z";
  shape(
    forearm +
      (open
        ? "C29 5 37 18 42 35L65 68C72 78 62 85 54 78L34 60L38 123C40 136 24 139 21 127L15 73L13 138C11 150 -3 150 -5 138L-6 73L-12 129C-14 141 -29 139 -29 127L-25 69L-35 111C-38 121 -52 117 -50 105L-43 50C-44 28 -29 7 -29 -13"
        : "C29 5 38 17 42 35L56 72C59 82 52 87 45 80L33 61L31 124C30 137 18 139 15 128L13 138C11 150 -3 150 -5 138L-6 130C-9 141 -21 139 -22 129L-24 111C-27 121 -37 119 -39 107L-43 50C-44 28 -29 7 -29 -13") +
      outside,
  );
  shape(
    (raised
      ? "M-332 -333Q-163 -135 -29 -13"
      : extended
        ? "M-54 -265Q-65 -194 -29 -13"
        : "M-61 -720Q-53 -313 -29 -13") +
      (open
        ? "C-28 12 -43 26 -42 52L-49 105L-34 55Q-19 16 -19 -15Z"
        : "C-28 12 -43 26 -42 52L-38 104L-34 55Q-19 16 -19 -15Z"),
    "#cc794d",
    null,
  );
  shape(
    raised
      ? "M-68 -102Q-10 -8 -24 32Q-17 28 -9 39Q-2 30 8 37L-12 -38Z"
      : "M-15 -109Q-8 -7 -24 32Q-17 28 -9 39Q-2 30 8 37L14 -30Z",
    "#f2b681",
    null,
  );
  if (!open)
    line("M15 128L15 71M-6 130L-6 71M-24 111L-25 68M33 61L31 47", edge, 1.55);
  for (const [a, b, tilt = 0] of open
    ? [
        [-42, 107, 10],
        [-20, 127, 5],
        [4, 137, 1],
        [30, 124, -5],
      ]
    : [
        [-31, 107],
        [-14, 127],
        [4, 137],
        [23, 125],
      ]) {
    d.save().rotate(tilt, { origin: [a, b] });
    d.roundedRect(a - 5, b - 8, 10, 12, 4)
      .lineWidth(0.9)
      .fillAndStroke("#f7c79f", "#b96c46");
    line(`M${a - 4} ${b - 21}q4 1 8 0`, "#b56b46", 1.1);
    d.restore();
  }
  if (extended) {
    shape("M-71 -510H73L66 -316Q0 -302 -65 -315Z", green, "#564b34");
    shape("M-68 -490L-31 -489L-41 -362L36 -378L-53 -335Z", "#898557", null);
    shape(
      "M-69 -343Q0 -330 70 -347L68 -305Q4 -286 -69 -301Z",
      "#c6c18b",
      "#564b34",
    );
    line("M-65 -313Q-3 -301 65 -317", "#948752", 3);
    line("M-19 -254Q-6 -245 14 -252M-11 -242Q-2 -238 7 -242", "#b66643", 2);
  }
  d.restore();
}
// Reveal a translucent film behind the palm, without falling drops.
function sheen(path, highlight, x, y, width, height) {
  d.save().rect(x, y, width, height).clip().path(path).clip();
  d.opacity(0.28);
  shape(path, "#78ddff", null);
  d.opacity(0.54);
  line(path, "#a2ecff", 5);
  d.opacity(0.84);
  line(highlight, "#f2fdff", 3);
  d.restore();
}
function portrait() {
  // Broad shoulders and an open band collar frame the face.
  shape(
    "M-22 620Q-26 490 82 465L205 421L233 380H367L395 421L518 465Q626 490 622 620Z",
    green,
    "#554632",
    3,
  );
  shape(
    "M-10 607Q-10 500 66 478L190 438L153 495L202 474L129 566L144 520L61 610M417 447L515 467Q572 482 595 519Q500 482 465 489L551 532Z",
    "#8b865a",
    null,
  );
  shape(
    "M455 506Q523 540 557 590L519 563L537 590Z M183 550Q230 517 262 526Q229 524 183 550",
    "#d0c895",
    null,
  );
  shape("M234 320L225 430Q300 494 375 430L366 320Z");
  shape("M234 341L230 388Q299 442 369 366L366 330Z", "#b96439", null);
  shape(
    "M205 390Q241 443 316 462L318 600H282V493Q196 466 194 441Z",
    green,
    "#554632",
    3,
  );
  shape(
    "M394 390Q373 440 284 462L282 600H319V493Q385 475 405 441Z",
    "#c1bb89",
    "#554632",
    3,
  );
  line("M203 405Q221 440 278 459M392 406Q360 451 292 469V600", "#817957", 2);
  for (const y of [502, 559])
    d.circle(304, y, 6).fillAndStroke("#e8d5ac", "#6d5c43");
  // Keep the expression quiet and the front hairline unobstructed.
  for (const side of [-1, 1]) {
    d.save().translate(300, 0).scale(side, 1);
    shape("M106 218C149 191 153 239 135 265Q122 284 107 270Z");
    line("M122 231Q139 218 132 240L122 251", "#b86b46", 3);
    d.restore();
  }
  shape(
    "M177 189C177 37 423 37 423 189L416 267Q410 336 344 363Q300 382 256 363Q190 336 184 267Z",
  );
  shape("M181 191L198 145Q190 345 307 367Q197 356 186 264Z", "#d68857", null);
  shape(
    "M188 224Q154 157 173 110Q174 63 225 53C266 16 367 20 400 68Q448 85 413 223L399 196Q402 163 384 135Q327 157 255 124Q225 134 216 129Q197 149 202 191Z",
    hair,
    "#33231b",
    3,
  );
  shape(
    "M184 133Q188 65 251 69Q299 30 365 66Q316 54 293 79Q250 62 222 91Q206 88 184 133",
    "#604331",
    null,
  );
  shape(
    "M255 90Q292 119 371 103Q324 130 255 90M208 117Q228 85 264 92Q225 93 208 117",
    "#765239",
    null,
  );
  for (const side of [-1, 1]) {
    d.save().translate(300, 0).scale(side, 1);
    shape("M22 199Q53 180 90 202Q62 193 32 206Q23 209 22 199", hair, null);
    line("M33 226Q54 239 76 225", hair, 4);
    d.ellipse(68, 252, 22, 9).fill("#e69867");
    d.restore();
  }
  shape(
    "M294 239Q294 258 285 267Q295 278 312 269Q303 270 294 239",
    "#d58553",
    null,
  );
  line("M289 271Q299 277 309 271", "#ae5a38", 2.5);
  shape(
    "M183 208C201 218 179 284 250 304C265 286 284 286 300 289C316 286 335 286 350 304C421 284 399 218 417 208L416 267Q412 327 357 358Q300 395 243 358Q188 327 184 267Z",
    "#503326",
    null,
  );
  shape(
    "M258 314Q300 290 342 314Q330 337 311 331L289 331Q270 337 258 314",
    skin,
    null,
  );
  line("M278 312Q300 318 322 312", "#8a432f", 3);
}
function face(t) {
  portrait();
  sheen(
    "M219 138Q235 138 255 125Q324 155 382 136C410 291 349 360 300 367C231 351 198 259 219 138Z",
    "M230 158Q225 170 226 189M235 151L242 148M374 232Q371 271 355 292M349 301L345 306",
    180,
    120,
    240,
    35 + 233 * t,
  );
  // The right wrist enters from the viewer's left.
  hand(237 - 6 * t, 310 + 214 * t, -151 - 6 * t, 1.6, 1, "open");
  arrow(40, 142, 255);
}
function arm(t) {
  // Both rolled sleeves originate on the same torso.
  shape("M-20 -80H630V289Q587 362 444 349L171 326L-20 291Z", green, "#554632");
  shape(
    "M80 0L176 34L271 305L126 283ZM576 0L527 171L392 239L477 162Z",
    "#898557",
    null,
  );
  shape("M320 -5H350V178H320Z", "#c1bb89", "#554632");
  for (const y of [35, 105])
    d.circle(335, y, 5).fillAndStroke("#e8d5ac", "#6d5c43");
  d.save().translate(290, 383).rotate(-26).scale(1.21);
  hand(0, 0, 0, 1, 1, "extended");
  const distance = -241 + 370 * t;
  sheen(
    "M-41 -251Q0 -265 42 -251C48 -169 15 -96 22 -12L26 63L10 126Q4 136 -3 126L-28 62Q-17 -7 -26 -52Q-52 -193 -41 -251Z",
    "M-30 -238Q-36 -214 -31 -181M-29 -170L-28 -162M15 -92Q9 -57 13 -37",
    -55,
    -260,
    110,
    distance + 260,
  );
  arrow(-92, -253, 397);
  // The left elbow opens as the palm travels toward the fingertips.
  d.save()
    .translate(92, distance - 30 - 92 * t)
    .rotate(75 - 42 * t);
  hand(0, 0, 0, 1, -1);
  shape("M-68 -550H68L61 -231Q0 -210 -61 -231Z", green, "#554632");
  shape(
    "M-64 -255Q0 -237 64 -255L63 -224Q0 -205 -63 -224Z",
    "#c6c18b",
    "#554632",
  );
  d.restore();
  d.restore();
}
function head(t) {
  portrait();
  shape(
    "M182 179Q161 121 233 105Q321 72 414 117L416 175Q366 192 309 169Q237 195 182 179Z",
    hair,
    null,
  );
  shape(
    "M199 150Q235 175 284 137Q259 177 199 150M315 132Q354 158 395 142Q364 173 315 132",
    "#5b4031",
    null,
  );
  sheen(
    "M262 71Q300 55 336 71L332 155Q298 167 265 155Z",
    "M273 76Q287 71 303 72M311 73L316 74",
    250,
    50,
    100,
    40 + 31 * t,
  );
  // Forearm rises diagonally from below the crop, with the palm on the hair.
  hand(150 + 8 * t, 168 + 32 * t, -122 + 3 * t, 1.48, 1, "raised");
  arrow(470, 78, 98);
}
function foot(t) {
  // Medial view. The heel stays fixed while the right palm slides back.
  shape(
    "M339 -20L505 -20L495 297Q492 345 516 394C545 460 503 504 448 493Q358 460 295 476Q194 509 90 488C47 479 48 438 84 433L144 425Q213 403 307 327Q347 305 339 241Z",
  );
  shape(
    "M498 365Q532 487 445 469Q368 440 292 460Q194 493 68 475Q88 503 234 490Q335 459 447 492Q553 505 498 365",
    "#ce7e50",
    null,
  );
  shape("M310 -30H533L525 220Q428 246 319 220Z", "#f9e4bd", "#856344", 3);
  shape("M461 0H530L522 217L355 225L491 198L433 174L496 184Z", "#e4bc89", null);
  line(
    "M319 200Q421 224 526 200M381 326Q408 368 429 325M138 433Q156 446 146 459",
    "#ac633c",
    3,
  );
  shape("M62 449Q69 433 106 435L110 449Q95 457 62 449", "#fac292", "#a65e39");
  sheen(
    "M78 435L144 426Q213 404 307 328Q324 319 334 298Q333 329 319 339Q201 437 145 440L78 444Z",
    "M93 438L138 432M161 426Q206 411 251 376M263 367L273 359",
    60,
    280,
    40 + 242 * t,
    185,
  );
  arrow(86, 558, 265, -90);
  // Fingertips stay pointed toward the toes as the wrist draws back.
  d.save()
    .translate(237 + 126 * t, 395 - 89 * t + 15 * Math.sin(Math.PI * t))
    .rotate(-13 - 21 * t);
  shape(
    "M64 -520H169L47 -55Q38 -12 7 -5L-113 1L-196 -2Q-220 -3 -211 -16L-198 -20Q-202 -32 -181 -35L-167 -36Q-168 -47 -146 -50L-38 -74Q-14 -80 -9 -107Z",
  );
  shape(
    "M148 -480L40 -52Q33 -16 6 -10L-114 -3L-53 -21L18 -32Z",
    "#ce7e50",
    null,
  );
  line("M-198 -20L-106 -26M-167 -36L-102 -43", "#a75a3c", 2);
  shape(
    "M-8 -17Q-40 8 -95 11L-147 10Q-166 2 -150 -10L-99 -24Q-71 -46 -55 -44",
    skin,
    edge,
  );
  shape("M-150 -6L-131 -10L-126 2L-148 4Z", "#fac292", "#a65e39", 1);
  d.restore();
}
for (const scene of [face, arm, head, foot]) {
  for (let frame = 0; frame <= 48; frame++) {
    d.addPage({ size: [600, 600] })
      .lineJoin("round")
      .lineCap("round");
    scene((1 - Math.cos((Math.PI * frame) / 48)) / 2);
  }
}
d.end();
