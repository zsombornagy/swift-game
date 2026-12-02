// Loads the compiled game. Shared by the game, the sprite page and the studio.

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

let compiled;

async function compile() {
  // Always ask whether the cached copy is current, so page and game stay in step.
  const response = await fetch("emberwick.wasm", { cache: "no-cache" });
  // Safari reports status 0 for local files, even when it read them fine.
  if (!response.ok && !(response.status === 0 && location.protocol === "file:")) throw new Error(`emberwick.wasm: HTTP ${response.status}`);
  return WebAssembly.compile(await response.arrayBuffer());
}

/** Text the game returned a pointer to. */
export const textAt = (game, pointer) => new TextDecoder().decode(new Uint8Array(game.memory.buffer, pointer, game.textLength()).slice());

/** Puts text where the game can read it, and returns its length. */
export function giveText(game, text) {
  const bytes = new TextEncoder().encode(text);
  const pointer = game.textBuffer(bytes.length);
  new Uint8Array(game.memory.buffer, pointer, bytes.length).set(bytes);
  return bytes.length;
}

/**
 * Starts a new copy of the game. The drawings are made once, so another theme needs another copy.
 * @param {string} [theme] the text of a theme. `problems` gets a line for everything that is wrong with it.
 */
export async function load(theme, problems = []) {
  const module = await (compiled ??= compile());
  let exports;
  const wasi = systemCalls(() => exports.memory.buffer);
  const imports = {};
  for (const { module: from, name } of WebAssembly.Module.imports(module)) {
    (imports[from] ??= {})[name] = wasi[name];
  }
  ({ exports } = await WebAssembly.instantiate(module, imports));
  exports._initialize?.();
  if (theme) problems.push(...textAt(exports, exports.useTheme(giveText(exports, theme))).split("\n").filter(Boolean));
  return exports;
}
