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

// What a key does is up to the game, which lets the player change it. It knows keys by their place, with the numbers they have in USB.
const KEYS = { Enter: 40, Escape: 41, Backspace: 42, Tab: 43, Space: 44, Minus: 45, Equal: 46, BracketLeft: 47, BracketRight: 48, Backslash: 49, Semicolon: 51,
  Quote: 52, Backquote: 53, Comma: 54, Period: 55, Slash: 56, CapsLock: 57, Insert: 73, Home: 74, PageUp: 75, Delete: 76, End: 77, PageDown: 78,
  ArrowRight: 79, ArrowLeft: 80, ArrowDown: 81, ArrowUp: 82, NumpadDivide: 84, NumpadMultiply: 85, NumpadSubtract: 86, NumpadAdd: 87, NumpadEnter: 88,
  Numpad0: 98, NumpadDecimal: 99, IntlBackslash: 100, ShiftLeft: 225, ShiftRight: 229 };
for (let i = 0; i < 26; i++) KEYS[`Key${String.fromCharCode(65 + i)}`] = 4 + i;
for (let i = 1; i <= 9; i++) [KEYS[`Digit${i}`], KEYS[`Numpad${i}`]] = [29 + i, 88 + i];
KEYS.Digit0 = 39;
/** Which `PadButton` each button of a standard gamepad is. */
const PAD = [0, 1, 2, 3, 9, 10, 15, 16, 4, 6, 7, 8, 11, 12, 13, 14];
/** Where the cross begins, which other gamepads have somewhere else. */
const CROSS = 12;
// Raw values of `Buttons` in Input.swift.
const TOUCH_BUTTONS = { attack: 1, roll: 2, interact: 4, map: 8, pause: 16, drink: 64 };
// As in `Controls.Kind`. A device without a mouse starts with the screen.
const KEYBOARD = 0, TOUCH = 2;
const firstControls = matchMedia("(hover: none) and (pointer: coarse)").matches ? TOUCH : KEYBOARD;

/**
 * @param {() => void} act does what the game asks for. Browsers only fill the screen right after a key or a click.
 */
function listen(game, act) {
  addEventListener("keydown", (e) => {
    startAudio();
    if (e.metaKey || e.ctrlKey || e.altKey) return;
    const code = KEYS[e.code];
    if (!code) return;
    if (!e.shiftKey && [...e.key].length === 1) game.labelKey(code, e.key.codePointAt(0));
    // Pressing it again while it is held changes nothing.
    if (game.pressKey(code)) e.preventDefault();
    act();
  });
  addEventListener("keyup", (e) => { if (KEYS[e.code]) game.releaseKey(KEYS[e.code]); });
  addEventListener("blur", () => game.releaseKeys());
  addEventListener("pointerdown", () => startAudio());
  addEventListener("pointerdown", (e) => { if (e.pointerType === "touch") game.touched(); }, true);
  // On a touch screen, only this one counts as a click.
  addEventListener("pointerup", () => startAudio());
  addEventListener("touchend", () => startAudio());
  // Not every browser knows what is printed on the keys before they are pressed.
  navigator.keyboard?.getLayoutMap?.().then((map) => {
    for (const [name, label] of map) if (KEYS[name] && [...label].length === 1) game.labelKey(KEYS[name], label.codePointAt(0));
  }).catch(() => {});
}

/** The gamepads whose buttons the browser knows, or else one that has enough of them. Most of those have the usual layout too. */
function findPads() {
  const pads = [...navigator.getGamepads?.() ?? []].filter((p) => p?.connected), known = pads.filter((p) => p.mapping === "standard");
  return known.length ? known : pads.filter((p) => p.axes.length >= 2 && p.buttons.length >= 10).slice(0, 1);
}

let padsBefore = new Map();

function readPads(game) {
  const pads = new Map();
  for (const p of findPads()) {
    let buttons = 0;
    p.buttons.forEach((b, i) => { if (b.pressed && i < (p.mapping === "standard" ? PAD.length : CROSS)) buttons |= 1 << PAD[i]; });
    game.pad(p.index, buttons, p.axes[0] ?? 0, p.axes[1] ?? 0);
    if (buttons & ~(padsBefore.get(p.index) ?? 0)) askForSound(game);
    pads.set(p.index, buttons);
  }
  for (const id of padsBefore.keys()) if (!pads.has(id)) game.removePad(id);
  padsBefore = pads;
}

function readThumbs(game, touch) {
  const { move, held } = touch.read();
  game.thumbs(...move, [...held].reduce((sum, name) => sum | TOUCH_BUTTONS[name], 0));
}

// MARK: Sound

let audio, queuedUntil = 0;

/** Browsers only allow sound after a key press or click. */
function startAudio() {
  audio ??= new AudioContext({ sampleRate: SAMPLE_RATE });
  // An iPhone also interrupts it, such as for a call.
  if (audio.state !== "running") audio.resume();
}

let asked = false;

