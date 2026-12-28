# 4. Sélection

À cette étape, vous décidez quels jeux seront copiés dans le dossier cible. Rien n'est encore écrit.

## La liste des jeux {#liste}

La liste montre les jeux présents dans vos dossiers. Le nom de chaque jeu est découpé en colonnes : titre, région, langues, version, catégories. Un clic droit sur l'en-tête du tableau choisit les colonnes affichées ; ce choix est mémorisé.

Chaque ligne commence par une case à cocher : **cochée**, le jeu est gardé ; **décochée**, il est exclu. La colonne **Motif** dit pourquoi un jeu est écarté.

## Trois règles, dans cet ordre {#ordre}

1. Les **exclusions** écartent des familles entières de jeux.
2. **Une version par jeu** ne garde qu'un exemplaire quand un jeu existe en plusieurs versions.
3. Les **exceptions** que vous posez à la main passent avant tout le reste.

## Exclure {#exclure}

Le bouton **Exclure** ouvre un panneau à cocher :

- **Catégories** : bêtas, prototypes, démos, hacks, jeux non licenciés, copies défectueuses…
- **Genres** : devinés d'après le titre (cartes, mahjong, casino…).
- **Régions** : celles qui existent dans votre collection. Un jeu « Japan, USA » reste tant qu'une de ses régions est gardée.
- **Autres règles** : jeux complets seulement, copies de référence vérifiées seulement, fichiers inconnus exclus ou inclus.

Au départ, les copies défectueuses et les fichiers inconnus sont exclus, et seuls les jeux complets sont gardés.

## Une version par jeu {#une-version}

Un même jeu existe souvent en plusieurs versions : Europe, USA, Japon, révisions. Cette règle, souvent appelée [1G1R](help:glossary#1g1r), n'en garde qu'une.

La version gardée est celle qui répond le mieux à vos préférences, dans cet ordre : région, langue, standard vidéo, copie de référence vérifiée, jeu complet, révision la plus récente.

Un **préréglage** fixe ces préférences d'un clic : France, Europe, USA ou Japon. Le bouton **Règles…** permet de tout ajuster, y compris l'ordre des critères.

Les disques d'un jeu en plusieurs disques restent toujours ensemble.

## Exceptions {#exceptions}

Pour forcer un jeu précis, deux exceptions : **Toujours garder** et **Toujours exclure**. Trois façons de les poser :

- la case à cocher de la ligne ;
- un clic droit sur une ou plusieurs lignes ;
- l'inspecteur du jeu, à droite.

Une exception vaut pour tous les disques du jeu. Elle reste attachée au projet.

Quand plusieurs lignes sont sélectionnées, cocher ou décocher l'une d'elles agit sur toutes. Pour ne garder que quelques jeux : affichez **Tous**, cliquez dans la liste, faites ⌘A, décochez une case, puis cochez les jeux voulus.

Recocher un jeu que les règles gardent déjà ne crée pas d'exception. Avec **Une version par jeu**, décocher la version gardée peut en faire cocher une autre du même jeu.

## Trier ce que vous voyez {#affichage}

Au-dessus de la liste : un filtre par nom, région ou parent ; le menu **Région affichée** ; l'affichage **Tous**, **Retenus** ou **Exclus**. Ces commandes ne changent que l'affichage, pas la sélection.

Le résumé donne le nombre de jeux retenus, de fichiers et la taille totale.

## Fichiers inconnus {#inconnus}

Les fichiers que le DAT ne connaît pas ne sont pas mêlés aux jeux. Une ligne indique leur nombre, avec le bouton **Afficher les inconnus**. Ils ne sont copiés que si vous choisissez **Inclure les fichiers inconnus** dans le panneau Exclure.

## Filtres enregistrés {#filtres}

Le menu **Filtres** enregistre vos réglages sous un nom, pour les réappliquer à un autre projet. Les exceptions n'en font pas partie : elles sont propres à chaque collection.

## Images et arcade {#plus}

- Le bouton **Images en ligne…** cherche les images qui manquent. Voir la page [Images](help:images#en-ligne).
- Pour une collection arcade, le bouton **Listes…** propose des sélections toutes faites. Voir la page [Arcade](help:arcade#selection).

## Étape suivante {#suite}

**Continuer : Destination** mène au choix du dossier cible. Voir [5. Destination](help:output).
