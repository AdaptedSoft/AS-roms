# Glossary

The technical words you meet in the app, grouped by theme.

## Files {#fichiers}

### ROM {#rom}

The copy, as a file, of the content of a cartridge, a floppy disk or an arcade board chip. By extension, any game file.

### Archive {#archive}

A file that holds other files, compressed: .zip, .7z, .rar. The app reads inside archives without extracting them.

### Hash {#hash}

A short signature computed from the content of a file (CRC, MD5, SHA-1). Two identical files have the same hash, whatever their name. This is how a game is recognized, and how a copy is verified.

### Dump {#dump}

The result of copying a game from its original medium. A “verified reference copy” was confirmed by several independent copies. A “faulty copy” (bad dump) has errors.

### BIOS {#bios}

A small program specific to a machine, which some emulators need to start games (PlayStation, Saturn, Neo Geo…). It comes as a file, to be placed where the emulator looks for it.

### CHD {#chd}

A format that gathers and compresses, without loss, all the files of a disc game into a single .chd file. Most emulators read it directly.

## Catalogs {#catalogues}

### DAT {#dat}

The catalog of a machine: the list of its known games, with the official name and the hash of each file. The app compares your files with this catalog.

### No-Intro {#no-intro}

The group that publishes the DATs for cartridge consoles. Its DATs are downloaded by hand from the Dat-o-Matic site.

### Redump {#redump}

The group that publishes the DATs for disc consoles. The app downloads them itself.

### TOSEC {#tosec}

The group that publishes the DATs for retro computers, as one full pack.

## Selection {#selection}

### Parent and clone {#parent-clone}

When a game exists in several versions, the DAT names one as the “parent” and the others as “clones”. This link is what tells that two files are the same game.

### One version per game (1G1R) {#1g1r}

The rule that keeps a single version of each game, according to your region and language preferences. Short for “one game, one ROM”, hence 1G1R.

### Region {#region}

The country or area a version of a game was published for: Europe, USA, Japan… It appears in parentheses in the game's name.

### Exception {#exception}

A choice you set by hand on a specific game, “always keep” or “always exclude”. It comes before all the rules.

## Arcade {#arcade}

### Emulator and core {#core}

An emulator is the program that runs the games of an old machine. In RetroArch, RetroBat or Batocera, each emulator is called a “core”.

### MAME, MAME 2003-Plus, FBNeo {#mame}

Three arcade emulators. Each one expects its own version of the games, hence its own DAT.

### Set {#set}

In arcade, the archive of a game, known by a short name (for example “pacman”). It gathers the files taken from the chips of the board.

### Device {#device}

A component shared by several arcade boards (a sound chip, for example), stored in its own archive. The games that depend on it do not start without it.

### Samples {#samples}

Sound recordings that replace, for a few old games, sounds the emulator cannot reproduce.

### Non-merged, split, merged {#layout}

Three ways to arrange arcade games. **Non-merged**: each archive holds everything its game needs. **Split**: a clone's archive only holds its own files, and needs the parent's. **Merged**: clones are stored inside the parent's archive.

## Destination {#sortie}

### Frontend {#frontend}

The program that shows your collection on screen and starts the games: RetroBat, Batocera, ES-DE…

### Device or game software {#profile}

Also called profile: the setting that arranges games, BIOS files and images the way a given frontend expects them.

### Target folder {#target}

The folder you choose to receive the sorted collection. It is the only place, with the app's own folder, where the app writes.

### Simulation {#simulation}

The list, file by file, of what would be written to the target folder. It writes nothing.

### Copy {#consolidation}

The real copy of the selected games to the target folder, with every file verified.

### TorrentZip {#torrentzip}

A standardized way of building a .zip archive: the same content always gives exactly the same file, whatever the tool. Two collections can then be compared without ambiguity.

### APFS clone {#apfs-clone}

An instant copy specific to macOS disks: as long as the original file and its copy are identical, they only take the space of one. Not to be confused with the clone of a game.

### Undo {#undo}

Reverting a copy. The written files are moved to an “_annulé” folder, never erased.
