# AS-ROMS

*Formerly “Gestionnaire ROMS” (version 1.0).*

*[Version française](README.fr.md)*

AS-ROMS is a native macOS application that analyses, sorts and verifies collections of emulator ROMs. It compares the files you own with reference lists (DAT files), helps you choose what to keep, then builds a clean folder ready for a frontend.

It ships no game, no BIOS and no DAT file: you only manage files you already own.

## What it does

- **Reads several source folders together**, including for the same system, and reports duplicates between them.
- **Compares your files with DAT files**: No-Intro (cartridge consoles), Redump (disc consoles), MAME, MAME 2003-Plus and FBNeo (arcade), TOSEC (retro computers).
- **Understands the usual formats**: bare ROMs, `.zip`, `.7z` and `.rar` archives, `.bin/.cue`, `.gdi`, `.ccd`, `.iso` and `.chd`, read without extracting them.
- **Helps you select**: one version per game (1G1R principle), categories, saved filters, manual choices.
- **Handles arcade sets**: set status (complete, partial, missing), parent and BIOS ROMs, rebuilding as non-merged sets.
- **Builds the output folder** for RetroBat, Batocera, ES-DE, RetroDECK, MiSTer, Analogue Pocket or a plain folder, with optional conversion to `.zip` (TorrentZip), `.7z` or `.chd`.
- **Finds images** in your own folders and on libretro-thumbnails.
- **Exports and imports a project** as a small file, to find it again on another Mac.
- **Produces reports** in CSV and PDF.
- **Includes its own help**, in English and French, available offline.

## Principles that never change

- **Source folders are read-only.** The application never creates, renames, moves or deletes a file in a folder you give it to analyse.
- **Nothing of yours is ever deleted.** Undoing an operation moves the copied files into an `_annulé` folder.
- **Simulation first.** Before any real copy, the application shows file by file what will be done, without writing anything.
- **Verified copies.** Every copied or converted file is read back and compared with its checksum.
- **No telemetry.** The application only contacts the reference sites listed below, and only when you ask it to. A built-in guard refuses any other address.

## Requirements

- A Mac with Apple silicon (M1 or later).
- macOS 15 or later.

## Installing

1. Download the `.dmg` file from the [releases page](https://github.com/AdaptedSoft/AS-roms/releases).
2. Open it and drag "AS-ROMS" into the Applications folder.
3. Eject the disk image.

### First launch

The application is not signed by a developer registered with Apple, so macOS refuses to open it the first time. This is expected and happens only once.

1. Launch the application once, then close the macOS message.
2. Open **System Settings › Privacy & Security**.
3. Scroll down to the Security section: a line mentions "AS-ROMS". Click **Open Anyway**.
4. Confirm with your password or Touch ID.

The same notice is in the application, under **Help › Installation and First Launch Notes**.

### Updating

The application never updates itself. Choose **AS-ROMS › Check for Updates…** to see whether a newer version has been published; it then offers to open the download page in your browser.

## Network access

Nothing is sent about you, your collection or your Mac. The application connects only when you start one of these actions:

| Action | Site contacted |
| --- | --- |
| Downloading Redump DAT files | redump.org |
| Downloading MAME 2003-Plus and FBNeo DAT files | GitHub (libretro repositories) |
| Downloading images | thumbnails.libretro.com |
| Images and game details, if you enter an account | screenscraper.fr |
| Checking for updates | GitHub (this repository's releases) |

No-Intro, MAME and TOSEC DAT files are imported from files you download yourself.

ScreenScraper also requires developer credentials specific to the application. The published builds do not contain any: in them, images come from your folders and from libretro-thumbnails only.

## Building from source

You need Xcode 16 or later.

```bash
git clone https://github.com/AdaptedSoft/AS-roms.git
```

Open `Gestionnaire ROMS.xcodeproj` and build the "Gestionnaire ROMS" scheme. The business logic lives in the local Swift package `RomCore`, which has its own tests:

```bash
cd RomCore && swift test
```

To use ScreenScraper in your own build, copy `Config/Secrets.example.xcconfig` to `Config/Secrets.xcconfig` and enter the developer credentials you obtained from screenscraper.fr. That file is ignored by Git.

[GUIDE.md](GUIDE.md) (in French) explains how the application works, step by step.

## Licence

AS-ROMS is free software, distributed under the [GNU General Public License version 3](LICENSE), without any warranty.

### Third-party components

| Component | Use | Licence |
| --- | --- | --- |
| [libchdr](https://github.com/rtissera/libchdr) | Reading `.chd` files | BSD-3-Clause |
| LZMA SDK 26.02 | LZMA decoding inside `.chd` files | Public domain |
| Zstandard 1.5.7 | Zstandard decoding inside `.chd` files | BSD-3-Clause |
| dr_flac | FLAC decoding inside `.chd` files | Public domain or MIT-0 |
| libarchive (provided by macOS) | Reading `.7z` and `.rar` archives | BSD-2-Clause |
| zlib (provided by macOS) | Deflate compression | zlib |

Their sources and licence texts are in `RomCore/Sources/CLibChdr`. All these licences are compatible with the GPLv3.

### Icon

The application icon is an image produced with an image generator, then retouched for this project.

### Trademarks and data

This project is not affiliated with No-Intro, Redump, MAME, FBNeo, TOSEC, libretro, ScreenScraper, RetroBat, Batocera or ES-DE, nor with any console or game publisher. Names of systems and games belong to their respective owners. DAT files and images remain the property of the projects that publish them.
