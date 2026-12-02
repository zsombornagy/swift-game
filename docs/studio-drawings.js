// The sprite editor.

import { $, element, studio, say, download, typing } from "./studio.js";
import { GLOW, sameSprite } from "./theme.js";

const code = (key) => key.charCodeAt(0);
/** Keys that drawings may use. Open water is a marker for the renderer. */
export const drawingColors = () => [...studio.base.colors.keys()].filter((k) => k.length === 1 && k !== "0");

function paint(canvas, sprite) {
  canvas.width = sprite.width;
  canvas.height = sprite.height;
  const image = new ImageData(sprite.width, sprite.height);
  sprite.pixels.forEach((p, i) => {
    if (!p) return;
    const rgb = Number.parseInt(studio.theme.colors.get(String.fromCharCode(p & 255)), 16);
    image.data.set([rgb >> 16, (rgb >> 8) & 255, rgb & 255, 255], i * 4);
  });
  canvas.getContext("2d").putImageData(image, 0, 0);
}

export function startDrawings() {
  const sheet = $("sheet"), pen = sheet.getContext("2d");
  let entries = [], entry, part, tool = "pencil", color = "K", clipboard, zoom = 16;
  /** The drawing while the mouse is down, before it becomes an edit. */
  let stroke = null;

  const sprite = () => stroke?.sprite ?? studio.theme.sprites.get(part);
  const isChanged = (name) => !sameSprite(studio.theme.sprites.get(name), studio.base.sprites.get(name));
  const copy = (s) => ({ ...s, pixels: s.pixels.slice() });

  // MARK: The list

  function readEntries() {
    const { game } = studio, names = [...studio.base.sprites.keys()];
    entries = Array.from({ length: game.spriteCount() }, (_, index) => {
      const bytes = new Uint8Array(game.memory.buffer, game.spriteText(index), 512);
      const [group, name, , parts] = new TextDecoder().decode(bytes.slice(0, bytes.indexOf(0))).split("\n");
      const wanted = parts.split(" ").filter(Boolean);
      return { index, group, name, looks: game.spriteLooks(index), steps: game.spriteSteps(index),
        parts: [...new Set(wanted.flatMap((w) => names.filter((n) => n === w || n.startsWith(`${w}.`))))] };
    });
  }

  function makeList() {
    let group;
    for (const e of entries) {
      if (e.group !== group) $("entries").append(element("h3", { textContent: (group = e.group) }));
      e.icon = element("canvas", { width: 1, height: 1, ariaHidden: "true" });
      e.button = element("button", { onclick: () => select(e) }, e.icon, e.name);
      $("entries").append(e.button);
    }
    $("find").addEventListener("input", () => {
      const words = $("find").value.toLowerCase().split(/\s+/).filter(Boolean);
      for (const e of entries) e.button.hidden = !words.every((w) => `${e.group} ${e.name} ${e.parts.join(" ")}`.toLowerCase().includes(w));
      for (const h of $("entries").querySelectorAll("h3")) h.hidden = entries.every((e) => e.group !== h.textContent || e.button.hidden);
    });
  }

  function drawList() {
    for (const e of entries) {
      if (e.parts.length) paint(e.icon, studio.theme.sprites.get(e.parts[0]));
      e.button.classList.toggle("changed", e.parts.some(isChanged));
    }
  }

  function select(e) {
    entry = e;
    part = e.parts[0];
    $("title").textContent = e.name;
    $("note").textContent = e.parts.length ? "" : "Code draws this one, so only its colors can change. They are on the Colors page.";
    for (const x of entries) x.button.ariaCurrent = String(x === e);
    for (const id of ["tools", "sheet", "palette"]) $(id).hidden = !part;
    $("original").parentElement.hidden = !part;
    $("parts").replaceChildren(...e.parts.map((name) => element("button", { dataset: { part: name }, onclick: () => { part = name; redraw(); } },
      element("canvas"), name)));
    $("live").replaceChildren(...Array.from({ length: e.looks }, () => element("canvas")));
    redraw();
    animate(true);
  }

  // MARK: The sheet

  function redraw() {
    if (!part) return;
    for (const b of $("parts").children) {
      paint(b.firstChild, b.dataset.part === part ? sprite() : studio.theme.sprites.get(b.dataset.part));
      b.ariaCurrent = String(b.dataset.part === part);
      b.classList.toggle("changed", isChanged(b.dataset.part));
    }
    const s = sprite(), room = Math.max(280, Math.min($("drawings").querySelector(".work").clientWidth - 40, 680));
    zoom = Math.max(4, Math.min(28, Math.floor(room / s.width), Math.floor(Math.max(300, innerHeight - 430) / s.height)));
    const ratio = Math.max(1, Math.round(devicePixelRatio || 1)), z = zoom * ratio;
    sheet.width = s.width * z;
    sheet.height = s.height * z;
    sheet.style.width = `${s.width * zoom}px`;
    const small = element("canvas");
    paint(small, s);
    pen.imageSmoothingEnabled = false;
    pen.drawImage(small, 0, 0, sheet.width, sheet.height);
    if ($("grid").checked) {
      pen.fillStyle = "#0003";
      for (let x = 1; x < s.width; x++) pen.fillRect(x * z, 0, 1, sheet.height);
      for (let y = 1; y < s.height; y++) pen.fillRect(0, y * z, sheet.width, 1);
    }
    if ($("glow").checked) {
      // A dot in every pixel that shines.
      s.pixels.forEach((p, i) => {
        if (!(p & GLOW)) return;
        const x = (i % s.width) * z, y = Math.floor(i / s.width) * z, r = Math.max(1, Math.round(z / 5));
        pen.fillStyle = "#fff";
        pen.fillRect(x + z / 2 - r, y + z / 2 - r, r * 2, r * 2);
        pen.fillStyle = "#000";
        pen.fillRect(x + z / 2 - r / 2, y + z / 2 - r / 2, r, r);
      });
    }
    $("original").disabled = !isChanged(part);
    $("paste").disabled = !clipboard;
  }

  function drawPalette() {
    $("palette").replaceChildren(
      element("button", { className: "none", title: "Nothing", ariaLabel: "Nothing", ariaPressed: String(color === "."), onclick: () => choose(".") }),
      ...drawingColors().map((k) => element("button", { title: `${k}  #${studio.theme.colors.get(k)}`, ariaLabel: `Color ${k}`, ariaPressed: String(color === k),
        style: { background: `#${studio.theme.colors.get(k)}` }, onclick: () => choose(k) })));
  }
  function choose(key) {
    color = key;
    drawPalette();
  }
  function setTool(name) {
    tool = name;
    for (const b of document.querySelectorAll("[data-tool]")) b.ariaPressed = String(b.dataset.tool === name);
  }

  const brush = () => (color === "." ? 0 : code(color) | ($("glow").checked ? GLOW : 0));

  function dot(s, x, y, value) {
    if (x < 0 || y < 0 || x >= s.width || y >= s.height) return;
    s.pixels[y * s.width + x] = value;
    if ($("mirror").checked) s.pixels[y * s.width + s.width - 1 - x] = value;
  }
  function line(s, [x0, y0], [x1, y1], value) {
    const n = Math.max(1, Math.abs(x1 - x0), Math.abs(y1 - y0));
    for (let i = 0; i <= n; i++) dot(s, Math.round(x0 + ((x1 - x0) * i) / n), Math.round(y0 + ((y1 - y0) * i) / n), value);
  }
  function fill(s, x, y, value) {
    const old = s.pixels[y * s.width + x], todo = [[x, y]];
    if (old === value) return;
    while (todo.length) {
      const [a, b] = todo.pop();
      if (a < 0 || b < 0 || a >= s.width || b >= s.height || s.pixels[b * s.width + a] !== old) continue;
      s.pixels[b * s.width + a] = value;
      todo.push([a + 1, b], [a - 1, b], [a, b + 1], [a, b - 1]);
    }
  }
  function moved(s, dx, dy) {
    const out = { ...s, pixels: new Uint16Array(s.pixels.length) };
    for (let y = 0; y < s.height; y++) {
      for (let x = 0; x < s.width; x++) {
        const a = x - dx, b = y - dy;
        if (a >= 0 && b >= 0 && a < s.width && b < s.height) out.pixels[y * s.width + x] = s.pixels[b * s.width + a];
      }
    }
    return out;
  }
  const commit = (s) => { if (!sameSprite(s, studio.theme.sprites.get(part))) studio.edit((t) => t.sprites.set(part, s)); else redraw(); };

  function place(e) {
    const box = sheet.getBoundingClientRect();
    return [Math.floor((e.clientX - box.left) / zoom), Math.floor((e.clientY - box.top) / zoom)];
  }

  sheet.addEventListener("contextmenu", (e) => e.preventDefault());
  sheet.addEventListener("pointerdown", (e) => {
    if (stroke || e.button > 2 || e.button === 1) return;
    e.preventDefault();
    const at = place(e), s = copy(sprite()), here = s.pixels[at[1] * s.width + at[0]] ?? 0;
    if (tool === "pick" || e.altKey) {
      $("glow").checked = !!(here & GLOW);
      choose(here ? String.fromCharCode(here & 255) : ".");
      return redraw();
    }
    const value = e.button === 2 || tool === "eraser" ? 0 : brush();
    if (tool === "fill" && e.button !== 2) { fill(s, ...at, value); return commit(s); }
    if (tool === "swap" && e.button !== 2) { s.pixels.forEach((p, i) => { if (p === here) s.pixels[i] = value; }); return commit(s); }
    sheet.setPointerCapture(e.pointerId);
    stroke = { name: part, sprite: s, value, last: at, from: at, start: sprite(), moving: tool === "move" && e.button !== 2 };
    if (!stroke.moving) line(s, at, at, value);
    redraw();
  });
  sheet.addEventListener("pointermove", (e) => {
    if (!stroke) return;
    const at = place(e);
    if (stroke.moving) stroke.sprite = moved(stroke.start, at[0] - stroke.from[0], at[1] - stroke.from[1]);
    else line(stroke.sprite, stroke.last, at, stroke.value);
    stroke.last = at;
    redraw();
  });
  const finish = () => {
    if (!stroke) return;
    const s = stroke.sprite;
    stroke = null;
    commit(s);
  };
  sheet.addEventListener("pointerup", finish);
  sheet.addEventListener("pointercancel", finish);

  // MARK: Buttons and keys

  for (const b of document.querySelectorAll("[data-tool]")) b.addEventListener("click", () => setTool(b.dataset.tool));
  for (const id of ["grid", "glow"]) $(id).addEventListener("change", redraw);
  $("ground").addEventListener("change", (e) => document.documentElement.style.setProperty("--ground", e.target.value));
  $("copy").addEventListener("click", () => { clipboard = sprite(); redraw(); });
  $("paste").addEventListener("click", () => {
    // Something of another size goes to the bottom middle, where things stand.
    const s = { ...sprite(), pixels: new Uint16Array(sprite().pixels.length) }, c = clipboard;
    const dx = Math.floor((s.width - c.width) / 2), dy = s.height - c.height;
    c.pixels.forEach((p, i) => {
      const x = (i % c.width) + dx, y = Math.floor(i / c.width) + dy;
      if (x >= 0 && y >= 0 && x < s.width && y < s.height) s.pixels[y * s.width + x] = p;
    });
    commit(s);
  });
  $("flip").addEventListener("click", () => {
    const s = copy(sprite());
    for (let y = 0; y < s.height; y++) s.pixels.subarray(y * s.width, (y + 1) * s.width).reverse();
    commit(s);
  });
  $("original").addEventListener("click", () => commit(studio.base.sprites.get(part)));
  $("toPNG").addEventListener("click", () => {
    const c = element("canvas");
    paint(c, sprite());
    c.toBlob((blob) => download(blob, `${part}.png`));
  });
  $("fromPNG").addEventListener("click", () => $("png").click());
  $("png").addEventListener("change", async (e) => {
    const file = e.target.files[0], name = part;
    e.target.value = "";
    if (!file) return;
    let picture;
    try { picture = await createImageBitmap(file); } catch { return say("That is not a picture this browser can read.", true); }
    const old = studio.theme.sprites.get(name), scale = picture.width / old.width;
    if (!Number.isInteger(scale) || picture.height !== old.height * scale) {
      return say(`The picture is ${picture.width}x${picture.height}, but ${name} has to be ${old.width}x${old.height}, or a whole multiple of it.`, true);
    }
    const c = element("canvas", { width: old.width, height: old.height }).getContext("2d");
    c.imageSmoothingEnabled = false;
    c.drawImage(picture, 0, 0, old.width, old.height);
    const { data } = c.getImageData(0, 0, old.width, old.height);
    const colors = drawingColors().map((k) => {
      const rgb = Number.parseInt(studio.theme.colors.get(k), 16);
      return [code(k), rgb >> 16, (rgb >> 8) & 255, rgb & 255];
    });
    const pixels = old.pixels.map((before, i) => {
      const [r, g, b, a] = data.subarray(i * 4, i * 4 + 4);
      if (a < 128) return 0;
      const far = ([, x, y, z]) => 2 * (x - r) ** 2 + 4 * (y - g) ** 2 + 3 * (z - b) ** 2;
      const nearest = colors.reduce((best, next) => (far(next) < far(best) ? next : best))[0];
      // A picture cannot say what shines, so whatever stays the same keeps it.
      return nearest === (before & 255) ? before : nearest;
    });
    studio.edit((t) => t.sprites.set(name, { ...old, pixels }));
  });
  const keys = { b: "pencil", e: "eraser", g: "fill", r: "swap", i: "pick", v: "move" };
  addEventListener("keydown", (e) => {
    if (studio.tab !== "drawings" || typing(e) || e.ctrlKey || e.metaKey || e.altKey) return;
    if (keys[e.key.toLowerCase()]) setTool(keys[e.key.toLowerCase()]);
  });

  // MARK: The game's own picture of it

  let shown = -1;
  function animate(always = false) {
    if (!entry || studio.tab !== "drawings") return;
    const { game } = studio, step = Math.floor(performance.now() * 0.06) % entry.steps;
    if (!always && step === shown) return;
    shown = step;
    [...$("live").children].forEach((c, look) => {
      const pointer = game.sprite(entry.index, look, step), width = game.spriteWidth(), height = game.spriteHeight();
      if (c.width !== width || c.height !== height) {
        Object.assign(c, { width, height });
        c.style.width = `${width * (width > 100 ? 1 : width > 40 ? 2 : 3) + 8}px`;
      }
      const bytes = new Uint8ClampedArray(game.memory.buffer, pointer, width * height * 4);
      c.getContext("2d").putImageData(new ImageData(new Uint8ClampedArray(bytes), width, height), 0, 0);
    });
  }
  const still = matchMedia("(prefers-reduced-motion: reduce)");
  const frame = () => {
    if (entry?.steps > 1 && !still.matches) animate();
    requestAnimationFrame(frame);
  };

  readEntries();
  makeList();
  setTool("pencil");
  drawPalette();
  drawList();
  select(entries.find((e) => e.name === "Walking") ?? entries[0]);
  requestAnimationFrame(frame);
  studio.onEdit.push(() => { drawList(); drawPalette(); redraw(); });
  studio.onGame.push(() => animate(true));
  studio.onTab.push(() => { if (studio.tab === "drawings") { redraw(); animate(true); } });
  addEventListener("resize", redraw);
}
