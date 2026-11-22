# Getting started

Gestionnaire ROMS analyzes a ROM collection, compares it with a reference file called a [DAT](help:glossary#dat), helps you choose what to keep, then writes a clean folder, ready for RetroBat, Batocera or ES-DE.

> Your original folders are never modified. Everything the app writes goes to a target folder you choose, and nothing is written there without a simulation first.

## One project per collection {#projet}

A project matches one collection: “NES”, “Saturn”, “Arcade”… To create one, click **New Project…** (⌘N) and give it a name. The system and the DAT are chosen afterwards.

Projects are listed in the sidebar, on the left. Clicking a project opens it and unfolds its six steps.

## The six steps {#parcours}

| Step | What you do there |
| --- | --- |
| 1. [Sources](help:sources) | You point to the folders that hold your ROMs. |
| 2. [Reference](help:reference) | You choose the DAT that describes the machine. |
| 3. [Analysis](help:analysis) | The app recognizes each ROM and tells what is present, missing, duplicated or unknown. |
| 4. [Selection](help:selection) | You choose the games to keep: regions, one version per game, exclusions. |
| 5. [Output](help:output) | You choose the target folder and its layout; a simulation shows what would be written. |
| 6. [Execution and Report](help:execution) | The app copies, verifies every file and produces a report. Everything can be undone. |

To move forward there is a single button, always at the top right: **Continue:** followed by the name of the next step (⌘]). It is dimmed until the step is ready; hover over it to read what is missing.

## A first try {#essai}

The easiest start is a cartridge console, for example the NES.

1. Create a project named “NES”.
2. Sources step: add the folder that holds your NES ROMs.
3. Reference step: import the NES DAT (the [Reference](help:reference) page explains where to find it), then select it.
4. Analysis step: it starts by itself. Wait for the summary.
5. Selection step: keep the proposed settings for a first try.
6. Output step: choose an empty target folder. The simulation starts by itself and lists the files that would be written.
7. Execution step: start the copy, then read the report.

## Finding your way in the window {#fenetre}

- **Sidebar** (left): your projects, and the six steps of the open project. Each step carries a badge: to do, in progress, done, to review.
- **Central area**: the step on display.
- **Inspector** (right): details of the project, or of the game selected in the Selection step. Show or hide it with the button at the top right.
- **“?” button** in the toolbar: opens the help on the page of the step on display.

## Going back {#retour}

You can go back to an earlier step at any time, by clicking it in the sidebar or with ⌘[. Nothing is lost: the following steps simply become “to review”.

To learn the rules the app always follows, read the [Principles](help:principles) page. An unknown word? See the [Glossary](help:glossary).
