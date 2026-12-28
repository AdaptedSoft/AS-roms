# Known limits

This page lists what the app does not do, or not yet, so that you are not surprised.

## Projects {#projets}

- Dragging a project from one group to another in the sidebar does not work. Use the “…” button on the project's row.

## Folders {#dossiers}

- Network shares and NAS drives are not supported in this version. Work on an internal or external disk.

## Selection {#selection}

- When the DAT does not tell which versions of a game belong together, they are matched by title. Two different games with exactly the same title would then be mixed up by the “one version per game” rule.
- A multi-disc game is only judged complete if the DAT lists each of its discs.

## Arcade {#arcade}

- In the Selection step, the size shown for a game only counts its own files. The exact size to write is the one given by the simulation.
- A .chd disc shared by a clone and its parent is only copied once, in the parent's folder.
- The DAT of a recent MAME is very large: reading it takes a few seconds at each analysis.
- A game is judged on the content of its files, not on the name of its archive.

## What could not be tried {#essais}

- The app was not tried with RetroBat. The layout it produces follows its conventions, and was recognized by ES-DE.
- The RetroDECK, MiSTer and Analogue Pocket profiles follow each device's documentation. None was tried on the device itself.
- The exported arcade games were started with FBNeo. They were not started with a MAME emulator.
- The location of the samples was not checked in an emulator.

## Installation {#installation}

- The app is not signed by a developer identified with Apple. So macOS asks for a permission at first launch. See the [Notes](help:notice#premier-lancement).

## What the app never does {#jamais}

- It provides no game, no BIOS and no protected DAT.
- It does not modify your original folders. See [Principles](help:principles).
