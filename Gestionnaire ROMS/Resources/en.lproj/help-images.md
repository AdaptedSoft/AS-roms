# Images

The app can find the images of your games, fetch more online, then put them where your frontend expects them.

## Where images come from {#origine}

From two places, in this order of preference:

1. your own image folders, read without ever being modified;
2. the images fetched online at your request, stored in the app's folder.

## Your images {#locales}

An image is tied to a game by its name: the game's name, its file's name, or the short set name for arcade.

Its type is recognized from its name or its folder:

| Layout | How the type is recognized |
| --- | --- |
| RetroBat, Batocera | End of the name: `-thumb` (cover), `-image` (screenshot), `-marquee`, `-video` |
| ES-DE | Folder name: `covers`, `screenshots`, `titlescreens`, `marquees`, `videos` |
| Arcade packs | Name of the folder or of the .zip pack: `snap`, `titles`, `flyers`, `cabinets` |

The “images” and “videos” folders kept with your ROMs are picked up without doing anything. The others are added in the [1. My Folders](help:sources#images) step.

## Viewing the images {#voir}

- A game's **inspector**, in the Selection step, shows one thumbnail per type. Clicking an image shows it in the Finder.
- The **Thumbnail** column of the game list is hidden at the start: right-click the table header to show it.
- **Settings › Images** chooses the types shown, the image used as thumbnail and its size.

Videos are spotted and counted, but are not played in the app.

## Fetching images online {#en-ligne}

In the Selection step, the **Online images…** button fetches the images that are missing. You choose the types (screenshot, cover, title screen) and the games concerned: selected games only, or all games known to the DAT. Then click **Fetch**.

Two sources are queried, and only these:

- **libretro-thumbnails**, always, with no account;
- **ScreenScraper**, in addition, if you entered your account in **Settings › ScreenScraper**. It also provides the game's information: year, publisher, genre, summary. If this tab is greyed out, ScreenScraper is not available in your version yet.

An image already received is never downloaded again. A game the site does not know is not requested again for thirty days.

Without a connection, the search stops by itself. A failure is never remembered as “image not found”: just run the search again.

## Copying images to the output {#sortie}

In the Destination step, **Copy the images of the selected games** adds one image per ticked type, at the location the profile expects:

| Profile | Location |
| --- | --- |
| RetroBat, Batocera | `roms/<machine>/images/` and `roms/<machine>/videos/` |
| ES-DE, RetroDECK | `ES-DE/downloaded_media/<machine>/` |
| MiSTer, Analogue Pocket | no image copied |
| None | `images/` next to the games |

Like any written file, each image is verified after copying, and undoing moves it to “_annulé”.
