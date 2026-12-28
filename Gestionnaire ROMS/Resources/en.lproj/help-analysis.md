# 3. Analysis

In this step the app reads your folders, recognizes each file with the [DAT](help:glossary#dat) and tells you what your collection really holds.

## What the analysis does {#role}

It computes the [hash](help:glossary#hash) of every file, then looks it up in the DAT. So a game is recognized by its content, not by its name.

It reads directly inside .zip, .7z and .rar archives, without extracting anything to disk. It can also read disc games: .cue with its .bin files, .gdi, .ccd, .iso and .chd.

## It starts by itself {#auto}

When you reach the step, the analysis starts without a click when there is no report yet, or when the report no longer matches the project: DAT changed, folder added or removed.

The **Stop** button stops it; what was already computed is kept. A stopped analysis is not restarted behind your back: use **Analyze Again** whenever you want.

Hashes are remembered from one run to the next. A second analysis only recomputes new or modified files: it is much faster than the first.

## Analysis level {#niveau}

| Level | What is computed |
| --- | --- |
| **Quick** | The short hash (CRC), read directly from .zip archives when possible. |
| **Full** | All three hashes (CRC, MD5, SHA-1) for every file. Slower, safer. |

## The status of each file {#statuts}

| Status | What it means |
| --- | --- |
| **Matching** | Content and name both match the DAT. |
| **Misnamed** | The content is right, but the file has another name. The game is recognized anyway. |
| **Incomplete** | Some of the game's files are missing. |
| **Unknown** | The content does not exist in the DAT. |
| **Missing** | The DAT knows this file, your folders do not have it. |
| **Duplicate** | The same file is present several times; each copy is listed with its folder. |

> A misnamed file is never renamed in your folders. It will be copied under its official name into the target folder, in the Copy and Report step.

## The tabs {#onglets}

- **ROMs**: every file found, with its status. The filter accepts a name, a path or a hash.
- **Missing**: what the DAT knows and you do not have.
- **Issues**: corrupt or unreadable archives. They are reported without stopping the analysis.
- **BIOS**: the [BIOS](help:glossary#bios) files known for this machine, and their state: present, invalid, missing.
- **Sets**: for arcade only, the state of each game. See the [Arcade](help:arcade#sets) page.

## Ignored files {#ignores}

Images, videos, .mp3 music, manuals, configuration files and unfinished downloads are not games. They are skipped without being read, so they do not clutter the list of unknown files.

## If a folder holds nothing to analyze {#source-vide}

A banner says so at the top of the step, with two buttons: **Show sources** to fix it, **Remove from project** to take it off the list.

## Exporting the report {#export}

The export menu saves a CSV file (for a spreadsheet) or a PDF: full report, missing ROMs or unknown files.

## Next step {#suite}

When the analysis is finished, **Continue: Selection** becomes active. See [4. Selection](help:selection).
