# Principles

These rules do not depend on any setting. They always apply.

## Your sources are read-only {#lecture-seule}

The app never creates, renames, moves or deletes a file in a folder you give it to analyze. It only reads it.

Everything it writes goes to two places only: the target folder you choose in the Destination step, and its own working folder.

## Nothing is ever deleted {#aucune-suppression}

None of your files is erased, anywhere. Undoing a copy deletes nothing either: the written files are moved to an “_annulé” (undone) folder inside the target folder, where you can find them.

## Simulation first {#simulation}

Before any real copy, a simulation shows, file by file, what would be written and where. The simulation writes nothing. The copy is only offered afterwards.

## Verified copies {#verification}

Every copied or converted file is read back after writing and compared with its hash. A file that does not match is reported.

## Internet only when you ask {#reseau}

Everything works offline, except downloads and the update check. The app contacts four sources only, and only when you ask:

| You ask for | Site contacted |
| --- | --- |
| A Redump DAT | redump.org (not encrypted: the site does not offer it) |
| An arcade DAT (MAME 2003-Plus, FBNeo) | GitHub |
| Online images | libretro-thumbnails, then ScreenScraper if you entered an account |
| Whether a new version of the app exists | GitHub |

Any other address is refused by the app itself. There is no analytics and no data is sent. The links to Dat-o-Matic, TOSEC and Progetto-Snaps, like the download page of a new version, open in your browser.

Without a connection, a download shows “No Internet connection” and nothing is changed: run it again once connected.

## Your credentials stay with you {#identifiants}

If you enter a ScreenScraper account, it is stored in the macOS keychain, not in a file.

## Where the app keeps its data {#donnees}

Projects, analysis reports, imported DATs, downloaded images and the journal are stored in the folder macOS reserves for the app, in your personal library.

To open it: **Settings › General** shows its location, with the **Show in Finder** button.

Deleting a project only erases its record and its analysis report. Your ROMs and the target folder are not touched.
