// Reads and writes themes, which themes/README.md describes. The game reads them itself (Theme.swift) and is the one
// to say what is wrong with a file. This is for the studio, which has to change them.

export const DRAFT = "emberwick-draft";
export const GLOW = 256;
export const SONGS = ["title", "village", "village-day", "autumn", "autumn-day", "fen", "fen-day", "snow", "snow-day", "battle", "boss"];
const WILDS = ["autumn", "fen", "snow"];
export const EMPTY = ".....", OFF = "==...";
// As in Tracker.swift. Tests/studio.test.mjs checks that the game agrees.
export const CHANNELS = 6, MAX_PATTERNS = 99, MAX_ORDER = 256, MAX_INSTRUMENTS = 15;
export const WAVES = { pulse12: "Pulse, thin", pulse25: "Pulse, medium", pulse50: "Pulse, square", triangle: "Triangle", saw: "Saw", noise: "Noise" };

/** The text of the themes in an address, such as "pocket" or "pocket,draft". */
export async function readThemes(names) {
  const texts = (names ?? "").split(",").filter(Boolean).map(async (name) => {
    if (name === "draft") {
      try { return localStorage.getItem(DRAFT) ?? ""; } catch { return ""; }
    }
    if (!/^[\w-]+$/.test(name)) return "";
    const response = await fetch(`themes/${name}.txt`, { cache: "no-cache" });
    if (response.ok) return response.text();
    console.warn(`There is no theme called ${name}`);
    return "";
  });
  return (await Promise.all(texts)).join("\n\n");
}

/**
 * A theme here is { name, author, colors, sprites, songs }, the last three of them maps.
 * - A color is its name, one character for those that drawings use, and six hex digits.
 * - A sprite is { width, height, pixels }. A pixel is the character code of its color, plus GLOW, or 0.
 * - A song is { bpm, rows, order, instruments, patterns }. A pattern is a list of rows, each a list of notes as text.
 * Nothing in them is ever changed in place. Edits put a new value into the map.
 */
export function parseTheme(text) {
  const theme = { name: "", author: "", colors: new Map(), sprites: new Map(), songs: new Map() };
  for (const block of text.replace(/[ \t\r]+$/gm, "").split(/\n\n+/)) {
    const lines = block.split("\n").filter((l) => l && !l.startsWith("#"));
    if (!lines.length) continue;
    const [kind, what] = lines[0].split(/ +/);
    const rest = lines.slice(1);
    if (kind === "sprite" && rest.length) {
      const pixels = Uint16Array.from(rest.join(""), (c) => (c === "." ? 0 : c.charCodeAt(0)));
      theme.sprites.set(what, { width: rest[0].length, height: rest.length, pixels });
    } else if (kind === "glow") {
      const s = theme.sprites.get(what);
      if (s) [...rest.join("")].forEach((c, i) => { if (c === "*" && s.pixels[i]) s.pixels[i] |= GLOW; });
    } else if (kind === "song") {
      theme.songs.set(what, parseSong(rest));
    } else {
      for (const line of lines) {
        const color = /^color (\S+) ([0-9a-f]{6})$/i.exec(line);
        if (color) theme.colors.set(color[1], color[2].toUpperCase());
        else if (line.startsWith("name ")) theme.name = line.slice(5);
        else if (line.startsWith("by ")) theme.author = theme.author && theme.author !== line.slice(3) ? `${theme.author}, ${line.slice(3)}` : line.slice(3);
      }
    }
  }
  // One song for all the lands around the village that have none of their own.
  const wild = theme.songs.get("wild");
  theme.songs.delete("wild");
  if (wild) for (const land of WILDS) if (!theme.songs.has(land)) theme.songs.set(land, wild);
  // A land without a song for the day has the one of the night all day long.
  for (const name of SONGS) if (nightOf(name) && !theme.songs.has(name) && theme.songs.has(nightOf(name))) theme.songs.set(name, theme.songs.get(nightOf(name)));
  return theme;
}

/** The song of the same land after dark, for those of the day. */
const nightOf = (name) => (name.endsWith("-day") ? name.slice(0, -4) : undefined);

function parseSong(lines) {
  const song = { bpm: 100, rows: 16, order: [], instruments: [], patterns: [] };
  for (const line of lines) {
    const words = line.split(/ +/);
    if (words[0] === "bpm" || words[0] === "rows") song[words[0]] = Number(words[1]);
    else if (words[0] === "order") song.order.push(...words.slice(1).map((n) => n - 1));
    else if (words[0] === "instrument") {
      const i = newInstrument(words[2], words[3]);
      for (const w of words.slice(4)) {
        const [key, value] = w.split("=");
        i[key] = Number(value);
      }
      song.instruments.push(i);
    } else if (words[0] === "pattern") song.patterns.push([]);
    else song.patterns.at(-1)?.push(words);
  }
  return song;
}

/** It is a drum when `ms` is more than 0. */
export const newInstrument = (name, wave = "pulse25") => ({ name, wave, volume: 12, attack: 5, ring: 0, hold: 0, vibrato: 0, from: 0, to: 0, ms: 0 });

/** Only what differs from `base`. */
export function writeTheme(theme, base) {
  const out = [];
  if (theme.name) out.push(`name ${theme.name}`);
  if (theme.author) out.push(`by ${theme.author}`);
  for (const [key, hex] of theme.colors) if (hex !== base.colors.get(key)) out.push(`color ${key} ${hex}`);
  for (const [name, s] of theme.sprites) if (!sameSprite(s, base.sprites.get(name))) out.push("", writeSprite(name, s));
  const changed = (name) => !base.songs.has(name) || writeSong(theme.songs.get(name)) !== writeSong(base.songs.get(name));
  for (const [name, s] of theme.songs) {
    // Where the night has a new song, the game would play it by day too, so then the one of the day is needed if it is another.
    const night = nightOf(name), text = writeSong(s);
    if (theme.songs.has(night) && changed(night) ? text !== writeSong(theme.songs.get(night)) : changed(name)) out.push("", `song ${name}`, text);
  }
  return `${out.join("\n")}\n`;
}

export function sameSprite(a, b) {
  return a === b || (!!a && !!b && a.width === b.width && a.height === b.height && a.pixels.every((p, i) => p === b.pixels[i]));
}

function writeSprite(name, s) {
  const grid = (letter) => Array.from({ length: s.height }, (_, y) =>
    Array.from(s.pixels.subarray(y * s.width, (y + 1) * s.width), letter).join("")).join("\n");
  const drawing = `sprite ${name}\n${grid((p) => (p ? String.fromCharCode(p & 255) : "."))}`;
  return s.pixels.some((p) => p & GLOW) ? `${drawing}\n\nglow ${name}\n${grid((p) => (p & GLOW ? "*" : "."))}` : drawing;
}

export function writeSong(s) {
  const out = [`bpm ${s.bpm}`, `rows ${s.rows}`, `order ${s.order.map((n) => n + 1).join(" ")}`];
  s.instruments.forEach((i, k) => {
    const settings = i.ms > 0 ? ["volume", "attack", "from", "to", "ms"] : ["volume", "attack", "ring", "hold", "vibrato"];
    out.push(`instrument ${k + 1} ${i.name} ${i.wave} ${settings.map((key) => `${key}=${i[key]}`).join(" ")}`);
  });
  s.patterns.forEach((p, k) => out.push(`pattern ${k + 1}`, ...p.map((row) => row.join(" "))));
  return out.join("\n");
}
