# How Emberwick works

A tour of what is behind the game, with pictures taken out of the game itself. [Play it](https://zsombornagy.github.io/swift-game/) first,
or go [back to the README](../README.md).

1. [One game, many platforms](#one-game-many-platforms)
2. [The loop](#the-loop)
3. [Input](#input)
4. [How it feels](#how-it-feels)
5. [Fights](#fights)
6. [World generation](#world-generation)
7. [Saves](#saves)
8. [Pixel art, lit on the CPU](#pixel-art-lit-on-the-cpu)
9. [The same game in low-poly 3D](#the-same-game-in-low-poly-3d)
10. [Sound and music](#sound-and-music)
11. [Tests, and a bot that finishes the game](#tests-and-a-bot-that-finishes-the-game)

## One game, many platforms

There is no engine underneath. `EmberwickCore` is about 16,000 lines of Swift that need nothing but a few C math functions, not even Foundation. It decides what happens,
draws every picture and makes every sound. Around it is a thin shell for each platform.

```mermaid
flowchart LR
    D["Keys, gamepads, thumbs"] --> S
    subgraph Core["EmberwickCore"]
        S["Session<br/>menu, settings, saves"] -- "4 bytes per step" --> G["Game<br/>the simulation"]
        G -. "read only" .-> P["PixelRenderer"]
        G -. "read only" .-> L["LowPolyRenderer"]
        G -- "what happened" --> A["Synth"]
    end
    P --> O["Mac, Linux, Windows: SDL2 and OpenGL<br/>iPhone: UIKit and OpenGL ES<br/>Browser: WebAssembly and WebGL 2"]
    L --> O
    A --> O
```

The rule that holds it together: **drawing never changes the game.** The two renderers only read it. That is why you can press V in the
middle of a fight and go on in the other look, and why tests can play whole games without drawing anything.

## The loop

The game always advances in steps of 1/60 second, and the screen refreshes whenever it likes.

```
time piles up → take as many whole steps as fit, at most 5 → show a moment between the last two steps
```

- It plays the same on a 60 Hz laptop and a 144 Hz monitor, and is smoother on the second.
- After a stall, such as dragging the window, the lost time is dropped. The game never races to catch up.
- **The same seed and the same input always give the same game.** Every random choice comes from a generator that starts at the seed. Effects
  that only please the eye or the ear have generators of their own.

In the code: [`main.swift`](../Sources/Emberwick/main.swift), [`Game.swift`](../Sources/EmberwickCore/Game/Game.swift)

## Input

Keyboard, gamepad, mouse and touch all end up as the same thing: one stick and seven buttons, in four bytes per step. The simulation
gets nothing else, so a list of them is a complete replay.

![Three journeys, the choice of how hard a new one will be, a new key for the sword, and the map at the end of a journey](pictures/menu.png)

What it takes to make that feel right:

- **No press is lost.** A key that goes down and up again between two steps still counts for one.
- **No press counts twice.** What closes a menu does not also swing the sword. Keys, buttons and even the stick are ignored until they were let go.
- **Every key can be changed**, with up to three for each action. Taking a key that is in use swaps the two. Escape, Enter, Start and
  the D-pad always work, so nobody can lock themselves out.
- **Keys go by their place on the keyboard**, so WASD is in the same spot on a French one. The texts show what is printed on them there.
- **The texts follow your hands.** Pick up a gamepad, and "J" becomes "X" everywhere.
- **On a touch screen**, the joystick appears wherever your thumb lands, and a thumb can slide from one button to the next.
- **Losing the window lets go of every key**, so nobody comes back to a hero who walks on alone.

There is already a notion of seats, each with its own devices. The simulation has one player so far, but the input is ready for more.

In the code: [`Controls.swift`](../Sources/EmberwickCore/Session/Controls.swift), [`Bindings.swift`](../Sources/EmberwickCore/Session/Bindings.swift),
[`Input.swift`](../Sources/EmberwickCore/Game/Input.swift)

## How it feels

Small things that nobody notices unless they are missing:

| | |
|---|---|
| **Hit-stop** | A blow that lands holds everyone still for 3 to 5 steps. Coins and sparks fly on, or it would look like the game had hung. In a crowd, it waits 20 steps before it does so again. |
| **Buffered swings** | A press up to 10 steps early is remembered, and the next swing follows the last without a gap. |
| **Slipping past corners** | Whoever walks into a tree or a post slides around it, up to 9 pixels. Nobody gets caught on a trunk. |
| **Camera** | A spring that eases in and out and never overshoots. It keeps moving through hit-stop and dialogue. |
| **No shake, no blinking** | There is no screen shake, and nothing flashes in and out, not even the hero after a hit. |
| **The last heart** | You hear it beat, faster when only half of it is left, while red closes in from the edges. |
| **Coins** | A heap of them trickles in, one after the other, and each rings higher than the last. |
| **Death** | Your money stays where you fell for as long as it takes you to come back for it. |
| **Monsters** | They only appear outside the largest view a window can have, so a big screen is no advantage. |

In the code: [`PlayerLogic.swift`](../Sources/EmberwickCore/Game/PlayerLogic.swift), [`World.swift`](../Sources/EmberwickCore/World/World.swift) (`slip`)

## Fights

Every attack shows itself before it hurts, and each has an answer: a swing, a spin or a roll.

![Embers in the Cinderwood, slimes falling apart in Mirefen, a golem's ring of ice in Rimefell, and the Hollow King using that ring](pictures/fights.png)

- **Cinderwood:** slimes leave embers where they land. They smoke before they burn, and a swing puts them out.
- **Mirefen:** big slimes fall apart into two, which hop to both sides. Only a spin catches them too.
- **Rimefell:** golems strike the ground, and a ring of ice runs outward. Afterwards they are dazed and take double damage, from whoever rolled through it.
- **The Hollow King** takes up all three once he is losing, one after the other.

A swing in the right moment knocks a bolt back at whoever threw it. Holding the sword back charges a spin. In the shrines the next wave does not wait
for the last straggler, and each shrine you cleanse makes the next one harder.

**There are three difficulties**, chosen when a journey begins. Normal is the one everything was tuned on. On Hard, monsters give less
warning, rest less, shoot faster and come in larger numbers, also beside the paths, and the king has more health. Nightmare goes further,
and once you have an ember, every hit in a shrine or from the king costs half a heart more. The island stays the same.

Three charms trade one strength for another, and only one can be worn at a time. One of them lies behind a puzzle of stones to push onto plates.

![The ruin in the meadow: one of three stones is on its plate, and thorns hold the chest shut](ruin.png)

In the code: [`Enemies.swift`](../Sources/EmberwickCore/Game/Enemies.swift), [`Hazards.swift`](../Sources/EmberwickCore/Game/Hazards.swift),
[`Encounters.swift`](../Sources/EmberwickCore/Game/Encounters.swift), [`Charms.swift`](../Sources/EmberwickCore/Game/Charms.swift)

## World generation

Every island grows from one number, the seed. The same seed always gives the same island, so a save only needs the number and not the map.
Here is an island of the usual size, 512 tiles wide, beside eight of the smallest, to the same scale:

![A large island with four lands, three shrines and winding paths, and eight small ones that all look different](pictures/sizes.png)

**First comes a plan.** Before a single tile is laid, the village gets the middle, and the three shrines go around it, about a third of a turn apart. How
many chests and monsters there are, and what the village charges, also depends on the size of the island.

### 1. The shape of the land

![A round island with straight borders, then with a bent coast, with bent borders, and with ponds](pictures/land.png)

It starts as a circle with a meadow in the middle, and everything around it belongs to the land of the nearest shrine. Then smooth random noise bends the coast,
bends the borders between the lands, and cuts out ponds. The fen gets the most water.

### 2. Everything on it

![Five steps: land and clearings, paths, shrines and village, trees, and at last chests, monsters and secrets](pictures/island.png)

1. **Clearings** for the village and the shrines.
2. **Paths** wind from the village to every shrine. Where one meets water, it gets a straight bridge. Puddles that it only brushes are filled in.
3. **Shrines, the village and hidden huts.** Every gate faces the village. Villagers swap houses until each lives close to where they stand. Every land hides a
   trader far from the paths, and one way there is kept free.
4. **Trees, bushes and rocks.** More noise decides where the woods are dense and where they open up.
5. **Chests, monsters, lamps and secrets.** Chests keep their distance from each other. Most monsters stay away from the paths, so a path is the safer
   way, though not a safe one. The charms come last, in a ruin and in two circles of standing stones.

### 3. From tiles to a landscape

The map is made of squares, but you never see them:

![The same place as plain tiles, with bent edges, with painted ground, and in the finished game](pictures/ground.png)

Noise bends the edges between the tiles, pixel by pixel. Then the ground is painted, with patches of grass, pebbles and blades that hang over the path. This happens
piece by piece, shortly before you get there.

### What makes it work

- **Every island can be finished.** The paths come before anything that could block them. Later things only stand where there is a way around them,
  or where something already stood.
- **Steps do not disturb each other.** Each has random numbers of its own, so changing how trees grow does not move the village.
- **A larger island is not a magnified one.** It has more ponds, more bends and more to find, but a shrine or a house stays the same size.
- **It is quick.** The usual island has about 73,000 things on it and 3,200 places for monsters, and takes about a tenth of a second to build. It draws as
  fast as the smallest, because nothing that runs every frame goes over the whole map.

In the code: [`WorldGenerator.swift`](../Sources/EmberwickCore/World/Generator/WorldGenerator.swift) and the steps beside it,
[`Plan.swift`](../Sources/EmberwickCore/World/Generator/Plan.swift), [`GroundPainter.swift`](../Sources/EmberwickCore/World/GroundPainter.swift)

## Saves

There is no save button. The game saves every five seconds, when you pause and when you leave. A save is a few lines of text. This is a real one,
with its last line cut short:

```
emberwick-save 1                        the version of the format
seed 7                                  enough to grow the whole island again
size 112
layout 1040752396                       a fingerprint of the island
difficulty 0                            normal, hard or nightmare
at 1347 565                             where the hero stands
time 9156                               the hour
health 12 12                            in half hearts
charms -1                               what is worn, and what was found
freed 2                                 whose chest nothing guards any more
belongings 51 2 0 2                     glimmers, strength, cakes, potions
embers 2 3
cleansed 2 3
lit 0
talks 1 1 0 0 1 0 0 0                   who was spoken to, and how often
stats 10547 75 0 19 17 0 3 121 -1
shrine 2 10521                          when it was cleansed
shrine 3 3720
chests
explored 1319 2 109 5 106 7 104 8 …     tiles in a row: unknown, known, unknown …
```

- **Nobody wakes up in the middle of a fight.** Monsters are not saved. A fight that was cut short starts over, and you stand outside the gate.
- **A new version may grow another island from the same seed.** Then the fingerprint does not fit. You keep what you carry and what you achieved,
  and start in the village.
- **Every value is checked.** A test damages a save in 150 random ways, and the game must not crash on any of them.
- **A crash while saving does not cost the old save.** The new file replaces it only once it is complete.
- **What cannot be read is left alone**, since it may come from a newer version. It is never overwritten by itself.
- **Deleting asks first**, and the first choice is always the harmless one.

Settings are text too. They hold only the keys that you changed, so everybody else gets better defaults with a new version.

In the code: [`Save.swift`](../Sources/EmberwickCore/Game/Save.swift), [`Session.swift`](../Sources/EmberwickCore/Session/Session.swift),
[`Settings.swift`](../Sources/EmberwickCore/Session/Settings.swift)

## Pixel art, lit on the CPU

Characters are typed, one letter per pixel. Trees, houses, boulders and the ground are painted by code.

```
.....KKKKKK.....
....KcCCCccK....
...KcCCccccUK...
..KcCccccccUUK..
..KcCkkkkkkcUK..
..KcknFFFFnkUK..
..KckFKFFKFkUK..
```

Sprites know only the number of a color. Light comes last, for every pixel. This is one frame, with its parts switched on one after the other:

![The same evening in four stages](pictures/light.png)

1. **Flat colors**, straight from the palette. The water is only a marker.
2. **Sun.** Every sprite lays its own outline on the ground, away from the sun. The moon does the same at night.
3. **Lamps.** Each one looks in 1,024 directions for what is in its way, so trees and walls block its light, with soft edges.
4. **Water and mist.** Water deepens away from the shore, with foam, ripples and reflections. Mist lies low, and rooftops stand out of it.

Every pixel also remembers **where its object stands**. A treetop is lit like the ground at its trunk, and not like the grass behind it.

![Morning, noon, evening and night in the same place](pictures/day.png)

A day takes five minutes. Shadows turn with the sun, mist is thickest at dawn, and the lamps along the paths are lit at dusk.

**Nothing flickers while the camera moves**, because light, mist and waves are computed at fixed places in the world and never on the screen. For smooth
scrolling, the graphics card gets four images: what is behind the hero, the hero, what is in front, and the interface.

![The four layers](pictures/layers.png)

They move by single screen pixels, which are finer than the pixels of the art. The hero has a layer alone, or they would tremble against the
ground. The interface never moves, so text stays sharp.

In the code: [`Lighting.swift`](../Sources/EmberwickCore/Render/Lighting.swift), [`Compositor.swift`](../Sources/EmberwickCore/Render/Compositor.swift),
[`Water.swift`](../Sources/EmberwickCore/Render/Water.swift), [`Layers.swift`](../Sources/EmberwickCore/Render/Layers.swift)

## The same game in low-poly 3D

![The meadow in the morning, the Cinderwood in the evening, Mirefen at night and Rimefell at noon](pictures/lands.png)

The second renderer reads the same game and builds it out of triangles. There are no model files. Trees are made of big, round clumps, and people and
monsters of smooth, round shapes.

- **Every land has two colors**, one for light and one for shade, for day and for night. Everything moves between them, so a scene holds together.
- **Shadows stand still.** They are looked up by where a ray of sun meets the ground, and the shadow map moves only in whole steps of its own grid.
- **Mist** drifts in banks and parts around you, and the sun draws shafts in it.
- **Everything that stands has a thick black line around it.** The lines are found in the finished picture, in two short steps, where one thing ends and
  another begins.
- **Things are light, half light or dark**, with short steps between, as if painted with three colors.
- **The ground is drawn, not built.** For every pixel, the graphics card works out patches, blades of grass, pebbles, and ridges in snow and sand, at
  fixed places in the world. They are fainter than anything that stands on them.
- **Whatever hides you turns to glass**, in a window that opens and closes softly.
- **Large screens get a smaller picture.** The scene has at most 2560 by 1440 pixels and is stretched, and fewer if the game runs slowly. Text stays sharp.
- **Hills are only for the eye.** The game is played on a plane, so a fight is exactly the same in both looks.

The same shaders run in OpenGL 3.3 on the desktop, OpenGL ES 3.0 on an iPhone and WebGL 2 in the browser.

In the code: [`LowPolyRenderer.swift`](../Sources/EmberwickCore/LowPoly/LowPolyRenderer.swift), [`Shaders.swift`](../Sources/EmberwickCore/LowPoly/Shaders.swift),
[`Figures.swift`](../Sources/EmberwickCore/LowPoly/Figures.swift)

## Sound and music

Every sound is computed, 44,100 times a second, from pulse, triangle, saw, noise and wind.

- **46 effects.** Steps depend on the ground, and every kind of monster falls apart with a sound of its own. The pitch strays a little, because the same
  sound ten times in a row gets on your nerves.
- **Eleven songs.** Every land has one for the day and one for the night. Fights have a driving beat, and the last one is in 5/4.
- **Songs do not flip back and forth.** A new land has to hold you for four seconds before its song starts, and long notes of the last one die away under it.
- **Effects and songs fit together.** The bells in the effects ring notes that suit nearly all the songs.

The songs are tracker patterns, and the [studio](https://zsombornagy.github.io/swift-game/studio.html) can open and change them:

![The tracker playing the boss song](studio-music.png)

In the code: [`Synth.swift`](../Sources/EmberwickCore/Audio/Synth.swift), [`Sounds.swift`](../Sources/EmberwickCore/Audio/Sounds.swift),
[`Music.swift`](../Sources/EmberwickCore/Audio/Music.swift)

## Tests, and a bot that finishes the game

A bot can play the whole game by itself. It greets the villagers, buys what it can afford, opens chests, dodges, clears the shrines and beats the king. It
can only press the buttons that a player has, and it needs a moment to notice a monster, as a person does.

**It knows only what its own map shows.** At first, that is the land around the village. It follows a path to where the known land ends, sees a little
more, and goes on from there, until a shrine comes into view. If there is no path left to follow, it looks around in the wild. It buys
potions only from traders that it has come across.

Here is what it knew of one island when it left the village, when it saw the first shrine, after two shrines, and at the end. The black line is
where it walked:

![Four maps of one small island, with more and more of it uncovered along the paths to the three shrines](pictures/bot.png)

It is still no person. It does not push the stones in the ruin or look for charms, and it never gets bored or curious. Whether the game is fun, only
friends and family can tell.

It is also how difficulty is tuned: change the numbers, let it play 24 islands of each size on every difficulty, and compare. That takes about a
minute, because the games run side by side. On islands of the usual size, this is what it went through, in the middle of 24 games:

| | Normal | Hard | Nightmare |
|---|---|---|---|
| Deaths | 0 | 1 | 11 |
| Minutes | 11 | 15 | 31 |

People take longer, and they learn from dying, which the bot does not.

There are 131 tests for the game and 8 for the studio. Some of what they check:

| | |
|---|---|
| **It can be won** | The bot plays four small islands and a full-size one from the title to the ending. It also finishes a journey that was saved and loaded. |
| **The bot does not peek** | Everything it has not seen is replaced by water, and it must still decide the same. |
| **Every island works** | On 60 islands, everything that matters can be reached. On more than 200, all three charms can. |
| **Every puzzle has a solution** | A solver finds the fewest pushes, and then the hero walks there and makes them. |
| **Replays are exact** | 6,000 steps of random keys, played again from the seed and the input alone, end in the same save. |
| **Looking changes nothing** | The same game, drawn or not, ends the same. |
| **Scrolling does not flicker** | Move the camera, shift the picture back, and at most 0.2% of the pixels may differ. |
| **The camera never lurches** | While the hero runs, turns, stops, swings and gets hit. |
| **No faces fight in 3D** | It looks for faces of different colors in one plane, which would flicker. |

**What it costs.** A frame of pixel art takes 4 to 5 ms on one core, and putting together a frame in 3D about 1 ms, before the graphics card does its part.
A step of the simulation takes less than 0.01 ms, which is why the bot can play whole games in the tests.

In the code: [`Autopilot.swift`](../Sources/EmberwickCore/Game/Autopilot.swift), [`Tests/`](../Tests/EmberwickCoreTests)

---

Most pictures on this page are taken by [`scripts/make-pictures.sh`](../scripts/make-pictures.sh), which plays the game and captures it, so they can be
taken anew when the game changes.
