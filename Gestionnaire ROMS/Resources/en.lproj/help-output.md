# 5. Destination

In this step you decide where and how the selected games will be written. A simulation shows the result before any copy.

## Target folder {#cible}

Click **Choose…** and point to the folder that will receive the collection, preferably an empty one. Everything the app writes goes to this folder, and nowhere else.

This folder must be separate from those of your project (ROMs, BIOS, images). The app refuses a folder that is one of them, that is inside one or that contains one: your original files stay safe.

## Device or game software {#profil}

This [profile](help:glossary#profile) arranges the games the way your [frontend](help:glossary#frontend) expects.

| Profile | Where games go |
| --- | --- |
| **RetroBat** | `roms/<machine>/`, BIOS files in `bios/` |
| **Batocera** | `roms/<machine>/`, BIOS files in `bios/` |
| **ES-DE** | `ROMs/<machine>/`, BIOS files in `bios/` |
| **RetroDECK** | `roms/<machine>/`, BIOS files in `bios/`; the target is the “retrodeck” folder |
| **MiSTer FPGA** | `games/<machine>/`, with the BIOS files |
| **Analogue Pocket** | `Assets/<machine>/common/`, with the BIOS files |
| **None (plain folder)** | directly in the target folder |

The name of the machine's folder (nes, snes, psx…) is derived from the project's DAT.

### MiSTer and Analogue Pocket {#appareils}

As the target, choose the root of the SD card, or an empty folder whose content you then copy to the card.

- **Archives.** MiSTer reads `.zip` for cartridge games, but neither `.7z` nor `.rar`. The Pocket reads no archive at all. The games concerned are extracted during the copy; your archives do not change.
- **Disc games.** Each game has its own folder, which holds all its discs. The Pocket cannot read `.chd`: the simulation lists the games left out.
- **BIOS.** Files are renamed the way the device expects. The simulation reports those that are not copied.
- **Arcade.** MiSTer receives MAME archives in `games/mame/`, without `.chd` disks or samples. Its own `.mra` files, installed by its updater, start the games. The Pocket is not supported for arcade.
- **Images.** None are copied, as these devices do not show any.
- **Missing machine.** If no place is known for the machine, nothing is copied and the simulation says so.

## Output format {#format}

| Format | Effect |
| --- | --- |
| **Copy as is** | Each file is copied as it is. A misnamed file gets its official name back. |
| **Zip** | One archive per game, in [TorrentZip](help:glossary#torrentzip) format. |
| **7z** | One archive per game, more compact. |
| **CHD conversion** | For disc games: one lossless [CHD](help:glossary#chd) file per game. |

When an archive holds several games, or a game is spread over several archives, the files of the wanted game are extracted during an exact copy. A BIOS stored in an archive is delivered extracted. Anything that cannot be copied is announced in the simulation and in the report.

Only the formats useful to the project and readable by the chosen profile are offered: CHD conversion only appears if it holds disc games.

## Sorting subfolders {#sous-dossiers}

Games can be arranged in subfolders: by letter (A, B… and # for titles starting with a digit), by region, by publisher or by year. If you tick several criteria, they nest in the order in which you ticked them.

## BIOS {#bios}

**Copy found BIOS files to bios/** adds to the output the BIOS files recognized by the analysis, under the name the emulator expects. The checkbox only appears if BIOS files were found.

## Images {#images}

**Copy the images of the selected games** adds, for each game, one image per ticked type, placed where the frontend looks for it. See the [Images](help:images#sortie) page.

## Replace files already present {#remplacer}

Unticked at the start: a file that already exists in the target folder is not touched. Ticked, the existing file is set aside in the “_annulé” folder before being replaced. It is never erased.

## The simulation {#simulation}

The simulation runs by itself as soon as a target folder is chosen, and runs again at every change of setting. It writes nothing.

It lists each file with its state:

| State | What it means |
| --- | --- |
| **To write** | The file will be created. |
| **Already present** | It already exists in the target, there is nothing to do. |
| **Present, different size** | A file with the same name exists, with other content. |

The totals give the number of games, of files to write, the volume and the free space on the target disk. The **Notes** column points out special cases.

Rules applied:

- a single copy of each file, even if the game is present in several folders;
- unknown files are only copied if the selection includes them;
- the same simulation on the same files always gives the same list.

The **Read the target again** button is only useful if you changed the target folder by hand in the meantime.

## Arcade {#arcade}

For an arcade collection, the format and the subfolders are replaced by the **Arcade sets** section. See the [Arcade](help:arcade#sortie) page.

## Next step {#suite}

When the simulation suits you, **Continue: Copy and Report** leads to the copy. See [6. Copy and Report](help:execution).
