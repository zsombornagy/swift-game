# Emberwick

**A fantasy adventure in pure Swift, in pixel art and in low-poly 3D.**
**Built with AI, over hundreds of iterations, and playtested with friends and family.**

[![The title screen: the village as pixel art on the left and in low-poly 3D on the right, with the V key on the seam](docs/title.png)](https://zsombornagy.github.io/swift-game/)

**[Play it in your browser](https://zsombornagy.github.io/swift-game/)** ·
**[See every sprite](https://zsombornagy.github.io/swift-game/sprites.html)** ·
**[Redraw it and write its music](https://zsombornagy.github.io/swift-game/studio.html)** ·
**[How it works, with pictures](docs/how-it-works.md)**

This was not one prompt and a finished game. I played it, friends and family played it, and round after round changed something: what the sword costs,
how easily you get around a tree, how grass grows, how a fight sounds. The ideas, the testing and the decisions are mine.
The code, the art and the music were written by [Claude Code](https://claude.com/claude-code), step by step, the way I asked for them.

There is **no game engine and there are no asset files**: no PNGs, no WAVs, no fonts, apart from the icon that an iPhone app must have. Every picture
in the game is text or code, and every sound is computed. The images in `docs/` are screenshots. It runs on a Mac, as a single file on Windows, on an iPhone and in the browser.

![Gameplay: a fight in the Cinderwood that changes from pixel art to 3D, slimes in Mirefen in 3D, golems in Rimefell and the boss fight](docs/gameplay.gif)

The Great Lantern has gone cold and the nights are getting longer. Cross a procedurally generated island, win back
three embers from three shrines, and relight it before the Hollow King stops you.

## What is in it

| | |
|---|---|
| **Two renderers** | Pixel art, lit on the CPU, and low-poly 3D on the graphics card. One key changes between them, even in the middle of a fight. |
| **Light** | Sun, moon and lamps with real shadows, clouds, mist, water with reflections, and a day that takes five minutes. |
| **Fights** | Four kinds of monsters, three lands with dangers of their own, and a boss who uses all of them. Three difficulties. |
| **World** | Every seed grows another island, up to 512 x 512 tiles, and every one of them can be finished. |
| **Input** | Keyboard, gamepad, mouse and touch. Every key can be changed, and the texts name what you are using. |
| **Saves** | Three journeys that save themselves, survive new versions, and never wake you up in the middle of a fight. |
| **Sound** | A synthesizer with 46 effects, and eleven songs that follow the land, the hour and the fight. |
| **Tools** | A sprite editor and a music tracker in the browser, and themes that change the look and the songs. |
| **Tests** | 139 of them, with a bot that plays whole games from the title to the ending. |

**[How it works](docs/how-it-works.md)** goes through all of this with pictures. Here is the short version.

### One game, two looks

**Press V at any time, and the same game goes on in the other look.** Only the drawing changes. The monsters, the hit boxes and your journey
stay as they are. Each row is one moment:

| Pixel art | Low-poly 3D |
|---|---|
| ![The village beside the Cinderwood, as pixel art](docs/village.png) | ![The same moment in low-poly 3D](docs/village-3d.png) |
| ![The shrine in Rimefell, as pixel art](docs/low-poly-off.png) | ![The same moment in low-poly 3D](docs/low-poly.png) |
| ![The Hollow King, as pixel art](docs/boss.png) | ![The same moment in low-poly 3D](docs/boss-3d.png) |

### Light for every pixel

Sprites are typed as text or painted by code, with flat colors. Then every pixel is lit: the sun, the lamps, the water and the mist, one after the other.
Nothing flickers while the camera moves, because all of it is computed at fixed places in the world.
[More about the pixel art](docs/how-it-works.md#pixel-art-lit-on-the-cpu)

![One evening in four stages: flat colors, sun and shadows, lamps, and water and mist](docs/pictures/light.png)

### Four lands, in color

In 3D, everything that stands has a thick black line around it, as in a comic, and grass, pebbles and snow are drawn on the ground. Every land has one color for light and one for shade, for day and for night. Mist parts
around you, and whatever hides you turns to glass. [More about the 3D](docs/how-it-works.md#the-same-game-in-low-poly-3d)

![The meadow in the morning, the Cinderwood in the evening, Mirefen at night and Rimefell at noon](docs/pictures/lands.png)

### Fights that are fair

Every attack shows itself before it hurts, and each has an answer: a swing, a spin or a roll. Presses are buffered, blows have weight, and
corners do not catch you. Three charms change how you play, and each of them costs something.
[More about fights](docs/how-it-works.md#fights) and [how it feels](docs/how-it-works.md#how-it-feels)

![Embers in the Cinderwood, slimes falling apart in Mirefen, a golem's ring of ice in Rimefell, and the Hollow King using that ring](docs/pictures/fights.png)

### Input and saves that nobody has to think about

No press is lost between two frames, and none counts twice. Every key can be changed, and nobody can lock themselves out. The game saves every
few seconds, as a few lines of text, and checks every value when it reads them.
[More about input](docs/how-it-works.md#input) and [saves](docs/how-it-works.md#saves)

![Three journeys, the choice of how hard a new one will be, a new key for the sword, and the map at the end of a journey](docs/pictures/menu.png)

### An island from a number

Noise bends a circle into a coast with four lands. Then come paths and bridges, shrines and the village, woods, and everything that hides in them.
The paths are laid before anything that could block them, so every island can be finished.
[More about world generation](docs/how-it-works.md#world-generation)

![Five steps: land and clearings, paths, shrines and village, trees, and at last chests, monsters and secrets](docs/pictures/island.png)

The map is made of squares, but you never see them. This is one place as tiles, with bent edges, painted, and in the game:

![The same place as plain tiles, with bent edges, with painted ground, and in the finished game](docs/pictures/ground.png)

The map shows only what you have seen, and next to it how the journey has gone so far:

![The in-game map of one generated island, half explored](docs/map.png)

### A bot that finishes the game

The whole game runs without a window, so it can be tested without one. A bot plays it from the title to the ending, with the buttons that a player has.
It knows only what its own map shows, so it has to find the shrines first.
Other tests generate hundreds of islands, solve every puzzle, damage saves, and make sure that nothing flickers, blinks or lurches.
[More about the tests](docs/how-it-works.md#tests-and-a-bot-that-finishes-the-game)

The AI also looked at the game while building it. `--capture` writes frames to disk, and reading them turned up map markers that did not line up with the
shrines, and a boss who could hide behind a house. In the first version the bot won 40 games out of 40, in about two minutes each, so
everything became tougher, and went on changing with every round of playing.

## Play it in a browser

**[zsombornagy.github.io/swift-game](https://zsombornagy.github.io/swift-game/)**

The same Swift code also compiles to WebAssembly. Everything, art and music included, is a download of less than 700 KB
compressed. The page is in `docs/`, and GitHub Pages serves it from there. To try it locally:

```sh
python3 -m http.server 8000 --directory docs
# then open http://localhost:8000
```

Opening `index.html` directly does not work in most browsers, which refuse to load the game from a local file.

Add [`?demo`](https://zsombornagy.github.io/swift-game/?demo) to the address to watch the autopilot, or `?seed=1234` for a particular island
(and `&size=112` for a small one). `?3d` starts in 3D.
It works with a keyboard, a gamepad, or your thumbs on a phone.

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

## Build it for Windows

This makes one `Emberwick.exe` for 64-bit Windows, on a Mac or on Linux. It needs no installation and no other files.
You need the toolchain from swift.org, as for the web version, and MinGW:

```sh
brew install swiftly mingw-w64
swiftly init
swiftly install 6.4.3
scripts/build-windows.sh
# then copy .build/windows/Emberwick.exe to the Windows computer
```

The script downloads SDL2 and builds it in. Windows warns before it starts a program that nobody signed: choose "More info"
and then "Run anyway". The game saves in `%APPDATA%\Emberwick`.

## Build it for an iPhone

You need Xcode 16 or later, an iPhone with iOS 16 or later, and an Apple ID. A free one will do. SDL is not needed.

1. `open iOS/Emberwick.xcodeproj`
2. Choose the target EmberwickPhone, then Signing & Capabilities, and pick your team. If the bundle identifier is taken, change it.
   To keep your team out of Git, put it in a file instead, as `iOS/Signing.xcconfig` says.
3. Connect the phone, turn on Developer Mode in its Settings under Privacy & Security, choose it at the top of Xcode, and press Run.
4. The first time, the phone also wants you to trust yourself: Settings, General, VPN & Device Management.

With a free Apple ID, the app opens for seven days. Press Run again after that. Your journey stays.

## Play

| Keys | Gamepad | |
|---|---|---|
| WASD or arrows | Left stick or D-pad | Move |
| J or Space | X | Swing. Just as a bolt reaches you, that sends it back. Hold it until the blade glows and let go, to strike everyone around you |
| K or Shift | B | Roll. Nothing can hurt you mid-roll |
| Q | Y | Drink a healing potion. It takes a moment, and a hit interrupts it |
| E | A | Talk, read, open |
| M or Tab | Back | Map |
| Esc or P | Start | Menu |
| F / N | | Fullscreen / mute |
| V | Right shoulder button | Pixel art / low-poly 3D |

**Every key and button can be changed** in the options, which are in the main menu and in the pause menu. So are the volumes of the music and
of the sound effects. Escape, Enter, Start, the stick and the D-pad always work. The menus also take the mouse.

On a touch screen, a joystick appears wherever your left thumb lands, and see-through buttons for everything else lie under the right
one. Menus and dialogue are simply tapped. The texts in the game name the keys, the gamepad buttons or the touch buttons, depending on
which you used last.

An iPhone does not let a page fill the screen. Tap Share and then Add to Home Screen, and open the game from there: nothing is around it then.
It keeps its own journeys, apart from those in Safari.

```sh
swift run -c release Emberwick --demo       # watch the autopilot play
swift run -c release Emberwick --seed 1234  # a particular island
swift run -c release Emberwick --size 112   # a small island, for a short game
swift run -c release Emberwick --3d         # start in low-poly 3D
swift run -c release Emberwick --cheats     # number keys jump to shrines, the boss, the ending and more
```

With cheats on, the pause screen lists the keys. In the browser, add `?cheats` to the address.

When you are down to your last heart, you hear it beat, and red closes in from the edges of the view.

**A new journey can be Normal, Hard or Nightmare.** It stays that way until its end, and the map shows which it is.

**You can close the game at any time.** It saves by itself every few seconds, and the main menu offers to continue. There is room for three
journeys, each on its own island, and deleting one asks first. A fight that was cut short starts over. The saves are in `Application Support/Emberwick` on a Mac, and in the browser's own storage on the web.

The version is in the bottom left corner. The two small numbers on the right are frames a second: the worst of the last three seconds, orange after a hitch, and the current rate.

Every new journey starts on a new random island, unless `--seed` or `?seed=` chooses it. Its number is on the title screen, so you can come back to it or share it.

## Redraw it and write its music

**[Open the studio](https://zsombornagy.github.io/swift-game/studio.html)**

The game comes with its own sprite editor and music tracker. They are a web page, so an artist or a musician needs
nothing but the link. Everything starts from the game's own art and songs, and every change is shown and played by the real
game, compiled to WebAssembly.

![The sprite editor with the smithy open, and the game's own picture of it beside it](docs/studio.png)

**Drawings.** More than 370 drawings can be changed pixel by pixel, including the trees, houses and boulders that code paints.
Animations play next to the editor while you work. You can also export a PNG, draw in another program and import it again.

| | |
|---|---|
| ![The color editor, with the Cinderwood turned pink](docs/studio-colors.png) | ![The tracker playing the boss song](docs/studio-music.png) |
| **Colors.** Change one, or shift them all at once, and see any land at any time of day. | **Music.** A six-channel tracker with editable instruments. The game's eleven songs are in it, ready to be taken apart. |

The result is a theme: one small text file with only what is different. Themes can be layered, so an artist and a
musician can each send theirs, and the title screen names them both. This is
[Pocket](https://zsombornagy.github.io/swift-game/?theme=pocket), an example that comes with the game, with its own colors, slimes
with ears and a village waltz:

![The fen in the Pocket theme, all in shades of green](docs/pocket.png)

```sh
swift run -c release Emberwick --theme docs/themes/pocket.txt
```

[How themes work](docs/themes/README.md) describes the format, and what a theme cannot change.

## Test it

```sh
swift test -Xswiftc -O
node --test Tests/studio.test.mjs  # the studio, against the compiled game in docs/
```

## Layout

```
Sources/
  CSDL2/            Module map for the system SDL2 library
  CWindows/         The functions of Windows that the Windows version calls
  EmberwickCore/    The whole game. Does not know SDL or browsers exist
    Support/        Vectors, random numbers, noise
    Render/         Pixel art: palette, canvas, font, lighting, scene and HUD drawing
    LowPoly/        3D: meshes, shaders, and the list of what to draw
    Art/            Sprites as text, and procedural scenery
    World/          Map data, world generation, terrain painting
    Game/           The simulation, which knows nothing about drawing: player, enemies, boss, dialogue, autopilot
    Session/        Everything around a journey: devices, bindings, menu, settings and save slots
    Audio/          Synthesizer, tracker and music
    Theme/          Reads and writes themes
  Emberwick/        SDL2 shell: window, OpenGL, input, audio queue, main loop
  EmberwickWeb/     WebAssembly shell: the functions the web page calls
iOS/                The iPhone app
docs/               The web page, the studio, themes, the compiled game, screenshots and how it works
scripts/            Web and Windows builds, and the pictures of how it works
Tests/
```

On the desktop, SDL2 is the only dependency. It opens the window, reads the keyboard and gamepad, and accepts audio samples.
[How it works](docs/how-it-works.md#one-game-many-platforms) shows how the parts fit together.
