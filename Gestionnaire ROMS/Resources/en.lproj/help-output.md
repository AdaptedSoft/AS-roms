# 5. Output

In this step you decide where and how the selected games will be written. A simulation shows the result before any copy.

## Target folder {#cible}

Click **Choose…** and point to the folder that will receive the collection, preferably an empty one. Everything the app writes goes to this folder, and nowhere else.

## Frontend profile {#profil}

The [profile](help:glossary#profile) arranges the games the way your [frontend](help:glossary#frontend) expects.

| Profile | Where games go |
| --- | --- |
| **RetroBat** | `roms/<machine>/`, BIOS files in `bios/` |
| **Batocera** | `roms/<machine>/`, BIOS files in `bios/` |
| **ES-DE / RetroDECK** | `ROMs/<machine>/` |
| **None (plain folder)** | directly in the target folder |

The name of the machine's folder (nes, snes, psx…) is derived from the project's DAT.

## Output format {#format}

| Format | Effect |
| --- | --- |
| **Copy as is** | Each file is copied as it is. A misnamed file gets its official name back. |
| **Zip** | One archive per game, in [TorrentZip](help:glossary#torrentzip) format. |
| **7z** | One archive per game, more compact. |
| **CHD conversion** | For disc games: one lossless [CHD](help:glossary#chd) file per game. |

Only the formats useful to the project are offered: CHD conversion only appears if it holds disc games.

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

When the simulation suits you, **Continue: Execution and Report** leads to the copy. See [6. Execution and Report](help:execution).
