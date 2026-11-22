# 6. Execution and Report

In this step the app really writes to the target folder, following the simulation exactly.

## Before starting {#recap}

The summary recalls the target folder, the number of games and files, the volume to write and the free space. Click **Start copying**.

If files already present must be replaced, you are asked to confirm first.

## During the copy {#copie}

You see the progress and the current file. The **Stop** button interrupts the operation cleanly.

Each file is written under a temporary name, then read back and compared with its [hash](help:glossary#hash). It only gets its final name if the check succeeds. A file that fails is not delivered, and the error is noted in the report.

When your folders and the target folder are on the same disk, the copy is instant and takes no extra space. See [APFS clone](help:glossary#apfs-clone).

## Resuming an interrupted copy {#reprise}

A copy that was stopped, or cut by closing the app, can be resumed: the **Resume** button continues where it stopped, without copying again what is already done.

## Undoing a copy {#annuler}

**Undo this consolidation…** reverts the last operation:

- the files it wrote are moved to the “_annulé” folder, arranged by operation date;
- the files it had replaced get their place back.

Nothing is erased. The “_annulé” folder stays in the target folder: you can empty it yourself when you are sure you no longer need it.

## The report {#rapport}

**Export report** saves a CSV or PDF file of the last operation: its state, the counts, the volume, then each file with its destination, its source, its hashes and its error if any.

## Finding the files {#finder}

The **Show in Finder** buttons lead to the target folder and to the “_annulé” folder.

## And then {#suite}

Your target folder is ready. Give it to your frontend as its games folder, or copy it to the machine you will play on.
