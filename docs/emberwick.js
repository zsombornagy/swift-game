// The browser's counterpart to the SDL layer: canvas, keyboard, gamepad, touch, audio.
// The game itself is Swift, compiled to emberwick.wasm by scripts/build-web.sh.
//
//   ?seed=1234   play that island instead of a random one
//   ?size=112    a smaller map, in tiles (112 to 512, usually 512)
//   ?3d          start in low-poly 3D instead of pixel art. V changes back and forth
//   ?demo        let the autopilot play
//   ?cheats      number keys jump around the game; the pause screen lists them
//   ?theme=NAME  another look and other music, from themes/. Several, with commas between them, are layered.
//                "draft" is whatever this browser has open in the studio

import { giveText, load, textAt } from "./load.js";
import { openScene } from "./lowpoly.js";
import { readThemes } from "./theme.js";
import { openTouch } from "./touch.js";

const STEP = 1 / 60;
const SAMPLE_RATE = 44100;
const AUDIO_CHUNK = 1024;
const AUDIO_LEAD = 0.08;
// The smallest view, as in Game.swift.
const MIN_WIDTH = 384, MIN_HEIGHT = 216;

const canvas = document.getElementById("game");
const screen = canvas.getContext("2d", { alpha: false });
const message = document.getElementById("message");

// MARK: Input

// Raw values of `Buttons` in Input.swift.
const ATTACK = 1, ROLL = 2, INTERACT = 4, MAP = 8, PAUSE = 16, CONFIRM = 32, DRINK = 64;
const KEYS = {
  KeyJ: ATTACK, Space: ATTACK, KeyX: ATTACK,
  KeyK: ROLL, ShiftLeft: ROLL, KeyC: ROLL,
  KeyE: INTERACT, KeyQ: DRINK, KeyM: MAP, Tab: MAP, Escape: PAUSE, KeyP: PAUSE, Enter: CONFIRM,
};
const MOVES = {
  KeyA: [-1, 0], ArrowLeft: [-1, 0], KeyD: [1, 0], ArrowRight: [1, 0],
  KeyW: [0, -1], ArrowUp: [0, -1], KeyS: [0, 1], ArrowDown: [0, 1],
};
const PAD = { 0: INTERACT, 1: ROLL, 2: ATTACK, 3: DRINK, 8: MAP, 9: PAUSE };
const PAD_MOVES = { 12: [0, -1], 13: [0, 1], 14: [-1, 0], 15: [1, 0] };
const TOUCH_BUTTONS = { attack: ATTACK, roll: ROLL, interact: INTERACT, drink: DRINK, map: MAP, pause: PAUSE };
const PAD_LOOK = 5; // the right shoulder button

const down = new Set();
let tapped = 0; // presses since the last step, so that a quick tap is never lost
let muted = false;
let swaps = false; // the key that changes the look went down
// What was touched last, as in `Game.Controls`. A device without a mouse starts with the screen.
const KEYBOARD = 0, PAD_BUTTONS = 1, TOUCH = 2;
let controls = matchMedia("(hover: none) and (pointer: coarse)").matches ? TOUCH : KEYBOARD;
let touch; // the buttons on the screen
let padHeld = new Set(); // buttons of the gamepad in the last step

addEventListener("keydown", (e) => {
  startAudio();
  if (e.metaKey || e.ctrlKey || e.altKey) return;
  if (e.code in KEYS || e.code in MOVES) e.preventDefault();
  if (e.repeat) return;
  controls = KEYBOARD;
  down.add(e.code);
  tapped |= KEYS[e.code] ?? 0;
  if (e.code === "KeyN") { muted = !muted; if (volume) volume.gain.value = muted ? 0 : 1; }
  if (e.code === "KeyV") swaps = !swaps;
  if (e.code === "KeyF") {
    if (document.fullscreenElement) document.exitFullscreen();
    else document.documentElement.requestFullscreen?.().catch(() => {});
  }
});
addEventListener("keyup", (e) => down.delete(e.code));
addEventListener("blur", () => down.clear());
addEventListener("pointerdown", () => startAudio());
addEventListener("pointerdown", (e) => { if (e.pointerType === "touch") controls = TOUCH; }, true);
// On a touch screen, only this one counts as a click.
addEventListener("pointerup", () => startAudio());
addEventListener("touchend", () => startAudio());

/** A gamepad whose buttons the browser knows, or else one that has enough of them. Most of those have the usual layout too. */
function findPad() {
  const pads = [...navigator.getGamepads?.() ?? []].filter((p) => p?.connected);
  return pads.find((p) => p.mapping === "standard") ?? pads.find((p) => p.axes.length >= 2 && p.buttons.length >= 10);
}

