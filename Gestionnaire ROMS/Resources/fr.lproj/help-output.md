# 5. Sortie

À cette étape, vous décidez où et comment les jeux retenus seront écrits. Une simulation montre le résultat avant toute copie.

## Dossier cible {#cible}

Cliquez **Choisir…** et désignez le dossier qui recevra la collection, de préférence vide. Tout ce que l'application écrit va dans ce dossier, et nulle part ailleurs.

## Profil de frontend {#profil}

Le [profil](help:glossary#profile) range les jeux comme l'attend votre [frontend](help:glossary#frontend).

| Profil | Rangement des jeux |
| --- | --- |
| **RetroBat** | `roms/<machine>/`, les BIOS dans `bios/` |
| **Batocera** | `roms/<machine>/`, les BIOS dans `bios/` |
| **ES-DE / RetroDECK** | `ROMs/<machine>/` |
| **Aucun (dossier simple)** | directement dans le dossier cible |

Le nom du dossier de la machine (nes, snes, psx…) est déduit du DAT du projet.

## Format de sortie {#format}

| Format | Effet |
| --- | --- |
| **Copie à l'identique** | Chaque fichier est copié tel qu'il est. Un fichier mal nommé reprend son nom officiel. |
| **Compression .zip** | Une archive par jeu, au format [TorrentZip](help:glossary#torrentzip). |
| **Compression .7z** | Une archive par jeu, plus compacte. |
| **Conversion .chd** | Pour les jeux sur disque : un fichier [CHD](help:glossary#chd) par jeu, sans perte. |

Seuls les formats utiles au projet sont proposés : la conversion .chd n'apparaît que s'il contient des jeux sur disque.

## Sous-dossiers de classement {#sous-dossiers}

Les jeux peuvent être rangés en sous-dossiers : par lettre (A, B… et # pour les titres qui commencent par un chiffre), par région, par éditeur ou par année. Si vous cochez plusieurs critères, ils s'emboîtent dans l'ordre où vous les avez cochés.

## BIOS {#bios}

**Copier les BIOS trouvés dans bios/** ajoute à la sortie les BIOS reconnus à l'analyse, sous le nom que l'émulateur attend. La case n'apparaît que si des BIOS ont été trouvés.

## Images {#images}

**Copier les images des jeux retenus** ajoute, pour chaque jeu, une image par type coché, rangée là où le frontend la cherche. Voir la page [Images](help:images#sortie).

## Remplacer les fichiers déjà présents {#remplacer}

Décochée au départ : un fichier qui existe déjà dans le dossier cible n'est pas touché. Cochée, le fichier existant est mis de côté dans le dossier « _annulé » avant d'être remplacé. Il n'est jamais effacé.

## La simulation {#simulation}

La simulation se fait seule dès qu'un dossier cible est choisi, et se refait à chaque changement de réglage. Elle n'écrit rien.

Elle liste chaque fichier avec son état :

| État | Ce que cela veut dire |
| --- | --- |
| **À écrire** | Le fichier sera créé. |
| **Déjà présent** | Il existe déjà dans la cible, il n'y a rien à faire. |
| **Présent, taille différente** | Un fichier du même nom existe, avec un autre contenu. |

Les totaux donnent le nombre de jeux, de fichiers à écrire, le volume et la place libre sur le disque cible. La colonne **Remarques** signale les cas particuliers.

Règles appliquées :

- un seul exemplaire de chaque fichier, même si le jeu est présent dans plusieurs dossiers ;
- les fichiers inconnus ne sont copiés que si la sélection les inclut ;
- la même simulation sur les mêmes fichiers donne toujours la même liste.

Le bouton **Relire la cible** ne sert que si vous avez modifié le dossier cible à la main entre-temps.

## Arcade {#arcade}

Pour une collection arcade, le format et les sous-dossiers sont remplacés par la section **Sets arcade**. Voir la page [Arcade](help:arcade#sortie).

## Étape suivante {#suite}

Quand la simulation vous convient, **Continuer : Exécution et rapport** mène à la copie. Voir [6. Exécution et rapport](help:execution).
