// The palette, and a scene from the game to judge it by.

import { $, element, studio } from "./studio.js";
import { drawScene } from "./scene.js";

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

  function showScene() {
    if (studio.tab !== "colors") return;
    const { width, height, data } = drawScene(studio.game, Number($("place").value), Number($("hour").value));
    const canvas = $("scene");
    if (canvas.width !== width || canvas.height !== height) Object.assign(canvas, { width, height });
    canvas.getContext("2d").putImageData(new ImageData(data, width, height), 0, 0);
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
  for (const id of ["place", "hour"]) $(id).addEventListener("change", showScene);
  show();
  studio.onEdit.push(show);
  studio.onGame.push(showScene);
  studio.onTab.push(showScene);
}
