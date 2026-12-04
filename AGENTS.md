# Working on Emberwick

Read the README first for what the game is, how to build it, and the source layout. This file only holds what is easy
to get wrong and what no test or compiler would tell you.

## Hard rules

- No asset files and no new dependencies. Art is text or code, and sound is synthesized. The one exception is the icon of the iPhone
  app, which has to be a PNG. Change it in `scripts/make-icon.py`, which draws it.
- `EmberwickCore` never imports Foundation or SDL. It also compiles to WebAssembly with Embedded Swift, which lacks some
  language features, and where `Int` has 32 bits: `Int(someUInt32)` can stop the game there and never does on a desktop.
- The same seed and input must always give the same game. Drawing and saving must never change the simulation or use `Game.rng`.
- The simulation learns about the outside only through `Input`, and cheats. Menus, settings, devices and save slots belong to `Session`,
  which all platforms share. Do not give `Game` anything that only one player or one screen has, such as the names of keys.
- Nothing that runs every frame may loop over the whole map.
- Saves and themes come from outside. Whatever is in one, the game must not crash. Keep old saves readable: add lines, and do
  not change what existing ones mean.

## How it must look

- No dithering, no screen shake, and no flicker or shimmer while the camera moves.
- Nothing blinks in and out of existence: not text, not markers, not the player after a hit. Use smooth movement instead.
- Compute light, shadow, fog and water at fixed world positions, never screen positions.
- In 3D the ground is smooth and calm, and only people and monsters have an outline, so that they stand out. Facets are for things.
- Plants, people and monsters are covered in small overlapping pieces (`crown`, `coat` and `drape`), never smooth balls.
- No two faces of different colors in one plane, or they flicker. `testNothingFlickers` looks for them: add new models to it.
- Anything that follows something in the world goes on a world layer. The interface layer moves in whole pixels, so it
  would visibly shake there.

## Adding things

- The iPhone app in `iOS/` compiles `Graphics.swift`, `OpenGL.swift` and `SaveFile.swift` too. Keep SDL out of them, apart from what is
  in `#if` already, and use only what OpenGL ES 3.0 also has. No test builds that app.
- `scripts/build-windows.sh` compiles `Emberwick` with Embedded Swift, where there is no Foundation and no main actor. Keep both to
  `System.swift` and `SaveFile.swift`, with a twin in `Windows.swift`, and only pass C numbers and pointers, never structs by value.
- Everything needs a drawing in both looks, `PixelRenderer` and `LowPolyRenderer`. Switch over its kind without a `default`, so
  that the compiler asks for it. If it is tall enough to hide the player, add it to `LowPolyRenderer.fills`.
- Every drawing in `Art/` goes through `skin("name", ...)`, into `Theme.drawEverything` and into `Art/Catalog.swift`. Renaming or
  resizing one breaks themes that replace it, such as those in `docs/themes`.
- A solid prop needs a `footprint` in `World.swift` that matches the foot of its drawing, and must not cut a route: use the
  `roomy` or `replaceable` checks in `WorldGenerator.decorate`.
- Some things exist twice and have to change together: 3D passes and vertex fields in `Graphics.swift` and `docs/lowpoly.js`,
  the touch
  controls in `docs/touch.js` and `iOS/App/TouchControls.swift`, and the theme format in `Theme.swift`, `Tracker.swift`, `docs/theme.js` and `docs/themes/README.md`.
- A new key or button is an `Action` in `Bindings.swift`, never a key code in a platform. Never change the names that `Settings` writes.
  Texts get the names of keys from `KeyNames`, and what people say has '@' for the one to drink with.
- What makes a journey harder goes into `Difficulty.swift`. Normal must not change by it, and neither must the island: saves count on that.
- A seed does not have to keep its island from one version to the next, so change the generator freely.
- Browsers on Windows translate the shaders to Direct3D, which refuses things that work everywhere else. Keep to what
  other WebGL 2 games do, above all in vertex shaders, and say that it was not tried there.

## Checking your work

- Run `swift test -Xswiftc -O`. Without optimization it takes minutes.
- After changing fights or monsters, let the bot play on every difficulty, before and after: `MEASURE=1 swift test -Xswiftc -O --filter Measure`.
- Tests cannot tell whether something looks good. Capture frames and look at them, in every land and at different times of
  day. Add `--3d` for the other look, which needs a display with OpenGL (`xvfb-run` is enough):

  ```sh
  swift run -c release Emberwick --capture /tmp/frames --size 112 --seed 3 --frames 26000 --every 120
  ```

- Still frames do not show motion, and you cannot hear the music. Say so instead of claiming that they are right.
- After changing how something is drawn, measure it in a release build and in WebAssembly, before and after.
- Do not delete scratch files with `rm`: it stops the session to ask for permission. Write over them or use a new folder.

## Before you commit

- After any change to the game, run `scripts/build-web.sh`, or the browser version in `docs/` goes stale. Then run
  `node --test Tests/studio.test.mjs`.
- If the look changed, re-record the images in `docs/` and check that the README still describes the game. `scripts/make-pictures.sh` takes those
  in `docs/pictures` and `docs/gameplay.gif`. Look at them afterwards: a fight may have gone another way. Numbers and claims in `docs/how-it-works.md` go stale too.
- Commit after every finished step, without waiting to be asked, with the rebuilt browser version and images in the same
  commit. One step is one change that makes sense by itself. Say what changed and why. Do not push unless asked.

## Releasing

Only when the user asks for it.

- Pushing `main` is a release by itself: GitHub Pages serves `docs/` from it, and people play there, with saves from older versions.
- The version is in `Version.swift` and in `iOS/Info.plist`. Raise both, commit, and tag that commit on `main` with a "v" before the number.
- Build `Emberwick.exe` with `scripts/build-windows.sh` from exactly that commit, and attach it to a GitHub release of the tag.
- The notes are for players: what is new since the last tag, how to get past the warning of Windows, and what nobody has tried yet.
- Afterwards, compare `emberwick.wasm` on the live page with the one in `docs/`, and play it for a moment.