/** Some browsers do not count a gamepad, so somebody who only uses that would never hear anything. */
function askForSound(game) {
  if (asked || game.muted() || audio?.state === "running") return;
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
    source.connect(audio.destination);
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
  if (looks & TRIANGLES) {
    const picture = scene.draw(blend, canvas.width, canvas.height, scale);
    // Game pixels stay sharp, but this would get steps.
    screen.imageSmoothingEnabled = true;
    screen.drawImage(picture, 0, 0, canvas.width, canvas.height);
    screen.imageSmoothingEnabled = false;
  }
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

/** Where the browser keeps a file of the game, such as "save.txt". */
const placeOf = (name) => `emberwick-${name.replace(/\.txt$/, "")}`;

function giveFiles(game) {
  for (let i = 0; i < game.fileCount(); i++) {
    let text = "";
    try { text = localStorage.getItem(placeOf(textAt(game, game.fileName(i)))) ?? ""; } catch { /* Then there is nothing. */ }
    game.giveFile(giveText(game, text));
  }
}

/** Some browsers refuse, such as in private windows. */
function canSave() {
  try {
    localStorage.setItem("emberwick-save-test", "1");
    localStorage.removeItem("emberwick-save-test");
    return true;
  } catch { return false; }
}

function keepFiles(game, now) {
  for (let i = game.takeFile(now ? 1 : 0); i >= 0; i = game.takeFile(0)) {
    const text = textAt(game, game.fileText());
    try {
      const place = placeOf(textAt(game, game.fileName(i)));
      if (text) localStorage.setItem(place, text);
      else localStorage.removeItem(place);
      game.keptFile(1);
    } catch (error) {
      console.warn("Cannot save the game.", error);
      game.keptFile(0);
    }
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
  const seed = Number.parseInt(options.get("seed") ?? "", 10), chosen = Number.isFinite(seed);
  const size = Number.parseInt(options.get("size") ?? "", 10) || 0;
  const demo = options.has("demo");
  /** Why there is only pixel art, if that is so. */
  let no3D = "";
  giveFiles(game);
  game.start(chosen ? seed : 1 + Math.floor(Math.random() * 999_999), chosen ? 1 : 0, size, demo ? 1 : 0, options.has("cheats") ? 1 : 0, firstControls);
  // The autopilot's journeys are not worth keeping, and must not replace the player's.
  game.keptFile(!demo && canSave() ? 1 : 0);
  game.fillsScreen(document.fullscreenEnabled ? 1 : 0);
  game.offerLooks(options.has("3d") ? 1 : 0);
  message.hidden = true;

  // Closing the tab or switching to another app may be the last that is heard of the player.
  document.addEventListener("visibilitychange", () => { if (document.hidden) keepFiles(game, true); });

  let layers, scale, fitted = "", scene, shown = 0;
  /** From a place on the page to a pixel of the game. */
  const pixelAt = (x, y) => {
    const r = canvas.getBoundingClientRect(), pixel = r.width * scale / canvas.width;
    return [Math.floor((x - r.x) / pixel), Math.floor((y - r.y) / pixel)];
  };
  const touch = openTouch(document.getElementById("touch"), (x, y) => game.tap(...pixelAt(x, y)), (name) => {
    if (name === "look") game.tapLook();
    else if (name === "full") say("To fill the screen, tap Share and then Add to Home Screen, and open the game from there. It keeps its own journeys, so these stay here.");
    else game.tapButton(TOUCH_BUTTONS[name]);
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
  const fillScreen = () => {
    if (document.fullscreenElement) document.exitFullscreen();
    else document.documentElement.requestFullscreen?.().catch(() => {});
  };
  /** The triangles did not work so far, but may by now, such as after the graphics card was reset. */
  const try3D = () => {
    startScene();
    if (scene) {
      game.offerLowPoly();
      hush();
    } else say(`Low-poly 3D does not work here: ${no3D}.`);
  };
  const LOOK = 1, FULLSCREEN = 2;
  const act = () => {
    for (let r = game.takeRequest(); r; r = game.takeRequest()) {
      if (r === LOOK) try3D();
      else if (r === FULLSCREEN) fillScreen();
    }
  };
  listen(game, act);
  // Fingers have `touch`.
  addEventListener("pointermove", (e) => { if (e.pointerType !== "touch" && game.takesClicks()) game.point(...pixelAt(e.clientX, e.clientY)); });
  addEventListener("pointerdown", (e) => { if (e.pointerType !== "touch" && e.button === 0 && game.takesClicks()) game.tap(...pixelAt(e.clientX, e.clientY)); });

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
        readPads(game);
        readThumbs(game, touch);
        game.step();
        stepped = true;
      }
      act();
      keepFiles(game, false);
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
      if (game.looks() & TRIANGLES) {
        if (!scene) startScene();
        else if (!scene.works()) {
          scene = undefined;
          no3D = "the browser has stopped it";
          console.warn(`No low-poly 3D: ${no3D}`);
          if (game.lowPoly()) say("The browser has stopped low-poly 3D. Change the look again to try once more.");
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
      touch.show(game.uses() === TOUCH && !demo, { playing: needs & 1, target: needs & 2, potions: needs & 4 }, canvas.getBoundingClientRect().width * scale / canvas.width);
      requestAnimationFrame(frame);
    } catch (error) {
      fail(error);
    }
  };
  requestAnimationFrame(frame);
} catch (error) {
  fail(error);
}
