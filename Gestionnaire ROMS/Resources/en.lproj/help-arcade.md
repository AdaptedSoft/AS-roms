# Arcade

Arcade games are not handled like console games. This page gathers what is specific to them, step by step.

## Why arcade is different {#different}

On a console, a game is a file. In arcade, a game is a [set](help:glossary#set): an archive that gathers several files, some of which are shared with other games.

- A game can depend on a **parent**: the reference version, from which it reuses part of the files. See [parent and clone](help:glossary#parent-clone).
- It can depend on a [BIOS](help:glossary#bios), like the Neo Geo.
- It can need [devices](help:glossary#device), .chd discs or [samples](help:glossary#samples).

Finally, each emulator expects its own version of the sets.

## The right DAT {#dat}

Take the DAT of the emulator you really use to play: MAME, MAME 2003-Plus or FBNeo. The [2. Catalog (DAT)](help:reference#arcade) page explains how to get it.

## Analysis: the Sets tab {#sets}

Each file is recognized by its content, whatever archive it is stored in. The **Sets** tab gives the state of each game:

| State | What it means |
| --- | --- |
| **Complete** | Every required file exists in your folders, including those of the parent and of the devices, and the BIOS it depends on is usable. |
| **Partial** | Some of the game's own files are there, but some are missing. |
| **Missing** | None of the game's own files. |

The **Missing dependencies** column names the BIOS or device that is lacking. The **Kind** filter separates games, BIOS and devices.

> An arcade BIOS often gathers several interchangeable variants (Europe, Japan…), only one of which is used at a time. It is judged usable as soon as its common files are there with at least one complete variant. Missing variants do not make your games incomplete.

The summary also tells how your collection is arranged today. See [non-merged, split, merged](help:glossary#layout).

## Selection {#selection}

The list only shows the playable games present in your folders. BIOS and devices are not listed: those your games need will be added automatically to the output.

Each game carries its title, the short name of its set, the year, the manufacturer, the number of players and buttons, and the screen orientation.

The **Exclude** panel gains an **Arcade** column: horizontal or vertical screen, well-emulated games only, minimum number of players and buttons.

The **Lists…** button offers ready-made selections:

- **Themed criteria**: vertical screen, 4 buttons or more, multiplayer, well emulated.
- **Classics**: Top 50, Top 200, best of the 80s and of the 90s.
- **Import a CSV list…**: your own list, one game per line, by set name or by title.

Before applying a list, the assistant shows the games of the list that your collection lacks. This report can be exported as CSV.

The “one version per game” rule prefers the parent set to its clones, for the same region.

## Destination: the Arcade sets section {#sortie}

**Set layout** decides what each archive holds:

| Layout | Content of the archives |
| --- | --- |
| **Self-contained (non-merged), recommended** | Each game is self-contained: its archive holds all its files, including those of the parent. |
| **Separate (split)** | A clone's archive only holds its own files. The parent's archive is exported with it. |
| **Grouped (merged)** | Selected clones are stored inside their parent's archive. |

**Complete games only** does not export a game that lacks a file, a disc or a device. The simulation lists the games left out for this reason.

Each archive is rebuilt from the DAT: files are taken wherever they are in your folders, stored under their official name, then verified.

## What is added automatically {#annexes}

| Files | Location in the target |
| --- | --- |
| BIOS archives (neogeo.zip…) and device archives | With the games |
| .chd discs | In a subfolder named after the game |
| Samples | `bios/<emulator>/samples/` |

The games folder depends on the emulator: `roms/mame` for MAME and MAME 2003-Plus, `roms/fbneo` for FBNeo.

A usable but incomplete BIOS is exported with the files found; the simulation flags it with the note “optional variants missing”.

The limits specific to arcade are on the [Known limits](help:limits#arcade) page.
