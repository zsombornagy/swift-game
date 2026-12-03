// Playing with the thumbs: a joystick that appears under the left one, and see-through buttons for the right one.
// Menus and dialogue have no buttons. There, the game finds out what was tapped.

// '#' is a pixel.
const ICONS = {
  attack: ["..........##", ".........###", "........###.", ".......###..", "......###...", ".....###....", "#...###.....", "##.###......",
    ".####.......", "..###.......", ".##.##......", "##...##....."],
  roll: ["............", "##...##.....", ".##...##....", "..##...##...", "...##...##..", "....##...##.", "....##...##.", "...##...##..",
    "..##...##...", ".##...##....", "##...##.....", "............"],
  interact: [".##########.", "############", "############", "##..##..##..", "##..##..##..", "############", "############", ".##########.",
    "...###......", "...##.......", "...#........", "............"],
  drink: ["....####....", ".....##.....", "....#..#....", "....#..#....", "...#....#...", "..#......#..", ".#........#.", ".##########.",
    ".##########.", ".##########.", "..########..", "...######..."],
  pause: ["............", "..###..###..", "..###..###..", "..###..###..", "..###..###..", "..###..###..", "..###..###..", "..###..###..",
    "..###..###..", "..###..###..", "..###..###..", "............"],
  map: ["............", "###......###", "#..##..##..#", "#...##.#...#", "#...#..#...#", "#.#.#..#.#.#", "#...#..#...#", "#...#..#.#.#",
    "#...#..#...#", "#..##..##..#", "###......###", "............"],
  look: ["....####....", "..##..####..", ".#....#####.", ".#....#####.", "#.....######", "#.....######", "#.....######", "#.....######",
    ".#....#####.", ".#....#####.", "..##..####..", "....####...."],
  full: ["............", ".####..####.", ".#........#.", ".#........#.", ".#........#.", "............", "............", ".#........#.",
    ".#........#.", ".#........#.", ".####..####.", "............"],
};
const LABELS = { attack: "Sword", roll: "Roll", interact: "Talk, read, open", drink: "Drink a potion", pause: "Pause", map: "Map", look: "Pixel art or 3D", full: "Fullscreen" };
/** These count as long as the thumb is on them, and it can slide from one to the next. */
const HELD = ["attack", "roll", "interact", "drink"];
/** How far the stick goes, in CSS pixels, and how much of that does nothing. */
const REACH = 44, DEAD = 0.18;

function icon(rows) {
  const c = Object.assign(document.createElement("canvas"), { width: rows[0].length, height: rows.length }), pen = c.getContext("2d");
  pen.fillStyle = "#fff6e0";
  rows.forEach((row, y) => [...row].forEach((mark, x) => { if (mark === "#") pen.fillRect(x, y, 1, 1); }));
  return c;
}

/**
 * @param root an empty element over the whole page
 * @param {(x: number, y: number) => void} tap called with a place on the page when there are no buttons
 * @param {(name: string) => void} press called with "pause", "map" or "look", and with "full" where the browser cannot fill the screen
 */
