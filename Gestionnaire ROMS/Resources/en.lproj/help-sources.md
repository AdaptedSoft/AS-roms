# 1. My Folders

In this step you tell the app where your files are. It will read them, and never modify them.

## The three boxes {#cadres}

| Box | What goes in it |
| --- | --- |
| **ROM folders** | The folders that hold the games to analyze. At least one is required. |
| **BIOS folder (optional)** | A folder where your BIOS files are kept, if they are not with the ROMs. |
| **Image folders** | Folders of box art or screenshots you already own. |

## Adding a folder {#ajouter}

Two ways, as you prefer:

- click the button of the box (**Add Folder…**), then choose the folder;
- drag the folder from the Finder and drop it in the box.

You can add several folders to one project, for example an old collection and a newer one: the analysis compares them and spots duplicates.

Subfolders are read too. The .zip, .7z and .rar archives are opened without being extracted to disk.

## Several folders with the same name {#homonymes}

If two folders are both called “nes”, each one is named by the part of its path that tells it apart, for example “ROMS_old/nes”. The full path is shown under the name.

## Access to folders {#acces}

macOS asks for your permission the first time you point to a folder. This permission is remembered between launches.

Each folder carries a mention: **Accessible** or **Access lost**. Access is lost when the folder was moved or renamed, or when its disk is not connected. Reconnect the disk, click **Choose…** to point to its new location, or remove the folder from the project and add it again.

## Removing a folder {#retirer}

**Remove from project** takes the folder off the list. No file is deleted.

## BIOS files {#bios}

Some consoles need a [BIOS](help:glossary#bios) file to work (PlayStation, Saturn, Dreamcast…). BIOS files kept among your ROMs are detected without doing anything. The BIOS box is only useful when they are kept elsewhere.

## Images {#images}

The “images” and “videos” folders kept inside a ROM folder, as RetroBat and Batocera do, are picked up without doing anything. The **Image folders** box is for the other cases: an ES-DE media folder, Skraper output, arcade image packs in .zip format. See the [Images](help:images) page.

## Next step {#suite}

As soon as a ROM folder is added, the **Continue: Catalog (DAT)** button becomes active. See [2. Catalog (DAT)](help:reference).
