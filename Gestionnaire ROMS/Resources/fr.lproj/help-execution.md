# 6. Exécution et rapport

À cette étape, l'application écrit réellement dans le dossier cible, en suivant exactement la simulation.

## Avant de lancer {#recap}

Le récapitulatif rappelle le dossier cible, le nombre de jeux et de fichiers, le volume à écrire et la place libre. Cliquez **Lancer la copie**.

Si des fichiers déjà présents doivent être remplacés, une confirmation vous est demandée d'abord.

## Pendant la copie {#copie}

Vous voyez la progression et le fichier en cours. Le bouton **Arrêter** interrompt l'opération proprement.

Chaque fichier est écrit sous un nom provisoire, puis relu et comparé à son [empreinte](help:glossary#hash). Il ne prend son nom définitif que si la vérification réussit. Un fichier qui échoue n'est pas livré, et l'erreur est notée dans le rapport.

Quand vos dossiers et le dossier cible sont sur le même disque, la copie est instantanée et ne prend pas de place supplémentaire. Voir [clone APFS](help:glossary#apfs-clone).

## Reprendre une copie interrompue {#reprise}

Une copie arrêtée, ou coupée par la fermeture de l'application, peut être reprise : le bouton **Reprendre** continue là où elle s'était arrêtée, sans recopier ce qui est déjà fait.

## Annuler une copie {#annuler}

**Annuler cette consolidation…** défait la dernière opération :

- les fichiers qu'elle a écrits sont déplacés dans le dossier « _annulé », rangés par date d'opération ;
- les fichiers qu'elle avait remplacés retrouvent leur place.

Rien n'est effacé. Le dossier « _annulé » reste dans le dossier cible : vous pouvez le vider vous-même quand vous êtes sûr de ne plus en avoir besoin.

## Le rapport {#rapport}

**Exporter le rapport** enregistre un fichier CSV ou PDF de la dernière opération : son état, les comptes, le volume, puis chaque fichier avec sa destination, sa source, ses empreintes et son erreur éventuelle.

## Retrouver les fichiers {#finder}

Les boutons **Ouvrir dans le Finder** mènent au dossier cible et au dossier « _annulé ».

## Et ensuite {#suite}

Votre dossier cible est prêt. Indiquez-le à votre frontend comme dossier de jeux, ou copiez-le sur la machine qui servira à jouer.