function readInput() {
  let x = 0, y = 0, held = tapped;
  tapped = 0;
  for (const code of down) {
    held |= KEYS[code] ?? 0;
    const move = MOVES[code];
    if (move) { x += move[0]; y += move[1]; }
  }
  x = Math.sign(x);
  y = Math.sign(y);
  const pad = findPad(), pressed = new Set();
  if (pad) {
    if (Math.hypot(pad.axes[0], pad.axes[1]) > 0.25) {
      [x, y] = pad.axes;
      controls = PAD_BUTTONS;
    }
    pad.buttons.forEach((b, i) => { if (b.pressed) pressed.add(i); });
    for (const [button, bit] of Object.entries(PAD)) if (pressed.has(Number(button))) held |= bit;
    if (pad.mapping === "standard") {
      const moves = Object.entries(PAD_MOVES).filter(([button]) => pressed.has(Number(button)));
      if (moves.length) [x, y] = [0, 1].map((k) => moves.reduce((sum, [, move]) => sum + move[k], 0));
    }
    if ([...pressed].some((b) => !padHeld.has(b))) {
      controls = PAD_BUTTONS;
      askForSound();
    }
    if (pressed.has(PAD_LOOK) && !padHeld.has(PAD_LOOK)) swaps = !swaps;
  }
  padHeld = pressed;
  const thumbs = touch.read();
  if (thumbs.move.some((v) => v)) [x, y] = thumbs.move;
  for (const name of thumbs.held) held |= TOUCH_BUTTONS[name];
  return [x, y, held];
}

// MARK: Sound

let audio, volume, queuedUntil = 0;

/** Browsers only allow sound after a key press or click. */
function startAudio() {
  if (!audio) {
    audio = new AudioContext({ sampleRate: SAMPLE_RATE });
    volume = new GainNode(audio, { gain: muted ? 0 : 1 });
    volume.connect(audio.destination);
  }
  // An iPhone also interrupts it, such as for a call.
  if (audio.state !== "running") audio.resume();
}

let asked = false;

/** Some browsers do not count a gamepad, so somebody who only uses that would never hear anything. */
function askForSound() {
  if (asked || muted || audio?.state === "running") return;
  asked = true;
  startAudio();
  setTimeout(() => {
    if (audio.state === "running") return;
    say("Click or tap the page once to turn on the sound.");
    audio.addEventListener("statechange", () => { if (audio.state === "running") hush(); }, { once: true });
  }, 500);
}

function pumpAudio(game) {
  const running = audio?.state === "running";
  game.collectSounds(running ? 1 : 0);
  if (!running) return;
  // After a stall, pick up from now instead of rushing to catch up.
  const now = Math.ceil((audio.currentTime + 0.01) * SAMPLE_RATE);
  if (queuedUntil < now) queuedUntil = now;
  while (queuedUntil < (audio.currentTime + AUDIO_LEAD) * SAMPLE_RATE) {
    const pointer = game.audio(AUDIO_CHUNK);
    const buffer = new AudioBuffer({ length: AUDIO_CHUNK, sampleRate: SAMPLE_RATE });
    buffer.copyToChannel(new Float32Array(game.memory.buffer, pointer, AUDIO_CHUNK), 0);
    const source = new AudioBufferSourceNode(audio, { buffer });
    source.connect(volume);
    source.start(queuedUntil / SAMPLE_RATE);
    queuedUntil += AUDIO_CHUNK;
  }
}

// MARK: Drawing

/** What `looks` of the game says to draw, added up. */
const PIXELS = 1, TRIANGLES = 2;

function makeLayers(game) {
  const view = [game.viewWidth(), game.viewHeight()], layer = [game.layerWidth(), game.layerHeight()];
  return [layer, layer, layer, view].map(([width, height]) => {
    const surface = Object.assign(document.createElement("canvas"), { width, height });
    return { surface, context: surface.getContext("2d"), width, height };
  });
}

function upload(game, layers) {
  let pointer = game.render();
  for (const { context, width, height } of layers) {
    const bytes = width * height * 4;
    context.putImageData(new ImageData(new Uint8ClampedArray(game.memory.buffer, pointer, bytes), width, height), 0, 0);
    pointer += bytes;
  }
}

/** The window in physical pixels. */
function windowSize() {
  const ratio = devicePixelRatio || 1;
  return [Math.round(innerWidth * ratio), Math.round(innerHeight * ratio)];
}

