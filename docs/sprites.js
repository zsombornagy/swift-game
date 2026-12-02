// Shows every drawing in the game by name. The list and the pictures come from
// the compiled game itself (Catalog.swift), so this page cannot fall behind it.

import { load } from "./load.js";

const ZOOM = 3;
const list = document.getElementById("list");
const element = (tag, properties = {}, ...children) => {
  const e = Object.assign(document.createElement(tag), properties);
  e.append(...children);
  return e;
};

function readText(game, pointer) {
  const bytes = new Uint8Array(game.memory.buffer, pointer, 512);
  return new TextDecoder().decode(bytes.slice(0, bytes.indexOf(0))).split("\n");
}

function draw(game, picture, step) {
  const pointer = game.sprite(picture.entry, picture.look, step);
  const width = game.spriteWidth(), height = game.spriteHeight();
  const { canvas } = picture;
  if (canvas.width !== width || canvas.height !== height) {
    canvas.width = width;
    canvas.height = height;
    // Large things are shown smaller. The padding is 6 pixels on each side.
    canvas.style.width = `${width * (width > 100 ? 1.5 : ZOOM) + 12}px`;
  }
  const bytes = new Uint8ClampedArray(game.memory.buffer, pointer, width * height * 4);
  canvas.getContext("2d").putImageData(new ImageData(new Uint8ClampedArray(bytes), width, height), 0, 0);
}

try {
  const game = await load();
  const pictures = [], cards = [], sections = new Map();
  list.replaceChildren();
  for (let entry = 0; entry < game.spriteCount(); entry++) {
    const [group, name, code] = readText(game, game.spriteText(entry));
    if (!sections.has(group)) {
      const box = element("div", { className: "cards" });
      const section = element("section", {}, element("h2", { textContent: group }), box);
      sections.set(group, { section, box });
      list.append(section);
    }
    const looks = game.spriteLooks(entry), steps = game.spriteSteps(entry);
    const row = element("div", { className: "looks" });
    for (let look = 0; look < looks; look++) {
      const canvas = element("canvas", { role: "img", ariaLabel: looks > 1 ? `${name} ${look + 1}` : name });
      const picture = { entry, look, steps, canvas };
      pictures.push(picture);
      draw(game, picture, 0);
      row.append(element("figure", {}, canvas, ...(looks > 1 ? [element("figcaption", { textContent: look + 1 })] : [])));
    }
    // A link to each, to point someone at it.
    const id = `${group} ${name}`.toLowerCase().replace(/[^a-z0-9]+/g, "-");
    const card = element("article", { id }, element("h3", {}, element("a", { href: `#${id}`, textContent: name })),
      element("code", { textContent: code }), row);
    cards.push({ card, group, text: `${group} ${name} ${code}`.toLowerCase() });
    sections.get(group).box.append(card);
  }
  if (location.hash) document.getElementById(location.hash.slice(1))?.scrollIntoView();

  document.getElementById("find").addEventListener("input", (e) => {
    const words = e.target.value.toLowerCase().split(/\s+/).filter(Boolean);
    for (const c of cards) c.card.hidden = !words.every((w) => c.text.includes(w));
    for (const { section, box } of sections.values()) section.hidden = [...box.children].every((c) => c.hidden);
  });
  document.getElementById("ground").addEventListener("change", (e) => {
    document.documentElement.style.setProperty("--ground", e.target.value);
  });

  // Only what is on screen moves.
  const visible = new Set();
  const watcher = new IntersectionObserver((changes) => {
    for (const { target, isIntersecting } of changes) visible[isIntersecting ? "add" : "delete"](target);
  });
  const moving = pictures.filter((p) => p.steps > 1);
  for (const p of moving) watcher.observe(p.canvas);
  const move = document.getElementById("move");
  if (matchMedia("(prefers-reduced-motion: reduce)").matches) move.checked = false;
  const frame = (now) => {
    const step = Math.floor(now * 0.06);
    if (move.checked) for (const p of moving) if (visible.has(p.canvas)) draw(game, p, step % p.steps);
    requestAnimationFrame(frame);
  };
  requestAnimationFrame(frame);
} catch (error) {
  console.error(error);
  list.replaceChildren(element("p", { textContent: location.protocol === "file:"
    ? "This page needs a web server. In the project folder, run: python3 -m http.server 8000 --directory docs" : "The sprites could not be loaded." }));
}
