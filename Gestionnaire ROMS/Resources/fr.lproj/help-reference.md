# 2. Catalogue (DAT)

À cette étape, vous choisissez le DAT qui décrit votre collection.

## Qu'est-ce qu'un DAT ? {#dat}

Un DAT est un catalogue : la liste de tous les jeux connus d'une machine, avec pour chacun le nom officiel de ses fichiers et leur [empreinte](help:glossary#hash) (une signature calculée à partir du contenu). C'est en comparant vos fichiers à ce catalogue que l'application sait reconnaître un jeu, même mal nommé.

Les DAT sont publiés par des groupes de bénévoles. Chaque famille de machines a le sien.

## Quel DAT pour quelle machine {#familles}

| Machines | Source | Comment l'obtenir |
| --- | --- | --- |
| Consoles à cartouches (NES, SNES, Game Boy, Mega Drive, N64…) | No-Intro | À télécharger vous-même sur le site Dat-o-Matic, puis à importer. |
| Consoles à disques (PlayStation, Saturn, Dreamcast…) | Redump | Téléchargement dans l'application, machine par machine. |
| Arcade | MAME, MAME 2003-Plus, FBNeo | Un DAT par émulateur (voir plus bas). |
| Ordinateurs rétro (Amiga, C64, Atari ST…) | TOSEC | Pack complet à télécharger vous-même sur le site TOSEC, puis à importer. |

> Pour No-Intro, choisissez le format « P/Clone XML » sur Dat-o-Matic. Lui seul indique quelles versions d'un jeu vont ensemble, ce qui permet à l'étape Sélection de n'en garder qu'une (principe [1G1R](help:glossary#1g1r)).

## La bibliothèque DAT {#bibliotheque}

Les DAT importés sont rangés dans la **Bibliothèque DAT** (⌘⇧D), commune à tous vos projets. Depuis l'étape Catalogue (DAT), deux boutons y mènent :

- **Importer un DAT…** : pour un fichier DAT ou un pack .zip ou .7z déjà téléchargé. Vous pouvez aussi le glisser dans la fenêtre. Dans un pack, vous cochez les machines à importer.
- **Télécharger des DAT…** : ouvre les sites No-Intro et TOSEC dans votre navigateur, ou les téléchargements Redump et arcade faits par l'application.

La bibliothèque affiche pour chaque DAT sa source, sa version, le nombre de jeux et la date d'import.

## Choisir le DAT du projet {#choisir}

Cliquez le DAT qui correspond à la machine dans la liste. Le champ de filtre aide à le retrouver par son nom. Le bouton **Continuer : Analyse** s'active alors.

Un projet est lié à un seul DAT. Si vous importez plus tard une version plus récente de ce DAT, l'étape Analyse le signale et relance la comparaison.

## Arcade : un DAT par émulateur {#arcade}

En arcade, chaque émulateur attend sa propre version des jeux : une archive acceptée par MAME 2003-Plus peut être refusée par un MAME récent. Il faut donc prendre le DAT de l'émulateur que vous utilisez réellement pour jouer. Voir aussi la page [Arcade](help:arcade).

**Télécharger des DAT… › Cœurs arcade** propose les trois cas :

- **MAME** : aucun DAT n'est publié en ligne. Importez le fichier produit par MAME lui-même, ou téléchargé sur le site Progetto-Snaps.
- **MAME 2003-Plus** : téléchargé d'un clic depuis GitHub.
- **FBNeo** : la liste des DAT publiés s'affiche ; chacun se télécharge d'un clic.

## Sans connexion {#hors-ligne}

Les DAT déjà importés restent utilisables sans Internet. Seul un nouveau téléchargement a besoin d'une connexion.
