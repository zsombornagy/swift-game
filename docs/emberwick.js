// The browser's counterpart to the SDL layer: canvas, keyboard, gamepad, audio.
// The game itself is Swift, compiled to emberwick.wasm by scripts/build-web.sh.
//
//   ?seed=1234   play that island instead of a random one
//   ?demo        let the autopilot play
//   ?cheats      number keys jump around the game; the pause screen lists them

const STEP = 1 / 60;
const SAMPLE_RATE = 44100;
const AUDIO_CHUNK = 1024;
const AUDIO_LEAD = 0.08;

const canvas = document.getElementById("game");
const screen = canvas.getContext("2d", { alpha: false });
const message = document.getElementById("message");

// MARK: Loading

/** The few system calls the Swift runtime may make. There are no files here. */
function systemCalls(memory) {
  const NOT_SUPPORTED = 52;
  const known = {
    random_get(pointer, length) {
      crypto.getRandomValues(new Uint8Array(memory(), pointer, length));
      return 0;
    },
    fd_write(_fd, vectors, count, written) {
      const view = new DataView(memory());
      let text = "", total = 0;
      for (let i = 0; i < count; i++) {
        const start = view.getUint32(vectors + i * 8, true), length = view.getUint32(vectors + i * 8 + 4, true);
        text += new TextDecoder().decode(new Uint8Array(memory(), start, length));
        total += length;
      }
      view.setUint32(written, total, true);
      console.log(text);
      return 0;
    },
    proc_exit(code) { throw new Error(`The game exited with code ${code}`); },
  };
  return new Proxy(known, { get: (table, name) => table[name] ?? (() => NOT_SUPPORTED) });
}

async function load() {
  let exports;
  // Always ask whether the cached copy is current, so page and game stay in step.
  const response = await fetch("emberwick.wasm", { cache: "no-cache" });
  // Safari reports status 0 for local files, even when it read them fine.
  if (!response.ok && !(response.status === 0 && location.protocol === "file:")) throw new Error(`emberwick.wasm: HTTP ${response.status}`);
  const module = await WebAssembly.compile(await response.arrayBuffer());
  const wasi = systemCalls(() => exports.memory.buffer);
  const imports = {};
  for (const { module: from, name } of WebAssembly.Module.imports(module)) {
    (imports[from] ??= {})[name] = wasi[name];
  }
  ({ exports } = await WebAssembly.instantiate(module, imports));
  exports._initialize?.();
  return exports;
}

// MARK: Input

// Raw values of `Buttons` in Input.swift.
const ATTACK = 1, ROLL = 2, INTERACT = 4, MAP = 8, PAUSE = 16, CONFIRM = 32;
const KEYS = {
  KeyJ: ATTACK, Space: ATTACK, KeyX: ATTACK,
  KeyK: ROLL, ShiftLeft: ROLL, KeyC: ROLL,
  KeyE: INTERACT, KeyM: MAP, Tab: MAP, Escape: PAUSE, KeyP: PAUSE, Enter: CONFIRM,
};
const MOVES = {
  KeyA: [-1, 0], ArrowLeft: [-1, 0], KeyD: [1, 0], ArrowRight: [1, 0],
  KeyW: [0, -1], ArrowUp: [0, -1], KeyS: [0, 1], ArrowDown: [0, 1],
};
const PAD = { 0: INTERACT, 1: ROLL, 2: ATTACK, 8: MAP, 9: PAUSE };

const down = new Set();
let tapped = 0; // presses since the last step, so that a quick tap is never lost
let muted = false;

