# Limites connues

Cette page liste ce que l'application ne fait pas, ou pas encore, pour que vous ne soyez pas surpris.

## Projets {#projets}

- Glisser un projet d'un groupe à un autre dans la barre latérale ne fonctionne pas. Utilisez le bouton « … » de la ligne du projet.

## Dossiers {#dossiers}

- Les partages réseau et les NAS ne sont pas pris en charge dans cette version. Travaillez sur un disque interne ou externe.

## Sélection {#selection}

- Quand le DAT n'indique pas quelles versions d'un jeu vont ensemble, elles sont rapprochées par leur titre. Deux jeux différents portant exactement le même titre seraient alors confondus par la règle « une version par jeu ».
- Un jeu en plusieurs disques n'est jugé complet que si le DAT liste chacun de ses disques.

## Arcade {#arcade}

- À l'étape Sélection, la taille affichée d'un jeu ne compte que ses fichiers propres. La taille exacte à écrire est celle de la simulation.
- Un disque .chd partagé entre un clone et son parent n'est copié qu'une fois, dans le dossier du parent.
- Le DAT d'un MAME récent est très volumineux : sa lecture prend quelques secondes à chaque analyse.
- Un jeu est jugé sur le contenu de ses fichiers, pas sur le nom de son archive.

## Ce qui n'a pas pu être essayé {#essais}

- L'application n'a pas été essayée avec RetroBat. Le rangement produit suit ses conventions, et a été reconnu par ES-DE.
- Les profils RetroDECK, MiSTer et Analogue Pocket suivent la documentation de chaque appareil. Aucun n'a été essayé sur l'appareil lui-même.
- Les jeux d'arcade exportés ont été lancés avec FBNeo. Ils n'ont pas été lancés avec un émulateur MAME.
- L'emplacement des samples n'a pas été vérifié dans un émulateur.

## Installation {#installation}

- L'application n'est pas signée par un développeur identifié auprès d'Apple. macOS demande donc une autorisation au premier lancement. Voir la [Notice](help:notice#premier-lancement).

## Ce que l'application ne fait jamais {#jamais}

- Elle ne fournit aucun jeu, aucun BIOS et aucun DAT protégé.
- Elle ne modifie pas vos dossiers d'origine. Voir [Principes](help:principles).
