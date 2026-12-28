# 4. Selection

In this step you decide which games will be copied to the target folder. Nothing is written yet.

## The game list {#liste}

The list shows the games present in your folders. Each game's name is split into columns: title, region, languages, version, categories. Right-click the table header to choose the columns shown; this choice is remembered.

Each row starts with a checkbox: **checked**, the game is kept; **unchecked**, it is excluded. The **Reason** column says why a game is left out.

## Three rules, in this order {#ordre}

1. **Exclusions** leave out whole families of games.
2. **One version per game** keeps a single copy when a game exists in several versions.
3. The **exceptions** you set by hand come before everything else.

## Exclude {#exclure}

The **Exclude** button opens a panel of checkboxes:

- **Categories**: betas, prototypes, demos, hacks, unlicensed games, faulty copies…
- **Genres**: guessed from the title (cards, mahjong, casino…).
- **Regions**: those that exist in your collection. A “Japan, USA” game stays as long as one of its regions is kept.
- **Other rules**: complete games only, verified reference copies only, unknown files excluded or included.

At the start, faulty copies and unknown files are excluded, and only complete games are kept.

## One version per game {#une-version}

The same game often exists in several versions: Europe, USA, Japan, revisions. This rule, often called [1G1R](help:glossary#1g1r), keeps only one.

The version kept is the one that best matches your preferences, in this order: region, language, video standard, verified reference copy, complete game, latest revision.

A **preset** sets these preferences in one click: France, Europe, USA or Japan. The **Rules…** button lets you adjust everything, including the order of the criteria.

The discs of a multi-disc game always stay together.

## Exceptions {#exceptions}

To force a specific game, two exceptions: **Always keep** and **Always exclude**. Three ways to set them:

- the row's checkbox;
- a right-click on one or several rows;
- the game's inspector, on the right.

An exception applies to every disc of the game. It stays with the project.

When several rows are selected, checking or unchecking one of them acts on all of them. To keep only a few games: show **All**, click in the list, press ⌘A, uncheck one box, then check the games you want.

Checking a game the rules already keep creates no exception. With **One version per game**, unchecking the kept version may check another version of the same game.

## Sorting what you see {#affichage}

Above the list: a filter by name, region or parent; the **Displayed region** menu; the **All**, **Kept** or **Excluded** display. These controls only change the display, not the selection.

The summary gives the number of selected games, of files, and the total size.

## Unknown files {#inconnus}

Files the DAT does not know are not mixed with the games. A line gives their number, with the **Show unknown files** button. They are only copied if you choose **Include unknown files** in the Exclude panel.

## Saved filters {#filtres}

The **Filters** menu saves your settings under a name, to apply them again to another project. Exceptions are not part of it: they belong to each collection.

## Images and arcade {#plus}

- The **Online images…** button fetches the images that are missing. See the [Images](help:images#en-ligne) page.
- For an arcade collection, the **Lists…** button offers ready-made selections. See the [Arcade](help:arcade#selection) page.

## Next step {#suite}

**Continue: Destination** leads to the choice of the target folder. See [5. Destination](help:output).