export function openTouch(root, tap, press) {
  const stick = document.createElement("div"), knob = document.createElement("div"), buttons = {};
  stick.className = "stick";
  stick.append(knob);
  root.append(stick);
  for (const name of Object.keys(ICONS)) {
    // Opened from the Home Screen, it fills the screen already.
    if (name === "full" && (navigator.standalone || matchMedia("(display-mode: standalone)").matches)) continue;
    const b = document.createElement("div");
    b.className = `button ${name}`;
    b.setAttribute("aria-label", LABELS[name]);
    b.append(icon(ICONS[name]));
    root.append(b);
    buttons[name] = b;
  }
  /** What each finger does: `{ from }` for the joystick, `{ on }` for a button, which may be none. */
  const fingers = new Map();
  let move = [0, 0], tapped = new Set(), playing = false;

  const shown = (name) => buttons[name] && !buttons[name].classList.contains("gone");
  /** The nearest button, also when the thumb is a little beside it. */
  function find(x, y, names) {
    let best, least = 16;
    for (const name of names) {
      if (!shown(name)) continue;
      const r = buttons[name].getBoundingClientRect(), off = Math.hypot(x - r.x - r.width / 2, y - r.y - r.height / 2) - r.width / 2;
      if (off < least) [best, least] = [name, off];
    }
    return best;
  }
  function mark() {
    const on = new Set([...fingers.values()].map((f) => f.on));
    for (const [name, b] of Object.entries(buttons)) b.classList.toggle("down", on.has(name));
  }
  function push(f, x, y) {
    let dx = x - f.from[0], dy = y - f.from[1];
    const far = Math.hypot(dx, dy);
    if (far > REACH) {
      // The stick comes along, so that turning back works at once.
      f.from = [x - dx / far * REACH, y - dy / far * REACH];
      [dx, dy] = [dx / far * REACH, dy / far * REACH];
    }
    move = far < REACH * DEAD ? [0, 0] : [dx / REACH, dy / REACH];
    stick.style.transform = `translate(${f.from[0]}px, ${f.from[1]}px)`;
    knob.style.transform = `translate(${dx}px, ${dy}px)`;
  }
  function rest() {
    move = [0, 0];
    stick.classList.remove("down");
    stick.style.transform = knob.style.transform = "";
  }
  function lift(id) {
    const f = fingers.get(id);
    if (f?.from) rest();
    fingers.delete(id);
    mark();
  }

  root.addEventListener("pointerdown", (e) => {
    if (e.pointerType !== "touch") return;
    root.setPointerCapture(e.pointerId);
    const { clientX: x, clientY: y } = e;
    if (!playing) return tap(x, y);
    const small = find(x, y, ["pause", "map", "look", "full"]);
    if (small) {
      fingers.set(e.pointerId, { on: small, fixed: true });
      if (small !== "full") press(small);
    } else if (x < innerWidth * 0.45) {
      if ([...fingers.values()].some((f) => f.from)) return;
      const f = { from: [x, y] };
      fingers.set(e.pointerId, f);
      stick.classList.add("down");
      push(f, x, y);
    } else {
      const on = find(x, y, HELD);
      fingers.set(e.pointerId, { on });
      if (on) tapped.add(on);
    }
    mark();
  });
  root.addEventListener("pointermove", (e) => {
    const f = fingers.get(e.pointerId);
    if (!f || f.fixed) return;
    if (f.from) return push(f, e.clientX, e.clientY);
    const on = find(e.clientX, e.clientY, HELD);
    if (on && on !== f.on) tapped.add(on);
    f.on = on;
    mark();
  });
  root.addEventListener("pointerup", (e) => {
    // Browsers allow this only when a finger lifts.
    if (fingers.get(e.pointerId)?.on === "full") {
      if (!document.fullscreenEnabled) press("full");
      else if (document.fullscreenElement) document.exitFullscreen();
      else document.documentElement.requestFullscreen().catch(() => {});
    }
    lift(e.pointerId);
  });
  root.addEventListener("pointercancel", (e) => lift(e.pointerId));
  root.addEventListener("contextmenu", (e) => e.preventDefault());
  // Safari enlarges the page when a button is tapped twice, whatever its style says. Pointer events come all the same.
  const zoomed = () => (window.visualViewport?.scale ?? 1) > 1.01;
  for (const kind of ["touchstart", "touchmove", "touchend"]) {
    root.addEventListener(kind, (e) => { if (e.cancelable && !zoomed()) e.preventDefault(); }, { passive: false });
  }
  window.visualViewport?.addEventListener("resize", () => root.classList.toggle("zoomed", zoomed()));

  return {
    /** @param {number} pixel how large a pixel of the game is, in CSS pixels */
    show(visible, state, pixel) {
      root.classList.toggle("gone", !visible || !state.playing);
      if (playing && !(visible && state.playing)) for (const id of [...fingers.keys()]) lift(id);
      playing = visible && state.playing;
      buttons.interact.classList.toggle("gone", !state.target);
      buttons.drink.classList.toggle("gone", !state.potions);
      root.style.setProperty("--pixel", `${pixel}px`);
    },
    /** Where the stick points, and the names of the buttons that are held or were tapped since the last time. */
    read() {
      const held = new Set(tapped);
      tapped = new Set();
      for (const f of fingers.values()) if (HELD.includes(f.on)) held.add(f.on);
      return { move, held };
    },
  };
}
