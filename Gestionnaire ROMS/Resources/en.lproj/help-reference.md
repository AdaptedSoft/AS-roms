# 2. Catalog (DAT)

In this step you choose the DAT that describes your collection.

## What is a DAT? {#dat}

A DAT is a catalog: the list of every known game for a machine, with the official name of each of its files and their [hash](help:glossary#hash) (a signature computed from the content). By comparing your files with this catalog, the app can recognize a game even when it is badly named.

DATs are published by groups of volunteers. Each family of machines has its own.

## Which DAT for which machine {#familles}

| Machines | Source | How to get it |
| --- | --- | --- |
| Cartridge consoles (NES, SNES, Game Boy, Mega Drive, N64…) | No-Intro | Download it yourself from the Dat-o-Matic site, then import it. |
| Disc consoles (PlayStation, Saturn, Dreamcast…) | Redump | Downloaded in the app, one machine at a time. |
| Arcade | MAME, MAME 2003-Plus, FBNeo | One DAT per emulator (see below). |
| Retro computers (Amiga, C64, Atari ST…) | TOSEC | Download the full pack yourself from the TOSEC site, then import it. |

> For No-Intro, choose the “P/Clone XML” format on Dat-o-Matic. It alone tells which versions of a game belong together, which lets the Selection step keep only one ([1G1R](help:glossary#1g1r) principle).

## The DAT Library {#bibliotheque}

Imported DATs are kept in the **DAT Library** (⌘⇧D), shared by all your projects. From the Catalog (DAT) step, two buttons lead to it:

- **Import DAT…**: for a DAT file or a .zip or .7z pack you already downloaded. You can also drag it into the window. In a pack, you tick the machines to import.
- **Download DAT files…**: opens the No-Intro and TOSEC sites in your browser, or the Redump and arcade downloads done by the app.

For each DAT, the library shows its source, its version, the number of games and the import date.

## Choosing the project's DAT {#choisir}

Click the DAT that matches the machine in the list. The filter field helps you find it by name. The **Continue: Analysis** button then becomes active.

A project is tied to a single DAT. If you later import a newer version of this DAT, the Analysis step reports it and runs the comparison again.

## Arcade: one DAT per emulator {#arcade}

In arcade, each emulator expects its own version of the games: an archive accepted by MAME 2003-Plus can be refused by a recent MAME. So take the DAT of the emulator you really use to play. See also the [Arcade](help:arcade) page.

**Download DAT files… › Arcade cores** offers the three cases:

- **MAME**: no DAT is published online. Import the file produced by MAME itself, or downloaded from the Progetto-Snaps site.
- **MAME 2003-Plus**: downloaded in one click from GitHub.
- **FBNeo**: the list of published DATs is shown; each one downloads in one click.

## Offline {#hors-ligne}

DATs already imported remain usable without Internet. Only a new download needs a connection.
