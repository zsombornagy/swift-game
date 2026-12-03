// The tracker. A song is a list of patterns on six channels, and the game's own synthesizer plays it.

import { $, element, studio, say, typing } from "./studio.js";
import { textAt, giveText } from "./load.js";
import { CHANNELS, EMPTY, MAX_INSTRUMENTS, MAX_ORDER, MAX_PATTERNS, OFF, SONGS, WAVES, newInstrument, writeSong } from "./theme.js";

const SAMPLE_RATE = 44100, CHUNK = 512, LEAD = 0.07;
const WHEN = { title: "on the title screen", village: "in the village", autumn: "in the Cinderwood", fen: "in Mirefen", snow: "in Rimefell",
  battle: "when monsters attack", boss: "against the Hollow King" };
const whenOf = (name) => (name.endsWith("-day") ? `${WHEN[name.slice(0, -4)]} by day` : WHEN[name] + (SONGS.includes(`${name}-day`) ? " at night" : ""));
const NOTES = ["C-", "C#", "D-", "D#", "E-", "F-", "F#", "G-", "G#", "A-", "A#", "B-"];
const HEX = "0123456789ABCDEF";
// Semitones above the C of the chosen octave. Places on the keyboard, whatever is printed on the keys.
const PIANO = Object.fromEntries([
  ["KeyZ", "KeyS", "KeyX", "KeyD", "KeyC", "KeyV", "KeyG", "KeyB", "KeyH", "KeyN", "KeyJ", "KeyM", "Comma", "KeyL", "Period"],
  ["KeyQ", "Digit2", "KeyW", "Digit3", "KeyE", "KeyR", "Digit5", "KeyT", "Digit6", "KeyY", "Digit7", "KeyU", "KeyI", "Digit9", "KeyO", "Digit0", "KeyP"],
].flatMap((row, octave) => row.map((key, i) => [key, octave * 12 + i])));
// What an instrument has, with its limits. The first list is for all, then for notes and for drums.
const SETTINGS = [
  ["volume", "Volume", 0, 100, "Percent"], ["attack", "Attack", 0, 2000, "Milliseconds until it is at its loudest"],
];
const NOTE_SETTINGS = [
  ["ring", "Ring", 0, 64, "How many rows it sounds on after the next note starts"],
  ["hold", "Hold", 0, 100, "0 fades from the start, 100 keeps its volume to the end"], ["vibrato", "Vibrato", 0, 200, "Hundredths of a semitone"],
];
const DRUM_SETTINGS = [["from", "From", 20, 20000, "Hz"], ["to", "To", 20, 20000, "Hz"], ["ms", "Length", 1, 5000, "Milliseconds"]];

const isNote = (cell) => cell !== EMPTY && cell !== OFF;
const midi = (cell) => NOTES.indexOf(cell.slice(0, 2)) + (Number(cell[2]) + 1) * 12;
const noteName = (n) => NOTES[n % 12] + (Math.floor(n / 12) - 1);
const clamp = (v, low, high) => Math.max(low, Math.min(high, v));
const emptyPattern = (rows) => Array.from({ length: rows }, () => Array(CHANNELS).fill(EMPTY));

