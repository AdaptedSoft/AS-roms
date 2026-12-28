# AS-ROMS

*Anciennement « Gestionnaire ROMS » (version 1.0).*

*[English version](README.md)*

AS-ROMS est une application macOS native qui analyse, trie et vérifie des collections de roms d'émulateurs. Elle compare les fichiers que vous possédez à des listes de référence (fichiers DAT), vous aide à choisir quoi garder, puis construit un dossier propre, prêt pour un frontend.

Elle ne fournit aucun jeu, aucun BIOS et aucun fichier DAT : vous n'y gérez que les fichiers que vous possédez déjà.

## Ce qu'elle fait

- **Lit plusieurs dossiers sources ensemble**, y compris pour un même système, et signale les doublons entre eux.
- **Compare vos fichiers aux DAT** : No-Intro (consoles à cartouches), Redump (consoles à disques), MAME, MAME 2003-Plus et FBNeo (arcade), TOSEC (ordinateurs rétro).
- **Comprend les formats courants** : roms nues, archives `.zip`, `.7z` et `.rar`, `.bin/.cue`, `.gdi`, `.ccd`, `.iso` et `.chd`, lus sans les extraire.
- **Aide à sélectionner** : une version par jeu (principe 1G1R), catégories, filtres enregistrés, choix manuels.
- **Gère les sets arcade** : état de chaque set (complet, partiel, manquant), roms du parent et du BIOS, reconstruction en sets non-merged.
- **Construit le dossier de sortie** pour RetroBat, Batocera, ES-DE, RetroDECK, MiSTer, Analogue Pocket ou un dossier simple, avec conversion facultative en `.zip` (TorrentZip), `.7z` ou `.chd`.
- **Trouve les images** dans vos propres dossiers et sur libretro-thumbnails.
- **Exporte et importe un projet** dans un petit fichier, pour le retrouver sur un autre Mac.
- **Produit des rapports** en CSV et en PDF.
- **Embarque son aide**, en français et en anglais, consultable sans connexion.

## Principes qui ne changent jamais

- **Les dossiers sources sont en lecture seule.** L'application ne crée, ne renomme, ne déplace ni ne supprime jamais un fichier dans un dossier que vous lui donnez à analyser.
- **Rien de ce qui est à vous n'est supprimé.** Annuler une opération déplace les fichiers copiés dans un dossier `_annulé`.
- **Simulation d'abord.** Avant toute copie réelle, l'application montre fichier par fichier ce qui sera fait, sans rien écrire.
- **Copies vérifiées.** Chaque fichier copié ou converti est relu et comparé à son empreinte.
- **Aucune télémétrie.** L'application ne contacte que les sites de référence listés plus bas, et seulement quand vous le demandez. Un garde-fou intégré refuse toute autre adresse.

## Configuration requise

- Un Mac à puce Apple (M1 ou plus récent).
- macOS 15 ou plus récent.

## Installation

1. Téléchargez le fichier `.dmg` depuis la [page des versions](https://github.com/AdaptedSoft/AS-roms/releases).
2. Ouvrez-le et glissez « AS-ROMS » dans le dossier Applications.
3. Éjectez le disque du `.dmg`.

### Premier lancement

L'application n'est pas signée par un développeur identifié auprès d'Apple. Au premier lancement, macOS refuse donc de l'ouvrir. C'est normal, et cela ne se produit qu'une fois.

1. Lancez l'application une première fois, puis fermez le message de macOS.
2. Ouvrez **Réglages Système › Confidentialité et sécurité**.
3. Descendez jusqu'à la section Sécurité : une ligne mentionne « AS-ROMS ». Cliquez **Ouvrir quand même**.
4. Confirmez avec votre mot de passe ou Touch ID.

La même notice se trouve dans l'application, menu **Aide › Notice d'installation et de premier lancement**.

### Mise à jour

L'application ne se met jamais à jour toute seule. Choisissez **AS-ROMS › Rechercher les mises à jour…** pour savoir si une version plus récente est publiée ; elle propose alors d'ouvrir la page de téléchargement dans votre navigateur.

## Accès à Internet

Rien n'est envoyé sur vous, votre collection ou votre Mac. L'application ne se connecte que lorsque vous lancez l'une de ces actions :

| Action | Site contacté |
| --- | --- |
| Téléchargement des DAT Redump | redump.org |
| Téléchargement des DAT MAME 2003-Plus et FBNeo | GitHub (dépôts libretro) |
| Téléchargement d'images | thumbnails.libretro.com |
| Images et fiches des jeux, si vous saisissez un compte | screenscraper.fr |
| Recherche de mise à jour | GitHub (versions de ce dépôt) |

Les DAT No-Intro, MAME et TOSEC s'importent à partir de fichiers que vous téléchargez vous-même.

ScreenScraper exige en plus des identifiants développeur propres à l'application. Les versions publiées n'en contiennent pas : les images y viennent de vos dossiers et de libretro-thumbnails seulement.

## Construire à partir des sources

Il faut Xcode 16 ou plus récent.

```bash
git clone https://github.com/AdaptedSoft/AS-roms.git
```

Ouvrez `Gestionnaire ROMS.xcodeproj` et construisez le schéma « Gestionnaire ROMS ». La logique métier est dans le paquet Swift local `RomCore`, qui a ses propres tests :

```bash
cd RomCore && swift test
```

Pour utiliser ScreenScraper dans votre propre construction, copiez `Config/Secrets.example.xcconfig` vers `Config/Secrets.xcconfig` et saisissez-y les identifiants développeur obtenus auprès de screenscraper.fr. Ce fichier est ignoré par Git.

[GUIDE.md](GUIDE.md) explique le fonctionnement de l'application, étape par étape.

## Licence

AS-ROMS est un logiciel libre, distribué sous la [licence publique générale GNU version 3](LICENSE), sans aucune garantie.

### Composants tiers

| Composant | Usage | Licence |
| --- | --- | --- |
| [libchdr](https://github.com/rtissera/libchdr) | Lecture des fichiers `.chd` | BSD-3-Clause |
| LZMA SDK 26.02 | Décodage LZMA dans les `.chd` | Domaine public |
| Zstandard 1.5.7 | Décodage Zstandard dans les `.chd` | BSD-3-Clause |
| dr_flac | Décodage FLAC dans les `.chd` | Domaine public ou MIT-0 |
| libarchive (fournie par macOS) | Lecture des archives `.7z` et `.rar` | BSD-2-Clause |
| zlib (fournie par macOS) | Compression Deflate | zlib |

Leurs sources et les textes de leurs licences sont dans `RomCore/Sources/CLibChdr`. Toutes ces licences sont compatibles avec la GPLv3.

### Icône

L'icône de l'application est une image produite avec un générateur d'images, puis retouchée pour ce projet.

### Marques et données

Ce projet n'est affilié ni à No-Intro, Redump, MAME, FBNeo, TOSEC, libretro, ScreenScraper, RetroBat, Batocera ou ES-DE, ni à aucun constructeur de consoles ou éditeur de jeux. Les noms des systèmes et des jeux appartiennent à leurs propriétaires respectifs. Les fichiers DAT et les images restent la propriété des projets qui les publient.
