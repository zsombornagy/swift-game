# Themes

A theme changes how Emberwick looks and sounds: its colors, its drawings and its eleven songs. It is one text file, and
holds only what is different.

## Make one

Open the [studio](https://zsombornagy.github.io/swift-game/studio.html). There is nothing to install. It has a sprite
editor, the palette and a tracker, and shows every change in the game itself. Your work stays in your browser until you
press **Save file**. Send that file to whoever looks after the game.

An artist and a musician can work at the same time. Open one file, then press **Add file…** for the other. If both
changed the same thing, the one added last wins.

Good to know:

- **Drawings keep their size.** The game places feet, lights and shadows by it. You can draw in another program: export a PNG,
  and import it again in the same size or a whole multiple. Colors become the nearest ones of the palette.
- **There are 59 colors to draw with.** You can change what they are, but not how many. A change shows everywhere the color is used, also
  in the ground and the interface.
- **Some things are drawn by code**: the sword, the roll, fireballs, the ground and the shrine walls. They follow the palette, but have
  no drawing to edit. Daylight and lamplight stay the same.
- **Some drawings are used in several colors.** The slime is drawn once and recolored for the other lands.
- **Villagers look around and blink** while their eyes are where they were. Draw them elsewhere, and they stay still.
- **Redrawn things only show in the pixel art.** Press V in the game, and it goes on in low-poly 3D, where characters, monsters, trees, houses
  and everything else in the world keep their own shapes. The palette, the water colors, the music and the drawings in the interface
  count there too. The studio always shows the pixel art.
- **Sound effects** are not part of a theme yet.

## Play one

In the browser, add `?theme=pocket` to the address for `pocket.txt` in this folder, or `?theme=draft` for what is open
in the studio. `?theme=art,music` layers two. On the desktop:

```sh
swift run -c release Emberwick --theme docs/themes/pocket.txt
swift run -c release Emberwick --theme art.txt --theme music.txt
```

To offer a theme to everyone, put its file here and its name into `list.txt`.

## The format

`--export-theme` prints the whole game as a theme, which is the best example there is. A file is made of blocks with
an empty line between them. Lines that start with `#` are ignored. The game says what is wrong with a file, with line numbers, and plays on without
that part.

```
name Pocket
by Ann
color K 0E211F

sprite lantern
..K..
.KNK.
KOyOK
KyWyK
KOyOK
.KKK.

glow lantern
.....
.....
.***.
.***.
.***.
.....

song village
bpm 132
rows 12
order 1 2 1 3
instrument 1 Whistle pulse50 volume=8 attack=15 ring=1 hold=45 vibrato=14
instrument 2 Tick noise volume=4 attack=1 from=14000 to=9000 ms=30
pattern 1
B-41. ..... ..... ..... C-42. .....
```

- **color**: a key and six hex digits. `clear1` to `clear3`, `murky1` to `murky3` and `icy1` to `icy3` are the water from the shore outward,
  in most places, in the fen and in the snow.
- **sprite**: one character per pixel, which is the key of its color. A dot is empty.
- **glow**: a star for every pixel that shines in the dark. It comes after its sprite.
- **song**: `title`, `village`, `autumn`, `fen`, `snow`, `battle` or `boss`. `wild` stands for those of `autumn`, `fen` and `snow` that the theme
  does not have. `village-day`, `autumn-day`, `fen-day` and `snow-day` play by day. Without them, the others play day and night. Four rows are a beat. The order lists the patterns to play.
- **instrument**: its number, name and wave (`pulse12`, `pulse25`, `pulse50`, `triangle`, `saw`, `noise`). Volume and hold are in percent,
  attack in milliseconds, ring in rows and vibrato in hundredths of a semitone. With `ms` it is a drum, which slides `from` one frequency
  `to` another and ignores the note.
- **pattern**: a line for each row with six notes. `C#41F` is the note, its octave, the instrument and the volume, the last two
  as hex digits. A dot for the volume is full. `.....` is nothing, and `==...` ends the note before.
