// The studio: redraw the game and write music for it. It only ever edits a theme (theme.js), which it keeps in this
// browser and saves as a file. Everything that shows or plays something is the compiled game itself.

import { load, textAt, giveText } from "./load.js";
import { DRAFT, parseTheme, writeTheme, writeSong } from "./theme.js";
import { startDrawings } from "./studio-drawings.js";
import { startColors } from "./studio-colors.js";
import { startMusic } from "./studio-music.js";

export const $ = (id) => document.getElementById(id);
export const element = (tag, properties = {}, ...children) => {
  const { dataset, style, ...rest } = properties;
  const e = Object.assign(document.createElement(tag), rest);
  Object.assign(e.dataset, dataset);
  Object.assign(e.style, style);
  e.append(...children);
  return e;
};

export function say(text, bad = false) {
  $("status").textContent = text;
  $("status").classList.toggle("bad", bad);
}

/** Saves a file to the computer. */
export function download(blob, name) {
  const a = element("a", { href: URL.createObjectURL(blob), download: name });
  a.click();
  setTimeout(() => URL.revokeObjectURL(a.href), 1000);
}

/** True while someone types into a field, when letters are not shortcuts. */
export const typing = (e) => e.target.matches("input:not([type=checkbox], [type=range]), select, textarea");

const copyOf = (t) => ({ ...t, colors: new Map(t.colors), sprites: new Map(t.sprites), songs: new Map(t.songs) });

export const studio = {
  /** The game as it is. */
  base: null,
  /** The whole game as it would be. Only change it through `edit`. */
  theme: null,
  /** A running copy of the game that looks like `theme`, or will in a moment. */
  game: null,
  tab: "drawings",
  /** Called after every edit, and when `game` is a new one. */
  onEdit: [], onGame: [], onTab: [],

  past: [], future: [], lastLabel: "", lastTime: 0,

  /** Edits with the same label in quick succession, as from a slider, are undone together. */
  edit(change, label = "") {
    const now = performance.now();
    if (!label || label !== this.lastLabel || now - this.lastTime > 1000) {
      this.past.push(copyOf(this.theme));
      if (this.past.length > 300) this.past.shift();
    }
    this.lastLabel = label;
    this.lastTime = now;
    this.future = [];
    change(this.theme);
    this.changed();
  },

  travel(from, to) {
    if (!from.length) return;
    to.push(this.theme);
    this.theme = from.pop();
    this.lastLabel = "";
    this.changed();
  },
  undo() { this.travel(this.past, this.future); },
  redo() { this.travel(this.future, this.past); },

  changed() {
    const text = writeTheme(this.theme, this.base);
    try {
      localStorage.setItem(DRAFT, text);
      say("Kept in this browser. Save a file to share it.");
    } catch {
      say("This browser cannot keep your work. Save it as a file.", true);
    }
    $("undo").disabled = !this.past.length;
    $("redo").disabled = !this.future.length;
    for (const key of ["name", "author"]) if ($(key).value !== this.theme[key]) $(key).value = this.theme[key];
    for (const f of this.onEdit) f();
    this.refresh(text);
  },

  /** The drawings in a copy of the game never change, so every edit gets a new copy. That takes some 50 ms. */
  async refresh(text) {
    this.waiting = text;
    if (this.refreshing) return;
    this.refreshing = true;
    try {
      while (this.waiting !== undefined) {
        const next = this.waiting;
        this.waiting = undefined;
        this.game = await load(next);
        for (const f of this.onGame) f();
        await new Promise((done) => setTimeout(done, 60));
      }
    } catch (error) {
      console.error(error);
      say("The preview stopped working. Your changes are safe: reload the page.", true);
    }
    this.refreshing = false;
  },

  /** Puts a theme's text on top of the game, or on top of what is open. Leaves out what the game would not accept. */
  async open(text, onTop) {
    const problems = [], checker = await load(text, problems);
    const from = parseTheme(text), { base } = this;
    const keys = new Set([...base.colors.keys()].filter((k) => k.length === 1 && k !== "0").map((k) => k.charCodeAt(0)));
    this.edit((theme) => {
      if (!onTop) Object.assign(theme, copyOf(base), { name: "", author: "" });
      if (!onTop || !theme.name) theme.name = from.name;
      theme.author = [...new Set([theme.author, from.author].filter(Boolean))].join(", ");
      for (const [key, hex] of from.colors) if (base.colors.has(key)) theme.colors.set(key, hex);
      for (const [name, s] of from.sprites) {
        const o = base.sprites.get(name);
        if (o && s.width === o.width && s.height === o.height && s.pixels.length === o.pixels.length && s.pixels.every((p) => !p || keys.has(p & 255))) {
          theme.sprites.set(name, s);
        }
      }
      for (const [name, s] of from.songs) {
        if (base.songs.has(name) && !textAt(checker, checker.loadSong(giveText(checker, writeSong(s))))) theme.songs.set(name, s);
      }
    });
    if (problems.length) say(`Not everything in it could be used:\n${problems.slice(0, 4).join("\n")}${problems.length > 4 ? `\nand ${problems.length - 4} more` : ""}`, true);
  },
};

