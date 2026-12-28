# 6. Copy and Report

In this step the app really writes to the target folder, following the simulation exactly.

## Before starting {#recap}

The summary recalls the target folder, the number of games and files, the volume to write and the free space. Click **Start copying**.

If files already present must be replaced, you are asked to confirm first.

## During the copy {#copie}

You see the progress, the estimated time left and the current file. The **Stop** button interrupts the operation right away, without leaving an incomplete file. The Mac does not go to sleep during the copy, and the app warns you if you quit before the end.

Each file is written under a temporary name, then read back and compared with its [hash](help:glossary#hash). It only gets its final name if the check succeeds. A file that fails is not delivered, and the error is noted in the report.

If the conversion of a game to .chd fails, its original files are copied instead, and the reason is shown in the result.

When your folders and the target folder are on the same disk, the copy is instant and takes no extra space. See [APFS clone](help:glossary#apfs-clone).

## Resuming an interrupted copy {#reprise}

A copy that was stopped, or cut by closing the app, can be resumed: the **Resume** button continues where it stopped, without copying again what is already done. It keeps the original settings and target folder, even if you have changed them since.

## Undoing a copy {#annuler}

**Undo this copy…** reverts the last copy:

- the files it wrote are moved to the “_annulé” folder, arranged by copy date;
- the files it had replaced get their place back.

A file you changed since the copy stays in place: it is listed in the result. If some files could not be moved, the **Undo again…** button lets you finish. A copy that was undone, even partly, can no longer be resumed.

The target disk must be connected. Nothing is erased. The “_annulé” folder stays in the target folder: you can empty it yourself when you are sure you no longer need it.

## The report {#rapport}

**Export report** saves a CSV or PDF file of the last copy: its state, the counts, the volume, then each file with its destination, its source, its hashes and its error if any.

## Finding the files {#finder}

The **Show in Finder** buttons lead to the target folder and to the “_annulé” folder.

## And then {#suite}

Your target folder is ready. Give it to your frontend as its games folder, or copy it to the machine you will play on.
