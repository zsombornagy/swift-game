// Checks that the studio and the compiled game in docs/ agree. Needs Node 20 or later and nothing else:
//
//   node --test Tests/studio.test.mjs

import assert from "node:assert/strict";
import { readFileSync } from "node:fs";
import test from "node:test";

const read = (name) => readFileSync(new URL(`../docs/${name}`, import.meta.url));
// Older versions of Node take .js files for CommonJS, unless they come this way. It works for files that import nothing.
const module = (name) => import(`data:text/javascript;base64,${read(name).toString("base64")}`);

globalThis.fetch = async () => ({ ok: true, arrayBuffer: async () => read("emberwick.wasm") });
const { load, textAt, giveText } = await module("load.js");
const { CHANNELS, EMPTY, GLOW, MAX_INSTRUMENTS, MAX_ORDER, MAX_PATTERNS, OFF, SONGS, WAVES, newInstrument, parseTheme, writeSong, writeTheme } = await module("theme.js");
const { drawScene } = await module("scene.js");

const game = await load();
const template = textAt(game, game.themeTemplate());
const nothing = parseTheme("");
const problemWith = (song) => textAt(game, game.loadSong(giveText(game, writeSong(song))));

test("the whole game survives being read and written", () => {
  const theme = parseTheme(template);
  assert.ok(theme.sprites.size > 200);
  assert.deepEqual([...theme.songs.keys()], SONGS);
  assert.equal(writeTheme(theme, nothing).trim(), template.trim());
  assert.equal(writeTheme(theme, theme).trim(), "name Emberwick", "only what differs is written");
});

test("the game accepts what the studio writes", async () => {
  const base = parseTheme(template), theme = parseTheme(template);
  for (const [name, s] of base.sprites) theme.sprites.set(name, { ...s, pixels: s.pixels.map((p) => (p ? "R".charCodeAt(0) | GLOW : 0)) });
  for (const key of base.colors.keys()) theme.colors.set(key, "123456");
  for (const [name, s] of base.songs) theme.songs.set(name, { ...s, bpm: 99 });
  const text = writeTheme(theme, base), problems = [];
  await load(text, problems);
  assert.deepEqual(problems, []);
  assert.equal(writeTheme(parseTheme(text), nothing), text);
});

test("the themes on offer work", async () => {
  for (const name of read("themes/list.txt").toString().split("\n").filter(Boolean)) {
    const problems = [], text = read(`themes/${name}.txt`).toString();
    await load(writeTheme(parseTheme(text), nothing), problems);
    assert.deepEqual(problems, [], name);
  }
});

test("one song can serve all the lands around the village", () => {
  const { songs } = parseTheme("song fen\nbpm 90\n\nsong wild\nbpm 70");
  assert.deepEqual([...songs].map(([name, s]) => [name, s.bpm]).sort(), [["autumn", 70], ["autumn-day", 70], ["fen", 90], ["fen-day", 90], ["snow", 70], ["snow-day", 70]]);
});

test("a song for the night does not replace the one for the day unless it should", () => {
  const base = parseTheme(template), theme = parseTheme(template), read = () => parseTheme(writeTheme(theme, base)).songs;
  theme.songs.set("fen", { ...base.songs.get("fen"), bpm: 99 });
  assert.deepEqual(read().get("fen-day"), base.songs.get("fen-day"), "the original for the day has to be in the file");
  theme.songs.set("fen-day", theme.songs.get("fen"));
  assert.ok(!writeTheme(theme, base).includes("song fen-day"), "once is enough");
  assert.equal(read().get("fen-day").bpm, 99);
});

test("the tracker has the limits of the game", () => {
  const pattern = () => Array.from({ length: 4 }, () => Array(CHANNELS).fill(EMPTY));
  const waves = Object.keys(WAVES);
  const largest = () => ({
    bpm: 300, rows: 4, order: Array.from({ length: MAX_ORDER }, (_, i) => i % MAX_PATTERNS),
    instruments: Array.from({ length: MAX_INSTRUMENTS }, (_, i) => newInstrument(`I${i}`, waves[i % waves.length])),
    patterns: Array.from({ length: MAX_PATTERNS }, pattern),
  });
  const song = largest();
  song.patterns[0][0] = ["C-01.", "B-9F0", OFF, "C#417", EMPTY, EMPTY];
  assert.equal(problemWith(song), "");
  for (const change of [
    (s) => s.order.push(0), (s) => s.patterns.push(pattern()), (s) => s.instruments.push(newInstrument("More")), (s) => { s.bpm = 301; },
    (s) => s.patterns[0][0].push(EMPTY),
  ]) {
    const more = largest();
    change(more);
    assert.notEqual(problemWith(more), "", `${change} should be too much`);
  }
});

test("every drawing can be found in the studio", () => {
  const parts = [];
  for (let i = 0; i < game.spriteCount(); i++) {
    const pointer = game.spriteText(i), bytes = new Uint8Array(game.memory.buffer, pointer, 512);
    const lines = new TextDecoder().decode(bytes.slice(0, bytes.indexOf(0))).split("\n");
    assert.equal(lines.length, 4, "group, name, source name and parts");
    parts.push(...lines[3].split(" ").filter(Boolean));
  }
  for (const name of parseTheme(template).sprites.keys()) assert.ok(parts.some((p) => name === p || name.startsWith(`${p}.`)), name);
});

test("the color scene shows every place at every hour", () => {
  for (const place of [1, 2, 3, 4]) {
    const light = [0, 1, 2, 3].map((hour) => {
      const { width, height, data } = drawScene(game, place, hour);
      assert.equal(data.length, width * height * 4);
      return data.reduce((sum, v, i) => sum + (i % 4 < 3 ? v : 0), 0) / (width * height * 3);
    });
    const [morning, noon, evening, night] = light;
    assert.ok(night < 0.8 * Math.min(morning, noon, evening), `place ${place} is not dark at night: ${light}`);
    assert.equal(new Set(light).size, 4, `place ${place} looks the same at different hours`);
  }
});
