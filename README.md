# Emberwick

**A fantasy adventure in pure Swift, in pixel art and in low-poly 3D. Directed by me and written by AI.**

[![The title screen: the village as pixel art on the left and in low-poly 3D on the right, with the V key on the seam](docs/title.png)](https://zsombornagy.github.io/swift-game/)

**[Play it in your browser](https://zsombornagy.github.io/swift-game/)** ·
**[See every sprite](https://zsombornagy.github.io/swift-game/sprites.html)** ·
**[Redraw it and write its music](https://zsombornagy.github.io/swift-game/studio.html)** ·
**[How it works, an illustrated PDF](docs/how-it-works.pdf)**

This was not one prompt and a finished game. I worked on it continuously with
[Claude Code](https://claude.com/claude-code), running Claude Opus 5.5: it made a change, I played the result, and I
told it what to fix or try next. The ideas, the testing and the decisions were mine. Claude wrote the code, the art, the
music, the tests and this README.

The game has no asset files, apart from the icon that an iPhone app must have. No PNGs, no WAVs, no fonts and no game engine. [Themes](docs/themes/README.md) can change its look and music, and they are
text too. The images in `docs/` are
screenshots. It runs as a native Mac app, as a single file on Windows, and in the browser.

![Gameplay: autumn woods, a shrine in the snow, woods at night and the boss fight](docs/gameplay.gif)

The Great Lantern has gone cold and the nights are getting longer. Cross a procedurally generated island, win back
three embers from three shrines, and relight it before the Hollow King stops you.

## One game, two looks

**Press V at any time, and the same game goes on in the other look**, even in the middle of a fight. Only the drawing changes. The
monsters, the hit boxes and your journey stay as they are, and the game remembers which look you chose. Each row is one moment:

| Pixel art | Low-poly 3D |
|---|---|
| ![The village beside the Cinderwood, as pixel art](docs/village.png) | ![The same moment in low-poly 3D](docs/village-3d.png) |
| ![The shrine in Rimefell, as pixel art](docs/low-poly-off.png) | ![The same moment in low-poly 3D](docs/low-poly.png) |
| ![The Hollow King, as pixel art](docs/boss.png) | ![The same moment in low-poly 3D](docs/boss-3d.png) |

## Play it in a browser

**[zsombornagy.github.io/swift-game](https://zsombornagy.github.io/swift-game/)**

The same Swift code also compiles to WebAssembly. Everything, art and music included, is a download of about 550 KB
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

**Drawings.** Over 200 sprites can be redrawn pixel by pixel, including the trees, houses and boulders that code paints.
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

## What is in it

The [illustrated PDF](docs/how-it-works.pdf) explains all of this with pictures taken from the engine itself.

**A software renderer.** The game draws a view of 384x216 pixels, or somewhat more to fill the window, as palette
indices, then lights every pixel on the CPU. The graphics card only puts the finished layers on the screen. The world, the player and the interface are separate
layers, so the camera can glide between game pixels at any refresh rate. Drawing a frame takes about 4 to 5 ms on one
core.

- **Sun and moon.** Everything casts a shadow in its own shape. Shadows point west at sunrise, shrink toward noon and
  stretch east by evening. Clouds drift over the land, and the moon casts fainter shadows.
- **Lamps.** Torches along the paths light at dusk and go out at dawn. They, the windows, your lantern and every
  fireball light up what is around them, and trees, walls and monsters block that light.
- **Water.** It deepens away from the shore, with rolling foam, ripples, glints and reflections. It is murky in the fen
  and pale in the snow.
- **Mist.** It settles over the fen and the water, is thickest at dawn, and glows around lamps. Treetops stand out of it.

**And a second one, for triangles.** The low-poly version is another reader of the same game. It builds every tree, house and monster
out of code and palette colors, and hands the graphics card a list of triangles, with OpenGL on the desktop and WebGL 2 in the
browser. Trees are made of leaves, and people and monsters of strips of cloth, feathers and leaves. Every land has its own color of
light and of shade, for day and for night. Low mist drifts through it and parts around you, and the sun draws shafts in the air. Sun,
clouds, mist and lamps follow the same clock as in the pixel art. Lamps do not cast shadows there, and themes
change its colors but not its shapes. Whatever hides you or the Hollow King turns to glass around you.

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
Bridges are built from the wood of their land, with rope in the Cinderwood, moss in the fen and snow on the rails in Rimefell.
The ground is coloured per pixel from noise-warped tile boundaries, which is why the coastlines do not look like a grid.

**A synthesizer.** Pulse, triangle, noise and wind voices with an echo, effects that never repeat exactly, plus a small tracker with eleven songs that follow the
action. After dark they are sparse and a little strange: bells and a reed over long open chords, in old scales. By day every land has a tune to walk
to, in the same key, with plucked strings and a light beat. Fights are fast, and the last one is in 5/4.

**A world generator.** Every seed gives an island with a village, three biomes, three walled shrines, hidden potion sellers and bridged paths
between them. They are 512 tiles wide, or anything down to 112 if you ask, and the largest draws as fast as the smallest.

The map shows only what you have seen, and next to it how the journey has gone so far: when each shrine was cleansed, foes, hearts lost and more.

![The in-game map of one generated island, half explored](docs/map.png)

**Every land fights differently.** In the Cinderwood, slimes leave embers where they land. In Mirefen, the big ones fall apart into two.
On Rimefell, golems strike the ground, and a ring of ice runs outward from them. Every attack shows itself before it hurts, and each has an answer: a
swing, a spin or a roll. The Hollow King uses all three lands' powers once he is losing.

**Charms change how you play.** There are three, and you wear one at a time. The Feather makes rolls longer and quicker but takes a
heart, the Whirlwind charges a spin in half the time but shortens ordinary swings, and the Glass Heart doubles your damage and halves
your hearts. One lies in a ruin in the meadow, behind a puzzle of stones to push onto plates. The other two are in chests that look
unguarded. Change them at the Great Lantern, and ask Pip where to look.

![The ruin in the meadow: one of three stones is on its plate, and thorns hold the chest shut](docs/ruin.png)

**A bot that finishes the game.** The autopilot sends the same `Input` a player does. It explores, shops, dodges,
clears the shrines and beats the boss. Like a person, it needs a moment to notice each monster.

## How the AI checked its own work

The whole game ran headless in a Linux sandbox, so Claude could play it and look at it before handing it to me to play.

- **It looked at screenshots.** `--capture` writes frames to disk. Reading them turned up map markers that did not line
  up with the shrines, a pause menu that was too hard to read, and a boss who could hide behind a house.
- **It proved worlds can be finished.** The tests generate 60 islands and check that every shrine, villager and chest
  is reachable, then play five full games from title screen to victory, one of them on a full-size island.
- **It used the bot to tune difficulty.** In the first version the bot won 40 games out of 40 in about two minutes each,
  so the shrines, the boss and the prices were all made tougher. Later rounds went the same way: change the numbers, let
  it play a dozen islands, and compare how badly it got hurt.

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
docs/               The web page, the studio, themes, the compiled game, screenshots and the PDF
scripts/            Web and Windows builds
Tests/
```

On the desktop, SDL2 is only the window layer. It opens the window with OpenGL in it, reads the keyboard and gamepad, and accepts
audio samples. The simulation runs at a fixed 60 steps a second and is deterministic: the same seed and the same input
always give the same game.

Every platform only tells the `Session` what happens to its keys, gamepads and fingers. Once for every step, `Controls` turns that into one
`Input` of four bytes for each seat, and that is all the simulation gets. A test plays a journey again from nothing but the seed and those
inputs. This is meant to carry a second player one day, on the same screen or over a network, but so far the simulation has one player.
