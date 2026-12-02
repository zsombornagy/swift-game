# Emberwick

**A pixel-art fantasy adventure in pure Swift, directed by me and written by AI.**

**[Play it in your browser](https://zsombornagy.github.io/swift-game/)** ·
**[How it works, an illustrated PDF](docs/how-it-works.pdf)**

I did not write one prompt and walk away. I played the game as it grew, said what bothered me and what I wanted next,
and kept steering it [round after round](#how-we-made-it). [Claude Code](https://claude.com/claude-code), running Claude
Opus 5.5, wrote the code, the art, the music, the tests and this README.

There are no asset files. No PNGs, no WAVs, no fonts and no game engine. The images in `docs/` are
screenshots. It runs as a native Mac app and in the browser.

![Gameplay: autumn woods, a bridge at dusk, snowfield and boss fight](docs/gameplay.gif)

The Great Lantern has gone cold and the nights are getting longer. Cross a procedurally generated island, win back
three embers from three shrines, and relight it before the Hollow King stops you.

| | |
|---|---|
| ![Title screen](docs/title.png) | ![The Cinderwood](docs/cinderwood.png) |
| ![Rimefell at night](docs/rimefell.png) | ![The Hollow King](docs/boss.png) |

## How we made it

The first version was playable, but it was not yet the game I wanted. Most of what it is now came from playing it and
asking for changes. Some of them:

| What I said | What changed |
|---|---|
| The shadows flicker a lot | Dithering went away, and light became smooth and fixed to the world |
| The screen shakes disturb me, and the camera should be smoother | No more shaking, and a camera that glides between pixels |
| Can this run on the web? | The WebAssembly version |
| More variation, dynamic lights, better water, a sun that moves from east to west, torches, fog | A new lighting system, living water, mist, and many more plants and props |
| Nicer grass, then better boulders | Both redrawn, with different kinds in every land |
| I don't want flickering text or a blinking player | Nothing in the game blinks, and a test checks the player and the prompts |
| I keep getting stuck in forests and at torches | Smaller obstacles, and you slip around their edges |
| Different houses, maybe related to the villagers' professions | A forge, a bakery and three more homes |
| It's not clear when I get extra hearts, or what the smith does | Clear offers, and a new heart that flies to its place |
| A visual pass on the projectiles | Fireballs, dark orbs and the flame wave redrawn |
| Some big effect when the final boss is defeated | The sun he drank bursts out of him and brings back the morning |

What I learned to insist on is written down in [AGENTS.md](AGENTS.md), so it holds for every later change.

## Play it in a browser

**[zsombornagy.github.io/swift-game](https://zsombornagy.github.io/swift-game/)**

The same Swift code also compiles to WebAssembly. Everything, art and music included, is a download of about 255 KB
compressed. The page is in `docs/`, and GitHub Pages serves it from there. To try it locally:

```sh
python3 -m http.server 8000 --directory docs
# then open http://localhost:8000
```

Opening `index.html` directly does not work in most browsers, which refuse to load the game from a local file.

Add [`?demo`](https://zsombornagy.github.io/swift-game/?demo) to the address to watch the autopilot, or `?seed=1234` for a particular island. You need a keyboard or a
gamepad; on a phone the page shows the autopilot playing.

<details>
<summary>Rebuilding the web version</summary>

Run this after changing the game. Xcode's Swift cannot target WebAssembly, so you need the toolchain from swift.org and
the Swift SDK for WebAssembly of exactly the same version. The committed build used 6.4.3.

```sh
brew install swiftly binaryen
swiftly init
swiftly install 6.4.3
swift sdk install https://download.swift.org/swift-6.4.3-release/wasm-sdk/swift-6.4.3-RELEASE/swift-6.4.3-RELEASE_wasm.artifactbundle.tar.gz \
  --checksum 5f24408dc9737ce4cb23b7e3ed4306cabfa02cc02f22ab260b14579b955d4b12
scripts/build-web.sh
```

</details>

## Build it on a Mac

You need macOS 13 or later and Swift 6, which comes with Xcode 16 or later.

```sh
brew install sdl2 pkg-config
git clone https://github.com/zsombornagy/swift-game.git emberwick
cd emberwick
swift run -c release Emberwick
```

To work on it in Xcode, open `Package.swift` and run the `Emberwick` scheme.

<details>
<summary>If the build cannot find SDL</summary>

- `'SDL.h' file not found` or `library 'SDL2' not found`: check that `pkg-config --cflags --libs sdl2` prints paths.
  If it does not, run `brew reinstall sdl2 pkg-config`.
- In Xcode only: Xcode does not always see Homebrew's `pkg-config`. Launch it from a terminal with `xed .`, or build
  with `swift run`.
- `prohibited flag(s)` is a harmless warning about a define in SDL's own configuration.

</details>

On Debian 13 the equivalent is `sudo apt install swiftlang libsdl2-dev pkg-config`.

## Play

| Keys | Gamepad | |
|---|---|---|
| WASD or arrows | Left stick | Move |
| J or Space | X | Swing. It can also knock projectiles out of the air |
| K or Shift | B | Roll. Nothing can hurt you mid-roll |
| E | A | Talk, read, open |
| M or Tab | Back | Map |
| Esc | Start | Pause |
| F / N | | Fullscreen / mute |

```sh
swift run -c release Emberwick --demo       # watch the autopilot play
swift run -c release Emberwick --seed 1234  # a particular island
```

Every game starts on a new random island. Its number is on the title screen, so you can come back to it or share it.

## What is in it

The [illustrated PDF](docs/how-it-works.pdf) explains all of this with pictures taken from the engine itself.

**A software renderer.** The game draws a 384x216 view as palette indices, then lights every pixel on the CPU. There is
no GPU code. The world, the player and the interface are separate layers, so the camera can glide between game pixels at
any refresh rate. Drawing a frame takes about 4 ms on one core.

- **Sun and moon.** Everything casts a shadow in its own shape. Shadows point west at sunrise, shrink toward noon and
  stretch east by evening. Clouds drift over the land, and the moon casts fainter shadows.
- **Lamps.** Torches along the paths light at dusk and go out at dawn. They, the windows, your lantern and every
  fireball light up what is around them, and trees, walls and monsters block that light.
- **Water.** It deepens away from the shore, with rolling foam, ripples, glints and reflections. It is murky in the fen
  and pale in the snow.
- **Mist.** It settles over the fen and the water, is thickest at dawn, and glows around lamps. Treetops stand out of it.

**Art written as text.** Characters and monsters are typed out, one character per pixel:

```
.....KKKKKK.....
....KcCCCccK....
...KcCCccccUK...
..KcCccccccUUK..
..KcCkkkkkkcUK..
..KcknFFFFnkUK..
..KckFKFFKFkUK..
```

Trees, houses, ruins and terrain are painted by code, with several species and shapes in every land. Every villager
has a house that suits them: the smith a forge, the baker a shop window full of loaves. Grass alone has six
kinds per land, growing in patches. Boulders are cut by random planes, and each flat face is shaded by the way it points.
The ground is coloured per pixel from noise-warped tile boundaries, which is why the coastlines do not look like a grid.

**A synthesizer.** Pulse, triangle and noise voices with an echo, plus a small tracker with five songs that follow the
action.

**A world generator.** Every seed gives an island with a village, three biomes, three walled shrines and bridged paths
between them.

![The in-game map of one generated island](docs/map.png)

**A bot that finishes the game.** The autopilot sends the same `Input` a player does. It explores, shops, dodges,
clears the shrines and beats the boss.

## How the AI checked its own work

The whole game ran headless in a Linux sandbox, so Claude could play it and look at it between my rounds of feedback.

- **It looked at screenshots.** `--capture` writes frames to disk. Reading them turned up map markers that did not line
  up with the shrines, a pause menu that was too hard to read, and a boss who could hide behind a house.
- **It proved worlds can be finished.** The tests generate 60 islands and check that every shrine, villager and chest
  is reachable, then play four full games from title screen to victory.
- **It used the bot to tune difficulty.** In the first version the bot won 40 games out of 40 in about two minutes each,
  so the shrines, the boss and the prices were all made tougher.

```sh
swift test
```

## Layout

```
Sources/
  CSDL2/            Module map for the system SDL2 library
  EmberwickCore/    The whole game. Does not know SDL or browsers exist
    Support/        Vectors, random numbers, noise
    Render/         Palette, canvas, font, lighting, scene and HUD drawing
    Art/            Sprites as text, and procedural scenery
    World/          Map data, world generation, terrain painting
    Game/           Player, enemies, boss, dialogue, autopilot
    Audio/          Synthesizer and music
  Emberwick/        SDL2 shell: window, input, audio queue, main loop
  EmberwickWeb/     WebAssembly shell: the functions the web page calls
docs/               The web page, the compiled game, screenshots and the PDF
scripts/            Web build
Tests/
```

On the desktop, SDL2 is only the window layer. It opens the window, reads the keyboard and gamepad, and accepts finished pixels and
audio samples. The simulation runs at a fixed 60 steps a second and is deterministic: the same seed and the same input
always give the same game.
