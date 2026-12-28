# 5. Destination

À cette étape, vous décidez où et comment les jeux retenus seront écrits. Une simulation montre le résultat avant toute copie.

## Dossier cible {#cible}

Cliquez **Choisir…** et désignez le dossier qui recevra la collection, de préférence vide. Tout ce que l'application écrit va dans ce dossier, et nulle part ailleurs.

Ce dossier doit être séparé de ceux de votre projet (roms, BIOS, images). L'application refuse un dossier qui est l'un d'eux, qui se trouve dedans ou qui en contient un : vos fichiers d'origine restent ainsi à l'abri.

## Appareil ou logiciel de jeu {#profil}

Ce [profil](help:glossary#profile) range les jeux comme l'attend votre [frontend](help:glossary#frontend).

| Profil | Rangement des jeux |
| --- | --- |
| **RetroBat** | `roms/<machine>/`, les BIOS dans `bios/` |
| **Batocera** | `roms/<machine>/`, les BIOS dans `bios/` |
| **ES-DE** | `ROMs/<machine>/`, les BIOS dans `bios/` |
| **RetroDECK** | `roms/<machine>/`, les BIOS dans `bios/` ; la cible est le dossier « retrodeck » |
| **MiSTer FPGA** | `games/<machine>/`, avec les BIOS |
| **Analogue Pocket** | `Assets/<machine>/common/`, avec les BIOS |
| **Aucun (dossier simple)** | directement dans le dossier cible |

Le nom du dossier de la machine (nes, snes, psx…) est déduit du DAT du projet.

### MiSTer et Analogue Pocket {#appareils}

Choisissez comme cible la racine de la carte SD, ou un dossier vide dont vous recopierez ensuite le contenu sur la carte.

- **Archives.** Le MiSTer lit les `.zip` pour les jeux en cartouche, mais ni `.7z` ni `.rar`. La Pocket ne lit aucune archive. Les jeux concernés sont extraits pendant la copie ; vos archives ne changent pas.
- **Jeux sur disque.** Chaque jeu a son dossier, qui réunit tous ses disques. La Pocket ne lit pas les `.chd` : la simulation donne la liste des jeux laissés de côté.
- **BIOS.** Ils sont renommés comme l'appareil l'attend. La simulation signale ceux qui ne sont pas copiés.
- **Arcade.** Le MiSTer reçoit les archives MAME dans `games/mame/`, sans les disques `.chd` ni les samples. Ses propres fichiers `.mra`, installés par sa mise à jour, lancent les jeux. La Pocket n'est pas prise en charge pour l'arcade.
- **Images.** Aucune n'est copiée, ces appareils n'en affichent pas.
- **Machine absente.** Si aucun emplacement n'est connu pour la machine, rien n'est copié et la simulation l'indique.

## Format de sortie {#format}

| Format | Effet |
| --- | --- |
| **Copie à l'identique** | Chaque fichier est copié tel qu'il est. Un fichier mal nommé reprend son nom officiel. |
| **Compression .zip** | Une archive par jeu, au format [TorrentZip](help:glossary#torrentzip). |
| **Compression .7z** | Une archive par jeu, plus compacte. |
| **Conversion .chd** | Pour les jeux sur disque : un fichier [CHD](help:glossary#chd) par jeu, sans perte. |

Quand une archive contient plusieurs jeux, ou qu'un jeu est réparti sur plusieurs archives, les fichiers du jeu voulu sont extraits pendant la copie à l'identique. Un BIOS rangé dans une archive est livré extrait. Ce qui ne peut pas être copié est annoncé dans la simulation et dans le rapport.

Seuls les formats utiles au projet et lisibles par le profil choisi sont proposés : la conversion .chd n'apparaît que s'il contient des jeux sur disque.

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

Quand la simulation vous convient, **Continuer : Copie et rapport** mène à la copie. Voir [6. Copie et rapport](help:execution).
