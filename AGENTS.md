# Working on Emberwick

Read the README first for what the game is, how to build it, and the source layout. This file only holds what is easy
to get wrong.

## How it must look

- No dithering, no screen shake, and no flicker or shimmer while the camera moves.
- Nothing blinks in and out of existence: not text, not markers, not the player after a hit. Use steady drawing or
  smooth movement instead. Small living details, such as a villager blinking their eyes, are fine.
- Compute light, shadow, fog and water at fixed world positions, never screen positions.
  `testScrollingDoesNotFlicker` checks this.
- Anything that follows something in the world, such as the "E Talk" sign, goes on a world layer. The interface layer
  moves in whole pixels, so it would visibly shake there.
- The player has a layer of their own, and their shadow belongs on it, so both glide together.
- The view grows with the window (`PixelRenderer.fit`), from `Game.width` x `Game.height` up to `maxWidth` x `maxHeight`. Drawing
  code uses `viewWidth` and `viewHeight`; the simulation must not.

## Two looks

- `Game` never draws. `PixelRenderer` and `LowPolyRenderer` both read it through `GameReader`, and V changes between them at any moment.
  A new thing in the game needs a drawing in both. Switch over its kind without a `default`, so that the compiler asks for it.
  `LowPolyTests` checks that drawing leaves the game as it was.
- The title screen shows both at once. `Looks` decides what is shown and `Interface` where the seam is. `Graphics.swift` and
  `docs/emberwick.js` cut the pixel art off there. Without WebGL 2, there is only pixel art, and V tries again and says why.
- The 3D world uses game pixels as units: x is east, y is up, and z is the game's y. Hills are only for show and stay out of the simulation.
- `LowPolyRenderer` decides everything, shaders included. `Graphics.swift` (OpenGL) and `docs/lowpoly.js` (WebGL 2) only carry it out, so
  a new pass or vertex field has to go into both. The shaders have to compile as GLSL 3.30 and as GLSL ES 3.00.
- In 3D, whatever hides the player or the king turns to glass around them. Something new that is tall enough for that needs a rough
  shape in `LowPolyRenderer.fills`.
- `Int` has 32 bits in WebAssembly. `Int(someUInt32)` can stop the game there and never does on a desktop.
- `--3d` works with `--capture` too, but needs a display with OpenGL. `xvfb-run` with Mesa is enough.
- `frame` took about 1.3 ms in WebAssembly when this was written, and up to 8 ms when new land came into view, without the work of the
  graphics card. That got 400,000 to 550,000 triangles at 1920 x 1080, and up to 800,000 in dense woods. Most are treetops, so look there first.

## Hard rules

- No asset files and no new dependencies. Art is text or code, and sound is synthesized. Themes in `docs/themes` are optional text
  files, and the game must be complete without them.
- `EmberwickCore` never imports Foundation or SDL. It also compiles to WebAssembly with Embedded Swift, which lacks
  some language features, key paths among them.
- The same seed and input must always give the same game. Drawing must never change the simulation or use `Game.rng`.
- The palette holds at most 64 colors, because the top two bits of a pixel are flags.

## World generation

- This is a prototype, so a seed does not have to keep its layout from one version to the next. Change the generator
  freely. Within one version, the same seed still always gives the same island.
- Islands come in sizes (`--size`, `?size=` in the browser). Distances that grow with the island belong in `Plan.swift`.
  Nothing that runs every frame may loop over the whole map. The usual size is 512, the largest; most tests use `smallIsland` to stay fast.
- Each step of `WorldGenerator` has its own random numbers, so changing one does not shuffle the others.
- Decoration goes in `WorldGenerator.decorate`, which runs last.
- Anything solid must not cut a route. Use the `roomy` or `replaceable` checks there.
- Give a new solid prop a `footprint` in `World.swift` that matches the foot of its drawing. Without one it blocks the
  whole tile, and the player gets caught on thin air.
- New art goes into `Art/Catalog.swift` under a plain name. The sprite page, `docs/sprites.html`, is built from that list,
  and it is where the user looks up what things are called. A test fails if something is missing.
- Choose between looks with `Prop.look`, not with more random numbers.

## Saving

- `Save.swift` writes the journey as text, and the desktop and the browser store it. Whatever should last belongs in it, with a check in `SaveTests`.
- Read it defensively, like a theme. `layout` notices when a new version builds another island from the same seed; then only what is
  carried along survives. Keep old saves readable: add lines, and do not change what existing ones mean.
- The chosen look is stored apart from the journey, as `look.txt` or `emberwick-look`, because `Game` knows nothing about drawing.
- The title and the pause screen promise that the journey is saved. `Interface.savesItself` has to be false whenever that is not true.
- Saving must not change the simulation. Demo and `--capture` never touch the player's save.

## Themes and the studio

- A theme replaces drawings by name, so every drawing in `Art/` goes through `skin("name", ...)` and into `Theme.drawEverything`. A test
  notices when the second is missing, but not the first. Use the name it has in the source, since the studio matches it with the `code` in `Catalog.swift`.
- Renaming a drawing or changing its size breaks themes that replace it. Check the ones in `docs/themes`.
- Theme files come from strangers. Whatever is in one, the game must not crash: explain it in `problems` and go on.
- Drawings are made once, on first use. `Theme.current` has to be set before that, and the studio starts a new copy of the game for every edit.
- The format is read in two places, in Swift (`Theme.swift`, `Tracker.swift`) and in `docs/theme.js`. Change both, and `docs/themes/README.md`.
- After changing the game, rebuild the browser version and run `node --test Tests/studio.test.mjs`. It checks that the studio still agrees
  with the game. It does not click through the page, so try that in a browser after changing the studio itself.

## Checking your work

- Run `swift test -Xswiftc -O`. It includes a bot finishing five whole games. Plain `swift test` works too, but drawing
  without optimization makes it take minutes. With `-c release`, every change compiles the whole game again.
- Do not delete scratch files with `rm`: it stops the session to ask for permission. Write each batch to a new folder, or
  over the old files.
- Tests cannot tell whether something looks good. Capture frames and look at them, in every land and at different times
  of day:

  ```sh
  swift run -c release Emberwick --capture /tmp/frames --size 112 --seed 3 --frames 26000 --every 120
  ```

  It writes BMP files. This small island covers all three shrines, the boss and the ending. A full-size one takes the
  bot 20 to 45 minutes of play.
- Still frames do not show motion. Say so instead of claiming that movement looks right.
- Measure `PixelRenderer.render()` in a release build after changing it. It took about 4 ms natively and 6 to 7 ms in
  WebAssembly when this was written. Standard library SIMD helpers such as `clamped` are very slow per pixel; use
  `bounded` in `Compositor.swift`.

## Before you finish

- Run `scripts/build-web.sh` after any change to the game, or the browser version in `docs/` goes stale. It needs the
  swift.org toolchain described in the README. It can reject long expressions that the normal build accepts; split them
  up and add types.
- If the look changed, re-record the images in `docs/` and check that the README still describes the game.

## Commits

- Commit after every finished step, without waiting to be asked. One step is one change that makes sense by itself, such
  as new grass or new boulders. Do not let several pile up.
- Run the tests first, and include the rebuilt browser version and images in the same commit.
- Say in the message what changed and why. Do not push unless asked.
