# Premiers pas

AS-ROMS analyse une collection de roms, la compare à un fichier de référence appelé [DAT](help:glossary#dat), vous aide à choisir ce que vous gardez, puis écrit un dossier propre, prêt pour RetroBat, Batocera ou ES-DE.

> Vos dossiers d'origine ne sont jamais modifiés. Tout ce que l'application écrit va dans un dossier cible que vous choisissez, et rien n'y est écrit sans une simulation préalable.

## Un projet par collection {#projet}

Un projet correspond à une collection : « NES », « Saturn », « Arcade »… Pour en créer un, cliquez **Nouveau projet…** (⌘N) et donnez-lui un nom. Le système et le DAT se choisissent ensuite.

Les projets sont listés dans la barre latérale, à gauche. Cliquer un projet l'ouvre et déplie ses six étapes.

### Exporter et importer un projet {#export}

Pour retrouver un projet sur un autre Mac, ou en garder une copie : bouton « … » du projet, ou menu **Fichier**, puis **Exporter le projet…**. Le fichier contient ses réglages, pas vos roms, ni le DAT, ni vos mots de passe. Cochez **Sans l'emplacement des dossiers** si le fichier est destiné à quelqu'un d'autre : ces emplacements montrent le nom de votre compte sur le Mac.

**Importer un projet…** crée toujours un nouveau projet et ne change pas les autres. Il reste ensuite à :

1. **Mes dossiers** : cliquer **Désigner…** sur chaque dossier marqué « Accès perdu ».
2. **Catalogue (DAT)** : importer le DAT demandé, s'il n'est pas déjà dans votre bibliothèque.
3. **Destination** : choisir le dossier cible.

### Supprimer un groupe {#groupe}

Le bouton « … » d'un groupe propose deux commandes : **Supprimer le groupe (les projets sont conservés)**, et **Supprimer le groupe et ses projets…**, qui liste les projets avant de les retirer. Cette seconde suppression est définitive, et la dernière copie de ces projets ne peut plus être annulée. Vos roms, vos dossiers cibles et vos DAT ne sont jamais touchés.

## Le parcours en six étapes {#parcours}

| Étape | Ce que vous y faites |
| --- | --- |
| 1. [Mes dossiers](help:sources) | Vous indiquez les dossiers qui contiennent vos roms. |
| 2. [Catalogue (DAT)](help:reference) | Vous choisissez le DAT qui décrit la machine. |
| 3. [Analyse](help:analysis) | L'application reconnaît chaque rom et dit ce qui est présent, manquant, en double ou inconnu. |
| 4. [Sélection](help:selection) | Vous choisissez les jeux à garder : régions, une seule version par jeu, exclusions. |
| 5. [Destination](help:output) | Vous choisissez le dossier cible et son organisation ; une simulation montre ce qui sera écrit. |
| 6. [Copie et rapport](help:execution) | L'application copie, vérifie chaque fichier et produit un rapport. Tout peut être annulé. |

Pour avancer, un seul bouton, toujours en bas à droite : **Continuer :** suivi du nom de l'étape suivante (⌘]). Il est grisé tant que l'étape n'est pas prête ; laissez le pointeur dessus pour lire ce qui manque.

## Un premier essai {#essai}

Le plus simple est de commencer par une console à cartouches, par exemple la NES.

1. Créez un projet « NES ».
2. Étape Mes dossiers : ajoutez le dossier où se trouvent vos roms NES.
3. Étape Catalogue (DAT) : importez le DAT de la NES (la page [Catalogue (DAT)](help:reference) explique où le trouver), puis sélectionnez-le.
4. Étape Analyse : elle démarre seule. Attendez le résumé.
5. Étape Sélection : gardez les réglages proposés pour un premier essai.
6. Étape Destination : choisissez un dossier cible vide. La simulation se lance seule et liste les fichiers qui seraient écrits.
7. Étape Copie et rapport : lancez la copie, puis lisez le rapport.

## Se repérer dans la fenêtre {#fenetre}

- **Barre latérale** (à gauche) : vos projets, et les six étapes du projet ouvert. Chaque étape porte une pastille : à faire, en cours, terminée, à revoir.
- **Zone centrale** : l'étape affichée.
- **Inspecteur** (à droite) : le détail du projet, ou du jeu sélectionné à l'étape Sélection. Il se montre et se cache par le bouton en haut à droite.
- **Bouton « ? »** de la barre d'outils : ouvre l'aide à la page de l'étape affichée.

## Revenir en arrière {#retour}

Vous pouvez revenir à une étape précédente à tout moment, en la cliquant dans la barre latérale ou avec ⌘[. Rien n'est perdu : les étapes suivantes passent simplement « à revoir ».

Pour connaître les règles que l'application respecte toujours, lisez la page [Principes](help:principles). Un mot inconnu ? Voyez le [Glossaire](help:glossary).