/** Keeps hearts and embers out of the round corners of a phone, and from under its camera. */
function keepClear(game, scale) {
  const r = canvas.getBoundingClientRect(), pixel = r.width * scale / canvas.width;
  const style = getComputedStyle(document.getElementById("touch"));
  const hidden = (side, outside) => Math.ceil(Math.max(0, Number.parseFloat(style[side]) - outside) / pixel);
  game.keepClear(hidden("paddingLeft", r.left), hidden("paddingRight", innerWidth - r.right), hidden("paddingTop", r.top));
}

/** Sizes the canvas to the window. */
function fitCanvas(layers, scale) {
  const { width, height } = layers[3];
  const ratio = devicePixelRatio || 1;
  const [windowWidth, windowHeight] = windowSize();
  // A window smaller than the game shrinks it to fit. Otherwise the last game
  // pixel may reach past the edge of the window, and is cut off there.
  const shrink = Math.min(1, windowWidth / MIN_WIDTH, windowHeight / MIN_HEIGHT);
  const w = shrink < 1 ? width * scale : Math.min(width * scale, windowWidth);
  const h = shrink < 1 ? height * scale : Math.min(height * scale, windowHeight);
  if (canvas.width !== w || canvas.height !== h) {
    canvas.width = w;
    canvas.height = h;
  }
  canvas.style.width = `${(w * shrink) / ratio}px`;
  canvas.style.height = `${(h * shrink) / ratio}px`;
  screen.imageSmoothingEnabled = false;
}

function uploadInterface(game, layers) {
  const { context, width, height } = layers[3], pointer = game.renderInterface();
  context.putImageData(new ImageData(new Uint8ClampedArray(game.memory.buffer, pointer, width * height * 4), width, height), 0, 0);
}

/** Whatever there is to see: one look or the other, or both with a seam between them, and the interface on top. */
function present(game, scene, layers, scale, blend) {
  fitCanvas(layers, scale);
  const looks = game.looks(), view = layers[3], height = view.height * scale;
  if (looks & TRIANGLES) screen.drawImage(scene.draw(blend, canvas.width, canvas.height, scale), 0, 0);
  if (looks & PIXELS) {
    const [worldX, worldY, playerX, playerY] = new Float32Array(game.memory.buffer, game.offsets(blend, scale), 4);
    const places = [[worldX, worldY], [playerX, playerY], [worldX, worldY]];
    screen.save();
    if (looks & TRIANGLES) {
      screen.beginPath();
      for (const [x, y] of [[0, 0], [game.seamTop() * scale, 0], [game.seamBottom() * scale, height], [0, height]]) screen.lineTo(x, y);
      screen.clip();
    }
    places.forEach(([x, y], i) => {
      const l = layers[i];
      screen.drawImage(l.surface, x, y, l.width * scale, l.height * scale);
    });
    screen.restore();
  }
  screen.drawImage(view.surface, 0, 0, view.width * scale, height);
}

// MARK: Saving

const SAVE = "emberwick-save";
/** The look that was chosen last. It belongs to the player and not to the journey, so a new game keeps it. */
const LOOK = "emberwick-look";

function readLook() {
  try { return localStorage.getItem(LOOK); } catch { return null; }
}

function writeLook(game) {
  try { localStorage.setItem(LOOK, game.lowPoly() ? "3d" : "pixels"); } catch { /* Then it starts as pixel art again. */ }
}

function readSave() {
  try { return localStorage.getItem(SAVE) ?? ""; } catch { return ""; }
}

/** Some browsers refuse, such as in private windows. */
function canSave() {
  try {
    localStorage.setItem(`${SAVE}-test`, "1");
    localStorage.removeItem(`${SAVE}-test`);
    return true;
  } catch { return false; }
}

function writeSave(game, now) {
  const text = textAt(game, game.save(now ? 1 : 0));
  if (!text) return;
  try {
    localStorage.setItem(SAVE, text);
    game.savesItself(1);
  } catch (error) {
    console.warn("Cannot save the game.", error);
    game.savesItself(0);
  }
}

// MARK: Main loop

let noteTimer;

/** Tells the player something, for a while. */
function say(text) {
  const note = document.getElementById("note");
  note.textContent = text;
  note.classList.add("shown");
  clearTimeout(noteTimer);
  noteTimer = setTimeout(hush, 10_000);
}

function hush() { document.getElementById("note").classList.remove("shown"); }

function fail(error) {
  console.error(error);
  message.hidden = false;
  if (location.protocol !== "file:") message.textContent = "Emberwick stopped working. Reload the page to start again.";
}

