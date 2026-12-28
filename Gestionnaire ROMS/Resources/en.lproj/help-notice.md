# Installation and first launch notes

## What you need {#configuration}

- A Mac with an Apple chip (M1 or later).
- macOS 15 or later.

## Installing {#installer}

1. Open the downloaded .dmg file.
2. Drag “AS-ROMS” to the Applications folder.
3. Eject the .dmg disk.

## First launch {#premier-lancement}

The app is not signed by a developer identified with Apple. At first launch, macOS therefore refuses to open it and shows a message. This is expected, and only happens once.

1. Start the app once, then close the macOS message.
2. Open **System Settings › Privacy & Security**.
3. Scroll down to the Security section: a line mentions “AS-ROMS”. Click **Open Anyway**.
4. Confirm with your password or Touch ID.

Later launches work normally.

## Permissions requested {#autorisations}

- **Folders**: macOS asks you to point yourself to each folder the app may read or write to. It has access to nothing else.
- **Keychain**: only if you enter a ScreenScraper account.
- **Internet**: only for the downloads you start. See [Principles](help:principles#reseau).

## Your data {#donnees}

Projects, imported DATs, downloaded images and the journal are stored in the app's folder. **Settings › General** shows its location.

## Updating {#mise-a-jour}

The app does not update itself. To find out whether a new version exists, choose **AS-ROMS › Check for Updates…**: the app then looks up the latest published version, and only at that moment. It sends nothing about you or your collection. See [Principles](help:principles#reseau).

If a more recent version exists, the **Open the Download Page** button shows it in your browser. Download it, quit the app, then replace it in the Applications folder. Your projects and your data are kept.

> Up to version 1.0, the app was called “Gestionnaire ROMS”. AS-ROMS installs next to it and finds your projects. Keep only AS-ROMS: quit the old app, then move it to the Trash.

## Uninstalling {#desinstaller}

Move the app to the Trash. Its data stays on the disk: to remove it too, first open its folder from **Settings › General**, then move it to the Trash after quitting the app.

Your ROMs and your target folders are never touched by an uninstall.

## License {#licence}

AS-ROMS is free software, distributed under the GPL version 3 license, without warranty. It provides no game, no BIOS and no protected file: you only manage the files you own.

To begin, read [Getting started](help:getting-started).
