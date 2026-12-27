# Cold Ward

![The menu of Cold Ward: something stands at the end of a dark green corridor](docs/menu.jpg)

A first person horror shooter. You wake up in the mortuary under a dark hospital, a voice on the radio tells you
that everyone is dead, and something is walking in the corridor. Very bloody.

Made with Godot 4.8. Every model, texture, sound and animation is made by the scripts in `tools/`.

## Pictures

All taken in the game. Blood ahead.

| | |
|---|---|
| ![A figure comes through the mortuary door](docs/door.jpg) | ![A nurse with an open skull swings at you](docs/nurse.jpg) |
| Something opens the mortuary door | Four kinds of enemy, each moves its own way |
| ![Blood sprays from a hit](docs/hit.jpg) | ![The shotgun fires](docs/shotgun.jpg) |
| Every hit leaves a wound where it landed | The shotgun |
| ![A hand pushes a shell into the shotgun](docs/loading.jpg) | ![The ward with its curtains, in blue moonlight](docs/ward.jpg) |
| Loaded by hand, shell by shell | Ward 3 |
| ![The operating theatre](docs/theatre.jpg) | ![A flooded brick tunnel in red light](docs/tunnel.jpg) |
| The operating theatre | The flooded tunnel |

![The plant room with its old boilers](docs/plant.jpg)

## Play

Double-click `Play.bat`. It looks for the engine in `../godot-engine/bin/Godot_v4.8-stable_win64.exe`.
You can also open `project.godot` in the Godot 4.8 editor and press F5. The first start takes a few minutes, because
Godot has to prepare the pictures and sounds; after that it takes about five seconds.

| Key | |
|---|---|
| W A S D, Shift, C | move, run, crouch |
| Left click, right click, R | shoot, aim, reload |
| 1 2 or wheel | change gun |
| V | shove them off |
| E | use, pick up, read |
| F, H | torch, bandage yourself |
| Tab, Esc, F11 | what to do next, pause, window |

If it does not run smoothly, turn down *Picture quality* in the settings.

## What is where

| Folder | |
|---|---|
| `scripts/` | the game. `game.gd` starts everything, `story.gd` is the plot and survival mode, `monster.gd` moves and hurts them, `arms.gd` moves your hands |
| `shaders/` | skin, blood, water, curtains, the picture itself |
| `assets/` | what the tools made |
| `tools/` | Blender and Python scripts that make the assets |

## Make the assets again

Needs Blender 5.3 (`blender` below) and Godot 4.8 (`godot`). Nothing here is needed to play.

The words after `--` say which parts to make.

    blender -b -P tools/textures.py                                                    all surfaces
    blender -b -P tools/blood.py -- splat spray drip pool                              blood stains
    blender -b -P tools/models.py -- pistol shotgun room                               guns, first room
    blender -b -P tools/hospital.py -- hall ward theatre link plant doors props curtains
    blender -b -P tools/hands.py -- (a function name in the file)                      your hands and their grips
    blender -b -P tools/bodies.py -- man_dana                                          a body, seen from near
    blender -b -P tools/bodies.py -- lo man_dana                                       the same, simpler, for shadows
    godot --path . --resolution 320x180 -s res://tools/bake.gd -- man_dana man_dana_lo   makes them ready for the game
    powershell -File tools/voices.ps1 -lines assets/lines.json -out tools/raw          the voices, spoken by Windows
    blender -b -P tools/sounds.py -- guns flesh voice world shotgun steps breaks doors body loops speech

## Test

    godot -- --test some/folder gore

plays one scene of `scripts/selftest.gd` by itself, checks it and leaves pictures in the folder.

The voices are the ones built into Windows. They are fine for playing at home, but need to be replaced before the
game is sold or published.
