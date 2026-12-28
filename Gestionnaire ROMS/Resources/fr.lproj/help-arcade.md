# Arcade

Les jeux d'arcade ne se gèrent pas comme ceux des consoles. Cette page réunit ce qui leur est propre, étape par étape.

## Pourquoi l'arcade est différente {#different}

Sur console, un jeu est un fichier. En arcade, un jeu est un [set](help:glossary#set) : une archive qui réunit plusieurs fichiers, dont certains sont partagés avec d'autres jeux.

- Un jeu peut dépendre d'un **parent** : la version de référence, dont il reprend une partie des fichiers. Voir [parent et clone](help:glossary#parent-clone).
- Il peut dépendre d'un [BIOS](help:glossary#bios), comme le Neo Geo.
- Il peut avoir besoin de [périphériques](help:glossary#device), de disques .chd ou de [samples](help:glossary#samples).

Enfin, chaque émulateur attend sa propre version des sets.

## Le bon DAT {#dat}

Prenez le DAT de l'émulateur que vous utilisez vraiment pour jouer : MAME, MAME 2003-Plus ou FBNeo. La page [2. Catalogue (DAT)](help:reference#arcade) explique comment l'obtenir.

## Analyse : l'onglet Sets {#sets}

Chaque fichier est reconnu par son contenu, quelle que soit l'archive où il est rangé. L'onglet **Sets** donne l'état de chaque jeu :

| État | Ce que cela veut dire |
| --- | --- |
| **Complet** | Tous les fichiers exigés existent dans vos dossiers, ceux du parent et des périphériques compris, et le BIOS dont il dépend est utilisable. |
| **Partiel** | Une partie des fichiers propres au jeu est là, mais il en manque. |
| **Manquant** | Aucun fichier propre au jeu. |

La colonne **Dépendances manquantes** nomme le BIOS ou le périphérique qui fait défaut. Le filtre **Type** sépare les jeux, les BIOS et les périphériques.

> Un BIOS arcade réunit souvent plusieurs variantes interchangeables (Europe, Japon…), dont une seule sert à la fois. Il est jugé utilisable dès que ses fichiers communs sont là avec au moins une variante complète. Les variantes absentes ne rendent pas vos jeux incomplets.

Le résumé indique aussi comment votre collection est rangée aujourd'hui. Voir [non-merged, split, merged](help:glossary#layout).

## Sélection {#selection}

La liste ne montre que les jeux jouables présents dans vos dossiers. Les BIOS et les périphériques n'y figurent pas : ceux dont vos jeux ont besoin seront ajoutés automatiquement à la sortie.

Chaque jeu porte son titre, le nom court de son set, l'année, le fabricant, le nombre de joueurs et de boutons, et le sens de l'écran.

Le panneau **Exclure** gagne une colonne **Arcade** : écran horizontal ou vertical, jeux bien émulés seulement, nombre minimal de joueurs et de boutons.

Le bouton **Listes…** propose des sélections toutes faites :

- **Critères thématiques** : écran vertical, 4 boutons ou plus, multijoueur, bien émulés.
- **Classiques** : Top 50, Top 200, meilleurs jeux des années 80 et des années 90.
- **Importer une liste CSV…** : votre propre liste, un jeu par ligne, par nom de set ou par titre.

Avant d'appliquer une liste, l'assistant montre les jeux de la liste qui manquent à votre collection. Ce rapport s'exporte en CSV.

La règle « une version par jeu » préfère le set parent à ses clones, à région égale.

## Destination : la section Sets arcade {#sortie}

**Organisation** décide de ce que contient chaque archive :

| Organisation | Contenu des archives |
| --- | --- |
| **Autonome (non-merged), recommandé** | Chaque jeu est autonome : son archive contient tous ses fichiers, ceux du parent compris. |
| **Séparé (split)** | L'archive d'un clone ne contient que ses fichiers propres. L'archive du parent est exportée avec lui. |
| **Regroupé (merged)** | Les clones retenus sont rangés dans l'archive de leur parent. |

**Seulement les jeux complets** n'exporte pas un jeu auquel il manque un fichier, un disque ou un périphérique. La simulation liste les jeux écartés pour cette raison.

Chaque archive est reconstruite d'après le DAT : les fichiers sont pris là où ils se trouvent dans vos dossiers, rangés sous leur nom officiel, puis vérifiés.

## Ce qui est ajouté automatiquement {#annexes}

| Fichiers | Emplacement dans la cible |
| --- | --- |
| Archives de BIOS (neogeo.zip…) et de périphériques | Avec les jeux |
| Disques .chd | Dans un sous-dossier au nom du jeu |
| Samples | `bios/<émulateur>/samples/` |

Le dossier des jeux dépend de l'émulateur : `roms/mame` pour MAME et MAME 2003-Plus, `roms/fbneo` pour FBNeo.

Un BIOS utilisable mais incomplet est exporté avec les fichiers trouvés ; la simulation le signale par la remarque « variantes facultatives manquantes ».

Les limites propres à l'arcade sont dans la page [Limites connues](help:limits#arcade).
