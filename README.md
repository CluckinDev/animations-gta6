# Animations

**Sit, lie down, dance or work out anywhere, from the game's own list menu.**

A single-player mod for GTA VI on PC.

![Sit anywhere](media/1-sit.gif)

![The list](media/2-list.gif)

![On the beach](media/beach.jpg)

On foot, open the list, pick a category, then a pose. The pose plays with the game's own way in and out.

| | Open the list |
|---|---|
| PlayStation controller | Hold **Circle**, then press **D-pad left** |
| Xbox controller | Hold **B**, then press **D-pad left** |
| Keyboard (Windows and Linux) | Hold **Ctrl**, then press **Left arrow** |

Move to stop. The back button goes back one level, then closes the list.

## Features

- **Sit**, **Lie down**, **Dance**, **Workout**, **Activities**, plus **Together** for poses with someone else and **Nearby spot** to use a place close to you.
- Some poses only exist for one of the two characters: the list shows those your character can do.
- **The keyboard shortcut can be changed** in one small file. See [Change the keyboard shortcut](#change-the-keyboard-shortcut).

## Works with

Optional: each mod also runs on its own.

- [Infractions](https://github.com/CluckinDev/infractions-gta6): an officer who sees the **Pee** pose can fine you.
- [Undercover](https://github.com/CluckinDev/undercover-gta6): **Nearby spot** helps you blend in while disguised.

## New in 1.5.1

- **Workouts count.** Hold an exercise for a minute (a minute and a half for Stretch) and it counts as a training session in the game's own Fitness, strength or cardio, once a day for each. Linux only.

## Requirements

- GTA VI **1.0.2.1**. Other versions are not supported.
- [VISE](https://github.com/letilav0/VISE) **0.9.5 or newer**. Developed with a lightly modified 0.9.5. Everything the mod asks of VISE also exists in 1.5.1, the latest version, but it has not been tested with it in the game.
- Linux with **PengVIn**. For Windows, see below.

## Install

### Linux (PengVIn)

1. Download `animations-1.5.1-pengvin.zip` from the **Releases** page.
2. Extract the `animations` folder into PengVIn's `mods` folder, usually `~/.local/share/PengVIn/mods`.
3. Turn on VISE and Animations in PengVIn, then restart the game.

### Windows

**Experimental: not tested yet.** Almost everything is made of VISE scripts, and VISE runs on Windows, so it should work. Only the small Linux module is missing: without it, workouts do not count as training.

1. Download `animations-1.5.1-vise-scripts.zip` from the **Releases** page.
2. Extract it into the folder that already holds VISE's `scripts` folder, and let the folders merge.

If you try it, please open an issue to say how it went.

## Settings

Settings are at the top of the scripts. The names and comments in the code are in French.

- `animations.luau`: `CATEGORIES` holds the list of poses.

## Change the keyboard shortcut

1. Open `animations_keys.luau` with Notepad or any text editor.
   - Windows: `scripts/lib/animations_keys.luau`
   - Linux: `animations/scripts/lib/animations_keys.luau`
2. Change the names between the quotes:

   ```lua
   return {
       HOLD = "CTRL",
       PRESS = "LEFT",
   }
   ```

   For a single key, leave the first one empty: `HOLD = ""`, `PRESS = "K"`. The names you can use are listed in the file.
3. Save, then restart the game.

Keep a copy of this file when you update the mod. The controller shortcut is not in this file.

## Build from source

`./build.sh` compiles the small native module with any C compiler and puts the archives in `dist/`.

## Make it yours

Fork it, take it apart, fix what bothers you, or use it as the starting point for your own mod. You do not need to ask. The licence only asks that you keep the credits and share your version's source under the same terms.

## Credits

- [Kerosene](https://github.com/ACDevkit/Kerosene) (MIT): scenario codes and names
- [ViceHook](https://github.com/0x000NULL/vicehook) (MIT): names of the two-person clips
- PengVIn (GPL-3.0): `pengvin_mod.h`, the mod interface
- [VISE](https://github.com/letilav0/VISE) by letilav0 (MIT): the script engine this mod runs on

Vibe-coded with Claude, tested in the game by hand.

## Licence

[GPL-3.0-or-later](LICENSE). Third-party notices are in [`licenses`](licenses).

This is an unofficial fan project, not affiliated with Rockstar Games or Take-Two Interactive. It contains no game files.
