// The palette, and a scene from the game to judge it by.

import { $, element, studio } from "./studio.js";

const WATERS = { clear: "lakes and the sea", murky: "the fen", icy: "Rimefell" };
const PLACES = ["at the shore", "further out", "deep"];

function toHSL(hex) {
  const [r, g, b] = [0, 2, 4].map((i) => Number.parseInt(hex.slice(i, i + 2), 16) / 255);
  const max = Math.max(r, g, b), min = Math.min(r, g, b), d = max - min, l = (max + min) / 2;
  if (!d) return [0, 0, l];
  const h = max === r ? ((g - b) / d + 6) % 6 : max === g ? (b - r) / d + 2 : (r - g) / d + 4;
  return [h * 60, d / (1 - Math.abs(2 * l - 1)), l];
}
function toHex([h, s, l]) {
  const a = s * Math.min(l, 1 - l);
  return [0, 8, 4].map((n) => {
    const k = (n + h / 30) % 12;
    return Math.round(255 * (l - a * Math.max(-1, Math.min(k - 3, 9 - k, 1)))).toString(16).padStart(2, "0");
  }).join("").toUpperCase();
}

export function startColors() {
  const limit = (v) => Math.max(0, Math.min(1, v));
  const swatches = new Map();
  for (const [key, hex] of studio.base.colors) {
    const [, water, depth] = /^([a-z]{2,})(\d)$/.exec(key) ?? [];
    // Where the marker for open water is seen, the next nine colors are drawn instead.
    if (key === "0") continue;
    const title = water ? `Water in ${WATERS[water]}, ${PLACES[depth - 1]}` : `Color ${key}, originally #${hex}`;
    const input = element("input", { type: "color", title, ariaLabel: title });
    input.addEventListener("input", () => studio.edit((t) => t.colors.set(key, input.value.slice(1).toUpperCase()), `color ${key}`));
    const label = element("label", {}, input, key);
    swatches.set(key, { input, label });
    $("swatches").append(label);
  }

  // The sliders start from what was there when they were in the middle.
  const sliders = ["hue", "saturation", "lightness"].map($);
  let from = null;
  const rest = () => { from = null; for (const s of sliders) s.value = 0; };
  for (const s of sliders) {
    s.addEventListener("input", () => {
      from ??= new Map(studio.theme.colors);
      const [hue, saturation, lightness] = sliders.map((x) => Number(x.value));
      const start = from;
      studio.edit((t) => {
        for (const [key, hex] of start) {
          const [h, sat, l] = toHSL(hex);
          const strong = saturation < 0 ? sat * (1 + saturation / 100) : sat + (1 - sat) * sat * (saturation / 100);
          t.colors.set(key, toHex([(h + hue + 360) % 360, limit(strong), limit(l + (lightness / 100) * (1 - Math.abs(2 * l - 1) * 0.6))]));
        }
      }, "sliders");
      from = start;
    });
  }
  $("resetColors").addEventListener("click", () => { rest(); studio.edit((t) => { t.colors = new Map(studio.base.colors); }); });

  function drawScene() {
    if (studio.tab !== "colors") return;
    const { game } = studio, canvas = $("scene"), pen = canvas.getContext("2d");
    const CONFIRM = 32, TIME = 9;
    game.start(3, 112, 0);
    game.fit(768, 432);
    const wait = (steps) => { for (let i = 0; i < steps; i++) game.step(0, 0, 0); };
    // The title screen, where it is always nightfall, takes no keys at first.
    wait(30);
    game.step(0, 0, CONFIRM);
    wait(1);
    // A game starts in the village.
    if ($("place").value !== "1") game.cheat(Number($("place").value));
    // A new game starts in the morning, and each press goes on to the next time of day.
    for (let i = 0; i < (Number($("hour").value) || 4); i++) game.cheat(TIME);
    // Light and camera take a while to get there.
    wait(180);
    const pointer = game.render();
    const width = game.layerWidth(), height = game.layerHeight(), across = game.viewWidth(), down = game.viewHeight();
    const margin = (width - across) / 2;
    const layers = new Uint8Array(game.memory.buffer, pointer, width * height * 4 * 3);
    // Put together here and drawn once. Passing the layers through one shared canvas may be what broke the picture in Safari.
    const image = new ImageData(across, down), out = image.data;
    for (let y = 0; y < down; y++) {
      for (let x = 0; x < across; x++) {
        const to = (y * across + x) * 4;
        for (let layer = 0; layer < 3; layer++) {
          const from = ((layer * height + y + margin) * width + x + margin) * 4, alpha = layers[from + 3] / 255;
          for (let c = 0; c < 3; c++) out[to + c] += (layers[from + c] - out[to + c]) * alpha;
        }
        out[to + 3] = 255;
      }
    }
    if (canvas.width !== across || canvas.height !== down) Object.assign(canvas, { width: across, height: down });
    pen.putImageData(image, 0, 0);
  }

  function show() {
    for (const [key, { input, label }] of swatches) {
      const hex = studio.theme.colors.get(key);
      input.value = `#${hex}`;
      label.classList.toggle("changed", hex !== studio.base.colors.get(key));
    }
    // Anything but the sliders themselves puts them back into the middle.
    if (studio.lastLabel !== "sliders") rest();
  }
  for (const id of ["place", "hour"]) $(id).addEventListener("change", drawScene);
  show();
  studio.onEdit.push(show);
  studio.onGame.push(drawScene);
  studio.onTab.push(drawScene);
}
