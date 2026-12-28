# Principes

Ces règles ne dépendent d'aucun réglage. Elles s'appliquent toujours.

## Vos sources sont en lecture seule {#lecture-seule}

L'application ne crée, ne renomme, ne déplace et ne supprime jamais un fichier dans un dossier que vous lui donnez à analyser. Elle se contente de le lire.

Tout ce qu'elle écrit va à deux endroits seulement : le dossier cible que vous choisissez à l'étape Destination, et son propre dossier de travail.

## Rien n'est jamais supprimé {#aucune-suppression}

Aucun de vos fichiers n'est effacé, nulle part. Annuler une copie ne supprime rien non plus : les fichiers écrits sont déplacés dans un dossier « _annulé » du dossier cible, où vous pouvez les retrouver.

## Simulation d'abord {#simulation}

Avant toute copie réelle, une simulation montre, fichier par fichier, ce qui serait écrit et où. La simulation n'écrit rien. La copie n'est proposée qu'après.

## Copies vérifiées {#verification}

Chaque fichier copié ou converti est relu après écriture et comparé à son empreinte. Un fichier qui ne correspond pas est signalé dans le rapport.

## Internet seulement à votre demande {#reseau}

Tout fonctionne sans connexion, sauf les téléchargements et la recherche de mise à jour. L'application ne contacte que quatre sources, et seulement quand vous le demandez :

| Vous demandez | Site contacté |
| --- | --- |
| Un DAT Redump | redump.org (sans chiffrement : le site ne le propose pas) |
| Un DAT arcade (MAME 2003-Plus, FBNeo) | GitHub |
| Des images en ligne | libretro-thumbnails, puis ScreenScraper si vous avez saisi un compte |
| Savoir si une nouvelle version de l'application existe | GitHub |

Toute autre adresse est refusée par l'application elle-même. Il n'y a ni mesure d'audience ni envoi de données. Les liens vers Dat-o-Matic, TOSEC et Progetto-Snaps, comme la page de téléchargement d'une nouvelle version, s'ouvrent dans votre navigateur.

Sans connexion, un téléchargement affiche « Pas de connexion à Internet » et rien n'est modifié : relancez-le une fois connecté.

## Vos identifiants restent chez vous {#identifiants}

Si vous saisissez un compte ScreenScraper, il est rangé dans le trousseau de macOS, pas dans un fichier.

## Où sont les données de l'application {#donnees}

Projets, rapports d'analyse, DAT importés, images téléchargées et journal sont rangés dans le dossier que macOS réserve à l'application, dans votre bibliothèque personnelle.

Pour l'ouvrir : **Réglages › Général** affiche son emplacement, avec le bouton **Afficher dans le Finder**.

Supprimer un projet n'efface que sa fiche et son rapport d'analyse. Vos roms et le dossier cible ne sont pas touchés.