try {
  const options = new URLSearchParams(location.search);
  const problems = [];
  const game = await load(await readThemes(options.get("theme")), problems);
  for (const p of problems) console.warn(`Theme: ${p}`);
  const seed = Number.parseInt(options.get("seed") ?? "", 10);
  const size = Number.parseInt(options.get("size") ?? "", 10) || 0;
  const demo = options.has("demo");
  const startNew = () => game.start(Number.isFinite(seed) ? seed : 1 + Math.floor(Math.random() * 999_999), size, demo ? 1 : 0);
  /** Why there is only pixel art, if that is so. */
  let no3D = "";
  // The autopilot's journeys are not worth keeping, and must not replace the player's.
  const saved = demo ? "" : readSave();
  if (!saved || !game.resume(giveText(game, saved))) startNew();
  if (options.has("cheats")) game.allowCheats();
  game.savesItself(!demo && canSave() ? 1 : 0);
  game.offerLooks(options.has("3d") || !demo && readLook() === "3d" ? 1 : 0);
  message.hidden = true;

  if (options.has("cheats")) {
    addEventListener("keydown", (e) => {
      const digit = /^Digit(\d)$/.exec(e.code);
      if (digit && !e.repeat && !e.metaKey && !e.ctrlKey && !e.altKey) game.cheat(Number(digit[1]));
    });
  }

  // Closing the tab or switching to another app may be the last that is heard of the player.
  document.addEventListener("visibilitychange", () => { if (!demo && document.hidden) writeSave(game, true); });

  let layers, scale, fitted = "", scene, shown = 0;
  touch = openTouch(document.getElementById("touch"), (x, y) => {
    const r = canvas.getBoundingClientRect(), pixel = r.width * scale / canvas.width;
    const button = game.tap(Math.floor((x - r.x) / pixel), Math.floor((y - r.y) / pixel));
    if (button < 0) swaps = !swaps;
    else tapped |= button;
  }, (name) => {
    if (name === "look") swaps = !swaps;
    else if (name === "full") say("To fill the screen, tap Share and then Add to Home Screen, and open the game from there. It keeps its own journey, so this one stays here.");
    else tapped |= TOUCH_BUTTONS[name];
  });
  const startScene = () => {
    try {
      scene = openScene(game);
      no3D = "";
    } catch (error) {
      scene = undefined;
      no3D = error.message;
      console.warn(`No low-poly 3D: ${no3D}`);
    }
  };
  let last = performance.now(), accumulator = STEP;
  const frame = (now) => {
    try {
      // After a stall or a hidden tab, drop time instead of fast-forwarding.
      accumulator = Math.min(accumulator + Math.max(0, now - last) / 1000, STEP * 5);
      game.countFrame(now - last);
      last = now;
      let stepped = false;
      while (accumulator >= STEP) {
        accumulator -= STEP;
        const input = readInput();
        game.useControls(controls);
        game.step(...input);
        stepped = true;
        if (game.wantsNewGame()) {
          startNew();
          if (options.has("cheats")) game.allowCheats();
          game.begin();
          fitted = "";
        }
      }
      if (!demo) writeSave(game, false);
      pumpAudio(game);
      const size = windowSize();
      const resized = fitted !== size.join();
      if (resized) {
        fitted = size.join();
        scale = game.fit(...size);
        layers = makeLayers(game);
        fitCanvas(layers, scale);
        keepClear(game, scale);
      }
      if (swaps) {
        if (no3D) {
          // It may work by now, such as after the graphics card was reset.
          startScene();
          if (scene) {
            game.offerLooks(1);
            hush();
          } else say(`Low-poly 3D does not work here: ${no3D}.`);
        } else game.changeLook();
        // Where there is only pixel art, the choice made before stays as it was.
        if (!demo && !no3D) writeLook(game);
      }
      swaps = false;
      if (game.looks() & TRIANGLES) {
        if (!scene) startScene();
        else if (!scene.works()) {
          scene = undefined;
          no3D = "the browser has stopped it";
          console.warn(`No low-poly 3D: ${no3D}`);
          if (game.lowPoly()) say(`The browser has stopped low-poly 3D. ${["Press V", "Press RB", "Tap the half circle"][controls]} to try again.`);
        }
        // There is still the pixel art.
        if (!scene) {
          game.onlyPixels();
          game.closeScene();
        }
      }
      const looks = game.looks();
      if (stepped || resized || shown !== looks) {
        if (looks & PIXELS) upload(game, layers);
        else uploadInterface(game, layers);
      }
      shown = looks;
      present(game, scene, layers, scale, accumulator / STEP);
      const needs = game.touchState();
      touch.show(controls === TOUCH && !demo, { playing: needs & 1, target: needs & 2, potions: needs & 4 }, canvas.getBoundingClientRect().width * scale / canvas.width);
      requestAnimationFrame(frame);
    } catch (error) {
      fail(error);
    }
  };
  requestAnimationFrame(frame);
} catch (error) {
  fail(error);
}