function startHeader() {
  for (const key of ["name", "author"]) {
    $(key).addEventListener("input", (e) => studio.edit((t) => { t[key] = e.target.value; }, key));
  }
  $("undo").addEventListener("click", () => studio.undo());
  $("redo").addEventListener("click", () => studio.redo());
  addEventListener("keydown", (e) => {
    if (!(e.ctrlKey || e.metaKey) || typing(e)) return;
    const key = e.key.toLowerCase();
    if (key !== "z" && key !== "y") return;
    e.preventDefault();
    if (key === "y" || e.shiftKey) studio.redo(); else studio.undo();
  });

  let onTop = false;
  const choose = (top) => { onTop = top; $("file").click(); };
  $("file").addEventListener("change", async (e) => {
    const file = e.target.files[0];
    e.target.value = "";
    if (file) await studio.open(await file.text(), onTop);
  });
  $("new").addEventListener("click", () => studio.open("", false));
  $("add").addEventListener("click", () => choose(true));
  $("themes").addEventListener("change", async (e) => {
    const which = e.target.value;
    e.target.value = "";
    if (which === "/file") return choose(false);
    const response = await fetch(`themes/${which}.txt`, { cache: "no-cache" });
    if (response.ok) await studio.open(await response.text(), false); else say(`${which} could not be loaded.`, true);
  });
  $("save").addEventListener("click", () => {
    const name = studio.theme.name.toLowerCase().replace(/[^a-z0-9]+/g, "-").replace(/^-|-$/g, "") || "theme";
    download(new Blob([writeTheme(studio.theme, studio.base)], { type: "text/plain" }), `${name}.txt`);
  });

  const tabs = [...document.querySelectorAll("[data-tab]")];
  const show = (name) => {
    studio.tab = name;
    for (const t of tabs) {
      t.ariaSelected = String(t.dataset.tab === name);
      $(t.dataset.tab).hidden = t.dataset.tab !== name;
    }
    for (const f of studio.onTab) f();
  };
  for (const t of tabs) t.addEventListener("click", () => { history.replaceState(null, "", `#${t.dataset.tab}`); show(t.dataset.tab); });
  show(tabs.find((t) => `#${t.dataset.tab}` === location.hash)?.dataset.tab ?? "drawings");
}

async function listThemes() {
  const response = await fetch("themes/list.txt", { cache: "no-cache" });
  const names = response.ok ? (await response.text()).split("\n").filter(Boolean) : [];
  $("themes").append(element("option", { value: "/file", textContent: "a file…" }), ...names.map((n) => element("option", { value: n, textContent: n })));
}

try {
  const game = await load();
  studio.base = parseTheme(textAt(game, game.themeTemplate()));
  Object.assign(studio.base, { name: "", author: "" });
  studio.theme = copyOf(studio.base);
  studio.game = game;
  startDrawings();
  startColors();
  startMusic(await load());
  startHeader();
  await listThemes();
  let draft = "";
  try { draft = localStorage.getItem(DRAFT) ?? ""; } catch { /* The first edit says so. */ }
  await studio.open(draft, false);
  // Opening what was there is nothing to undo.
  studio.past = [];
  $("undo").disabled = true;
} catch (error) {
  console.error(error);
  say(location.protocol === "file:" ? "This page needs a web server. In the project folder, run: python3 -m http.server 8000 --directory docs"
    : "The studio could not be loaded.", true);
}
