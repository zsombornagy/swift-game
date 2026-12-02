// A lit picture of a place in the game, for the color editor.

/**
 * @param game a copy of the game, which this starts over
 * @param place the cheat that goes there: 1 is the village, then the Cinderwood, Mirefen and Rimefell
 * @param hour 0 morning, 1 noon, 2 evening, 3 night
 */
export function drawScene(game, place, hour) {
  const CONFIRM = 32, TIME = 9;
  game.start(3, 112, 0);
  game.fit(768, 432);
  const wait = (steps) => { for (let i = 0; i < steps; i++) game.step(0, 0, 0); };
  // The title screen, where it is always nightfall, takes no keys at first.
  wait(30);
  game.step(0, 0, CONFIRM);
  wait(1);
  // A game starts in the village.
  if (place !== 1) game.cheat(place);
  // A new game starts in the morning, and each press goes on to the next time of day.
  for (let i = 0; i < (hour || 4); i++) game.cheat(TIME);
  // Light and camera take a while to get there.
  wait(180);
  const pointer = game.render();
  const width = game.layerWidth(), height = game.layerHeight(), across = game.viewWidth(), down = game.viewHeight();
  const margin = (width - across) / 2;
  const layers = new Uint8Array(game.memory.buffer, pointer, width * height * 4 * 3);
  // Put together here and drawn once. Passing the layers through one shared canvas may be what broke the picture in Safari.
  const out = new Uint8ClampedArray(across * down * 4);
  for (let y = 0; y < down; y++) {
    for (let x = 0; x < across; x++) {
      const to = (y * across + x) * 4;
      for (let layer = 0; layer < 3; layer++) {
        const from = ((layer * height + y + margin) * width + x + margin) * 4, alpha = layers[from + 3] / 255;
        for (let c = 0; c < 3; c++) out[to + c] += (layers[from + c] - out[to + c]) * alpha;
      }
      out[to + 3] = 255;
    }
  }
  return { width: across, height: down, data: out };
}
