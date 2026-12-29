# Animations

**Sit, lie down, dance or work out anywhere, from the game's own list menu.**

A single-player mod for GTA VI on PC.

<!-- Screenshots go here -->

Hold **D-pad left** on foot to open the list, pick a category, then a pose. The pose plays with the game's own way in and out.

Move to stop. The back button goes back one level, then closes the list.

## Features

- **Sit**, **Lie down**, **Dance**, **Workout**, **Activities**, plus **Together** for poses with someone else and **Nearby spot** to use a place close to you.
- Some poses only exist for one of the two characters: the list shows those your character can do.
- A short press on D-pad left still does what the game wants it to do.

## Requirements

- GTA VI **1.0.2.1**. Other versions are not supported.
- [VISE](https://github.com/letilav0/VISE). Developed with a lightly modified 0.9.5, and not tested yet with the standard version.
- Linux with **PengVIn**. For Windows, see below.

## Install

### Linux (PengVIn)

1. Download `animations-1.0.5-pengvin.zip` from the **Releases** page.
2. Extract the `animations` folder into PengVIn's `mods` folder, usually `~/.local/share/PengVIn/mods`.
3. Turn on VISE and Animations in PengVIn, then restart the game.

### Windows

**Experimental: not tested yet.** The mod is made of VISE scripts only, and VISE runs on Windows, so it should work.

1. Download `animations-1.0.5-vise-scripts.zip` from the **Releases** page.
2. Extract it into the folder that already holds VISE's `scripts` folder, and let the folders merge.

If you try it, please open an issue to say how it went.

## Settings

Settings are at the top of the scripts. The names and comments in the code are in French.

- `animations/scripts/animations.luau`: `CATEGORIES` holds the list of poses; `APPUI_LONG` is how long to hold the button (0.5 s).

## Known limits

- Controller only for opening the list.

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