addEventListener("keydown", (e) => {
  startAudio();
  if (e.metaKey || e.ctrlKey || e.altKey) return;
  if (e.code in KEYS || e.code in MOVES) e.preventDefault();
  if (e.repeat) return;
  down.add(e.code);
  tapped |= KEYS[e.code] ?? 0;
  if (e.code === "KeyN") { muted = !muted; if (volume) volume.gain.value = muted ? 0 : 1; }
  if (e.code === "KeyF") {
    if (document.fullscreenElement) document.exitFullscreen();
    else document.documentElement.requestFullscreen?.().catch(() => {});
  }
});
addEventListener("keyup", (e) => down.delete(e.code));
addEventListener("blur", () => down.clear());
addEventListener("pointerdown", () => startAudio());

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
  const pad = navigator.getGamepads?.().find((p) => p?.mapping === "standard");
  if (pad) {
    if (Math.hypot(pad.axes[0], pad.axes[1]) > 0.25) [x, y] = pad.axes;
    for (const [button, bit] of Object.entries(PAD)) if (pad.buttons[button]?.pressed) held |= bit;
  }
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
  if (audio.state === "suspended") audio.resume();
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

function present(game, layers, blend) {
  const { width, height } = layers[3];
  // Whole-number scale in physical pixels; fractional scaling smears pixels.
  const ratio = devicePixelRatio || 1;
  const fit = Math.min((innerWidth * ratio) / width, (innerHeight * ratio) / height);
  const scale = Math.max(1, Math.floor(fit + 0.001));
  if (canvas.width !== width * scale || canvas.height !== height * scale) {
    canvas.width = width * scale;
    canvas.height = height * scale;
  }
  // A window smaller than the game shrinks it to fit.
  const shown = scale * Math.min(1, fit / scale);
  canvas.style.width = `${(width * shown) / ratio}px`;
  canvas.style.height = `${(height * shown) / ratio}px`;

  const [worldX, worldY, playerX, playerY] = new Float32Array(game.memory.buffer, game.offsets(blend), 4);
  const places = [[worldX, worldY], [playerX, playerY], [worldX, worldY], [0, 0]];
  screen.imageSmoothingEnabled = false;
  layers.forEach((l, i) => {
    const [x, y] = places[i].map((v) => Math.round(v * scale));
    screen.drawImage(l.surface, x, y, l.width * scale, l.height * scale);
  });
}

// MARK: Main loop

function fail(error) {
  console.error(error);
  message.hidden = false;
  if (location.protocol !== "file:") message.textContent = "Emberwick stopped working. Reload the page to start again.";
}

try {
  const game = await load();
  const options = new URLSearchParams(location.search);
  const noKeyboard = matchMedia("(hover: none) and (pointer: coarse)").matches;
  const seed = Number.parseInt(options.get("seed") ?? "", 10);
  game.start(Number.isFinite(seed) ? seed : 1 + Math.floor(Math.random() * 999_999), options.has("demo") || noKeyboard ? 1 : 0);
  message.textContent = "Emberwick needs a keyboard or gamepad. Here is the autopilot playing it.";
  message.hidden = !noKeyboard;

  if (options.has("cheats")) {
    game.allowCheats();
    addEventListener("keydown", (e) => {
      const digit = /^Digit(\d)$/.exec(e.code);
      if (digit && !e.repeat && !e.metaKey && !e.ctrlKey && !e.altKey) game.cheat(Number(digit[1]));
    });
  }

  const layers = makeLayers(game);
  let last = performance.now(), accumulator = STEP;
  let shown = 0, countedFrom = last;
  const frame = (now) => {
    try {
      // After a stall or a hidden tab, drop time instead of fast-forwarding.
      accumulator = Math.min(accumulator + Math.max(0, now - last) / 1000, STEP * 5);
      last = now;
      let stepped = false;
      while (accumulator >= STEP) {
        accumulator -= STEP;
        game.step(...readInput());
        stepped = true;
      }
      pumpAudio(game);
      if (stepped) upload(game, layers);
      present(game, layers, accumulator / STEP);
      shown++;
      if (now - countedFrom >= 500) {
        game.setFPS(Math.round((shown * 1000) / (now - countedFrom)));
        shown = 0;
        countedFrom = now;
      }
      requestAnimationFrame(frame);
    } catch (error) {
      fail(error);
    }
  };
  requestAnimationFrame(frame);
} catch (error) {
  fail(error);
}
