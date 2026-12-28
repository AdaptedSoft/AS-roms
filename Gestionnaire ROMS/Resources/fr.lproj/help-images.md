# Images

L'application sait retrouver les images de vos jeux, en chercher en ligne, puis les ranger là où votre frontend les attend.

## D'où viennent les images {#origine}

De deux endroits, dans cet ordre de préférence :

1. vos propres dossiers d'images, lus sans jamais être modifiés ;
2. les images cherchées en ligne à votre demande, rangées dans le dossier de l'application.

## Vos images {#locales}

Une image est rattachée à un jeu par son nom : celui du jeu, celui de son fichier, ou le nom court du set pour l'arcade.

Son type est reconnu d'après son nom ou son dossier :

| Disposition | Comment le type est reconnu |
| --- | --- |
| RetroBat, Batocera | Fin du nom : `-thumb` (jaquette), `-image` (capture), `-marquee`, `-video` |
| ES-DE | Nom du dossier : `covers`, `screenshots`, `titlescreens`, `marquees`, `videos` |
| Packs arcade | Nom du dossier ou du pack .zip : `snap`, `titles`, `flyers`, `cabinets` |

Les dossiers « images » et « videos » rangés avec vos roms sont pris en compte sans rien faire. Les autres se désignent à l'étape [1. Mes dossiers](help:sources#images).

## Voir les images {#voir}

- L'**inspecteur** d'un jeu, à l'étape Sélection, montre une vignette par type. Un clic sur une image la montre dans le Finder.
- La colonne **Vignette** de la liste des jeux est masquée au départ : clic droit sur l'en-tête du tableau pour l'afficher.
- **Réglages › Images** choisit les types affichés, l'image utilisée comme vignette et sa taille.

Les vidéos sont repérées et comptées, mais ne sont pas lues dans l'application.

## Chercher des images en ligne {#en-ligne}

À l'étape Sélection, le bouton **Images en ligne…** cherche les images qui manquent. Vous choisissez les types (capture, jaquette, écran-titre) et les jeux concernés : les jeux retenus seulement, ou tous les jeux connus du DAT. Puis cliquez **Chercher**.

Deux sources sont interrogées, et elles seules :

- **libretro-thumbnails**, toujours, sans compte ;
- **ScreenScraper**, en complément, si vous avez saisi votre compte dans **Réglages › ScreenScraper**. Il fournit aussi la fiche du jeu : année, éditeur, genre, résumé. Si cet onglet est grisé, ScreenScraper n'est pas encore disponible dans votre version.

Une image déjà reçue n'est jamais retéléchargée. Un jeu que le site ne connaît pas n'est pas redemandé avant trente jours.

Sans connexion, la recherche s'arrête d'elle-même. Une panne n'est jamais retenue comme « image introuvable » : il suffit de relancer la recherche.

## Copier les images vers la sortie {#sortie}

À l'étape Destination, **Copier les images des jeux retenus** ajoute une image par type coché, à l'emplacement que le profil attend :

| Profil | Emplacement |
| --- | --- |
| RetroBat, Batocera | `roms/<machine>/images/` et `roms/<machine>/videos/` |
| ES-DE, RetroDECK | `ES-DE/downloaded_media/<machine>/` |
| MiSTer, Analogue Pocket | aucune image copiée |
| Aucun | `images/` à côté des jeux |

Comme tout fichier écrit, chaque image est vérifiée après copie, et l'annulation la déplace dans « _annulé ».