/** @param player a copy of the game of its own, so that changes to the drawings do not interrupt the music */
export function startMusic(player) {
  let name = "village", position = 0, instrument = 0;
  /** `part` is 0 for the note, 1 for the instrument and 2 for the volume. `anchor` is the other corner of the selection. */
  let cursor = { row: 0, channel: 0, part: 0 }, anchor = null, clipboard = null;
  let cells = [], playing = false;

  const song = () => studio.theme.songs.get(name);
  const pattern = () => song().patterns[song().order[position]];

  function edit(change, label) {
    studio.edit((t) => {
      const next = structuredClone(t.songs.get(name));
      change(next);
      t.songs.set(name, next);
    }, label);
  }
  const editPattern = (change, label) => edit((s) => change(s.patterns[s.order[position]]), label);

  // MARK: Sound

  let audio, until = 0, places = [];

  function wake() {
    audio ??= new AudioContext({ sampleRate: SAMPLE_RATE });
    if (audio.state === "suspended") audio.resume();
  }
  function sendSong() {
    const problem = textAt(player, player.loadSong(giveText(player, writeSong(song()))));
    if (problem) say(`This song cannot be played: ${problem}`, true);
  }
  // Not tied to drawing, so that it goes on in a hidden tab. Browsers slow that down to once a second, though.
  function pump() {
    if (audio?.state !== "running") return;
    const lead = document.hidden ? 1.2 : LEAD;
    if (until < audio.currentTime) until = audio.currentTime + 0.01;
    while (until < audio.currentTime + lead) {
      const pointer = player.songAudio(CHUNK), buffer = new AudioBuffer({ length: CHUNK, sampleRate: SAMPLE_RATE });
      buffer.copyToChannel(new Float32Array(player.memory.buffer, pointer, CHUNK), 0);
      const source = new AudioBufferSourceNode(audio, { buffer });
      source.connect(audio.destination);
      source.start(until);
      places.push([until, player.songPlace()]);
      until += CHUNK / SAMPLE_RATE;
    }
  }
  function play(looping) {
    wake();
    sendSong();
    player.playSong(position, looping ? 0 : cursor.row, looping ? 1 : 0);
    playing = true;
    buttons();
  }
  function stop() {
    player.stopSong();
    playing = false;
    places = [];
    mark(-1);
    buttons();
  }
  function sound(note, which = instrument) {
    wake();
    player.playNote(note, which);
  }

  /** Shows the row that can be heard now, which is a little behind the one computed last. */
  let marked = -1;
  function mark(place) {
    if (place === marked) return;
    marked = place;
    const { rows } = song(), at = place < 0 ? -1 : Math.floor(place / rows);
    [...$("order").children].forEach((b, i) => b.classList.toggle("playing", i === at));
    const here = at >= 0 && song().order[at] === song().order[position] ? place % rows : -1;
    cells.forEach((r, i) => r.line.classList.toggle("playing", i === here));
  }
  function follow() {
    if (playing && audio) {
      let now;
      while (places.length && places[0][0] <= audio.currentTime) now = places.shift()[1];
      if (now !== undefined) mark(now);
    }
    requestAnimationFrame(follow);
  }

  // MARK: The pattern

  function build() {
    const { rows } = song();
    cells = Array.from({ length: rows }, (_, row) => {
      const tds = Array.from({ length: CHANNELS }, (_, channel) => {
        const parts = [0, 1, 2].map((part) => element("span", { dataset: { row, channel, part } }));
        return { td: element("td", { dataset: { row, channel, part: 0 } }, parts[0], " ", parts[1], " ", parts[2]), parts };
      });
      const line = element("tr", { className: row % 4 === 0 ? "beat" : "" }, element("th", { textContent: row + 1 }), ...tds.map((x) => x.td));
      return { line, tds };
    });
    $("pattern").replaceChildren(element("tr", {}, element("th"), ...Array.from({ length: CHANNELS }, (_, i) => element("th", { textContent: i + 1 }))),
      ...cells.map((r) => r.line));
    marked = -1;
  }

  const selection = () => {
    const a = anchor ?? cursor;
    return { top: Math.min(a.row, cursor.row), bottom: Math.max(a.row, cursor.row), left: Math.min(a.channel, cursor.channel), right: Math.max(a.channel, cursor.channel) };
  };

  function drawPattern() {
    const p = pattern(), s = selection();
    if (cells.length !== song().rows) build();
    cells.forEach(({ tds }, row) => tds.forEach(({ td, parts }, channel) => {
      const cell = p[row][channel];
      const texts = cell === OFF ? ["off", " ", " "] : isNote(cell) ? [cell.slice(0, 3), cell[3], cell[4] === "." ? "F" : cell[4]] : ["···", "·", "·"];
      td.className = `${isNote(cell) || cell === OFF ? "" : "empty"}${anchor && row >= s.top && row <= s.bottom && channel >= s.left && channel <= s.right ? " selected" : ""}`;
      parts.forEach((span, part) => {
        span.textContent = texts[part];
        span.className = cursor.row === row && cursor.channel === channel && cursor.part === part ? "cursor" : "";
      });
    }));
  }

  function go(row, channel, part, selecting) {
    if (selecting) anchor ??= { ...cursor }; else anchor = null;
    const { rows } = song();
    cursor = { row: selecting ? clamp(row, 0, rows - 1) : (row + rows) % rows, channel: clamp(channel, 0, CHANNELS - 1), part };
    drawPattern();
    cells[cursor.row].line.scrollIntoView({ block: "nearest" });
  }
  const down = () => go(cursor.row + Number($("step").value), cursor.channel, cursor.part);

  function eachSelected(p, change) {
    const s = selection();
    for (let r = s.top; r <= s.bottom; r++) for (let c = s.left; c <= s.right; c++) p[r][c] = change(p[r][c]);
  }
  const clear = () => editPattern((p) => eachSelected(p, () => EMPTY));
  const transpose = (by) => editPattern((p) => eachSelected(p, (cell) => {
    // Octaves 0 to 9, which are the notes 12 to 131.
    const n = isNote(cell) ? midi(cell) + by : 0;
    return n >= 12 && n <= 131 ? noteName(n) + cell.slice(3) : cell;
  }));
  function copy() {
    const s = selection();
    clipboard = pattern().slice(s.top, s.bottom + 1).map((r) => r.slice(s.left, s.right + 1));
  }

  function type(e) {
    const { row, channel, part } = cursor, cell = pattern()[row][channel];
    const put = (text) => { editPattern((p) => { p[row][channel] = text; }); down(); };
    if (part === 0) {
      if (e.code === "Digit1") return put(OFF), true;
      if (!(e.code in PIANO)) return false;
      const note = clamp((Number($("octave").value) + 1) * 12 + PIANO[e.code], 12, 131);
      put(`${noteName(note)}${HEX[instrument + 1]}${isNote(cell) ? cell[4] : "."}`);
      sound(note);
      return true;
    }
    const digit = HEX.indexOf(e.key.toUpperCase());
    if (e.key.length !== 1 || digit < 0) return false;
    if (!isNote(cell)) return true;
    if (part === 1) {
      if (digit > 0 && digit <= song().instruments.length) put(cell.slice(0, 3) + HEX[digit] + cell[4]);
    } else put(cell.slice(0, 4) + (digit === 15 ? "." : HEX[digit]));
    return true;
  }

  function onKey(e) {
    const { row, channel, part } = cursor, column = channel * 3 + part;
    const step = (by) => { const c = clamp(column + by, 0, CHANNELS * 3 - 1); go(row, Math.floor(c / 3), c % 3); };
    if (e.ctrlKey || e.metaKey) {
      const key = e.key.toLowerCase();
      if (key === "c") copy();
      else if (key === "x") { copy(); clear(); } else if (key === "v" && clipboard) {
        editPattern((p) => clipboard.forEach((r, y) => r.forEach((cell, x) => { if (p[row + y] && channel + x < CHANNELS) p[row + y][channel + x] = cell; })));
      } else if (key === "a") { anchor = { row: 0, channel: 0 }; go(song().rows - 1, CHANNELS - 1, 0, true); } else if (e.key === "ArrowUp") transpose(1);
      else if (e.key === "ArrowDown") transpose(-1);
      else return;
    } else if (e.altKey) return;
    else if (e.key === "ArrowUp") go(row - 1, channel, part, e.shiftKey);
    else if (e.key === "ArrowDown") go(row + 1, channel, part, e.shiftKey);
    else if (e.key === "ArrowLeft") { if (e.shiftKey) go(row, channel - 1, part, true); else step(-1); } else if (e.key === "ArrowRight") {
      if (e.shiftKey) go(row, channel + 1, part, true); else step(1);
    } else if (e.key === "Home") go(0, channel, part);
    else if (e.key === "End") go(song().rows - 1, channel, part);
    else if (e.key === "PageUp") go(Math.max(0, row - 4), channel, part);
    else if (e.key === "PageDown") go(Math.min(song().rows - 1, row + 4), channel, part);
    else if (e.key === "Escape") go(row, channel, part);
    else if (e.key === "Delete" || e.key === "Backspace") { const many = anchor; clear(); if (!many) down(); } else if (!type(e)) return;
    e.preventDefault();
  }
  $("pattern").addEventListener("keydown", onKey);
  let dragging = false;
  $("pattern").addEventListener("pointerdown", (e) => {
    const { row, channel, part } = e.target.dataset;
    if (row === undefined) return;
    dragging = true;
    go(Number(row), Number(channel), Number(part), e.shiftKey);
  });
  $("pattern").addEventListener("pointerover", (e) => {
    const { row, channel } = e.target.dataset;
    if (dragging && row !== undefined && (Number(row) !== cursor.row || Number(channel) !== cursor.channel)) go(Number(row), Number(channel), 0, true);
  });
  addEventListener("pointerup", () => { dragging = false; });

  addEventListener("keydown", (e) => {
    if (studio.tab !== "music" || typing(e) || e.target.matches("button, a") || e.ctrlKey || e.metaKey || e.altKey) return;
    if (e.key !== " " && e.key !== "Enter") return;
    e.preventDefault();
    if (e.repeat) return;
    if (e.key === "Enter") play(true); else if (playing) stop(); else play(false);
  });

  // MARK: The song

  function drawSong() {
    const s = song();
    position = Math.min(position, s.order.length - 1);
    cursor.row = Math.min(cursor.row, s.rows - 1);
    if (anchor) anchor.row = Math.min(anchor.row, s.rows - 1);
    instrument = Math.min(instrument, s.instruments.length - 1);
    for (const b of $("songs").children) b.ariaPressed = String(b.dataset.song === name);
    for (const key of ["bpm", "rows"]) if (document.activeElement !== $(key)) $(key).value = s[key];
    $("order").replaceChildren(...s.order.map((p, i) => element("button", { textContent: p + 1, ariaPressed: String(i === position), title: `Place ${i + 1}: pattern ${p + 1}`,
      onclick: () => { position = i; anchor = null; drawSong(); } })));
    $("which").replaceChildren(...s.patterns.map((_, i) => element("option", { value: i, textContent: i + 1, selected: i === s.order[position] })));
    $("originalSong").disabled = writeSong(s) === writeSong(studio.base.songs.get(name));
    buttons();
    drawPattern();
    drawInstruments();
    const now = marked;
    marked = -2;
    mark(now);
  }
  function buttons() {
    const s = song();
    $("stop").disabled = !playing;
    $("remove").disabled = s.order.length < 2;
    $("again").disabled = s.order.length >= MAX_ORDER;
    $("duplicate").disabled = $("blank").disabled = s.patterns.length >= MAX_PATTERNS || s.order.length >= MAX_ORDER;
  }

  for (const n of SONGS) {
    $("songs").append(element("button", { dataset: { song: n }, textContent: n.endsWith("-day") ? "by day" : n[0].toUpperCase() + n.slice(1), title: `Plays ${whenOf(n)}`, onclick: () => {
      const was = playing;
      stop();
      name = n;
      position = 0;
      anchor = null;
      cursor = { row: 0, channel: 0, part: 0 };
      drawSong();
      sendSong();
      if (was) play(false);
    } }));
  }
  $("playSong").addEventListener("click", () => play(false));
  $("playPattern").addEventListener("click", () => play(true));
  $("stop").addEventListener("click", stop);
  $("bpm").addEventListener("change", (e) => edit((s) => { s.bpm = clamp(Math.round(Number(e.target.value)) || s.bpm, 30, 300); e.target.value = s.bpm; }));
  $("rows").addEventListener("change", (e) => edit((s) => {
    s.rows = clamp(Math.round(Number(e.target.value)) || s.rows, 4, 64);
    e.target.value = s.rows;
    s.patterns = s.patterns.map((p) => [...p, ...emptyPattern(s.rows)].slice(0, s.rows));
  }));
  $("originalSong").addEventListener("click", () => studio.edit((t) => t.songs.set(name, studio.base.songs.get(name))));
  /** Puts a pattern after this place and goes there. */
  const insert = (s, p) => s.order.splice(++position, 0, p);
  $("again").addEventListener("click", () => edit((s) => insert(s, s.order[position])));
  $("duplicate").addEventListener("click", () => edit((s) => insert(s, s.patterns.push(structuredClone(s.patterns[s.order[position]])) - 1)));
  $("blank").addEventListener("click", () => edit((s) => insert(s, s.patterns.push(emptyPattern(s.rows)) - 1)));
  $("which").addEventListener("change", (e) => edit((s) => { s.order[position] = Number(e.target.value); }));
  $("remove").addEventListener("click", () => edit((s) => { s.order.splice(position, 1); position = Math.max(0, position - 1); }));

  // MARK: Instruments

  const isUsed = (s, i) => s.patterns.some((p) => p.some((r) => r.some((c) => isNote(c) && HEX.indexOf(c[3]) === i + 1)));

  function drawInstruments() {
    const s = song(), i = s.instruments[instrument];
    $("instruments").replaceChildren(...s.instruments.map((x, k) => element("button", { textContent: `${HEX[k + 1]}  ${x.name.replaceAll("_", " ")}`, ariaPressed: String(k === instrument),
      onclick: () => { instrument = k; drawInstruments(); sound(60, k); } })));
    $("addInstrument").disabled = s.instruments.length >= MAX_INSTRUMENTS;
    $("removeInstrument").disabled = !i || s.instruments.length < 2 || isUsed(s, instrument);
    $("removeInstrument").title = i && isUsed(s, instrument) ? "Notes in this song use it" : "";
    // Leave a field alone while someone is in it.
    if ($("instrument").contains(document.activeElement) && $("instrument").dataset.shown === `${name} ${instrument} ${i?.ms > 0}`) return;
    $("instrument").dataset.shown = `${name} ${instrument} ${i?.ms > 0}`;
    if (!i) return $("instrument").replaceChildren();
    const set = (key, value) => {
      edit((x) => { x.instruments[instrument][key] = value; }, `instrument ${key}`);
      sound(60);
    };
    const field = ([key, label, low, high, title]) => {
      const input = element("input", { type: "number", min: low, max: high, value: i[key] });
      input.addEventListener("change", () => { input.value = clamp(Math.round(Number(input.value)) || 0, low, high); set(key, Number(input.value)); });
      return element("label", { title }, label, input);
    };
    const title = element("input", { value: i.name.replaceAll("_", " "), maxLength: 20 });
    title.addEventListener("change", () => set("name", title.value.trim().replace(/\s+/g, "_") || "Instrument"));
    const wave = element("select", {}, ...Object.entries(WAVES).map(([value, text]) => element("option", { value, textContent: text, selected: value === i.wave })));
    wave.addEventListener("change", () => set("wave", wave.value));
    const kind = element("select", { title: "A drum sounds the same whatever the note, and slides from one frequency to another" },
      element("option", { value: "", textContent: "Plays notes" }), element("option", { value: "drum", textContent: "Is a drum", selected: i.ms > 0 }));
    kind.addEventListener("change", () => {
      edit((x) => Object.assign(x.instruments[instrument], kind.value ? { from: 200, to: 50, ms: 120, attack: 1 } : { from: 0, to: 0, ms: 0 }));
      sound(60);
    });
    $("instrument").replaceChildren(element("label", {}, "Name", title), element("label", {}, "Wave", wave), element("label", {}, "Kind", kind),
      ...[...SETTINGS, ...(i.ms > 0 ? DRUM_SETTINGS : NOTE_SETTINGS)].map(field));
  }
  $("addInstrument").addEventListener("click", () => edit((s) => { instrument = s.instruments.push(newInstrument("New")) - 1; }));
  $("removeInstrument").addEventListener("click", () => edit((s) => {
    s.instruments.splice(instrument, 1);
    // The ones after it move up, and their notes with them.
    s.patterns = s.patterns.map((p) => p.map((r) => r.map((c) => {
      const k = HEX.indexOf(c[3]);
      return isNote(c) && k > instrument + 1 ? c.slice(0, 3) + HEX[k - 1] + c[4] : c;
    })));
  }));

  player.stopSong();
  drawSong();
  sendSong();
  let last = song();
  studio.onEdit.push(() => {
    if (song() === last) return;
    last = song();
    drawSong();
    sendSong();
  });
  studio.onTab.push(() => {
    if (studio.tab === "music") { drawSong(); $("pattern").focus({ preventScroll: true }); } else if (playing) stop();
  });
  setInterval(pump, 20);
  requestAnimationFrame(follow);
}
