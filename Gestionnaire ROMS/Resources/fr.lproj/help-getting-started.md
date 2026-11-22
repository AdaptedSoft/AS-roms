# Premiers pas

Gestionnaire ROMS analyse une collection de roms, la compare à un fichier de référence appelé [DAT](help:glossary#dat), vous aide à choisir ce que vous gardez, puis écrit un dossier propre, prêt pour RetroBat, Batocera ou ES-DE.

> Vos dossiers d'origine ne sont jamais modifiés. Tout ce que l'application écrit va dans un dossier cible que vous choisissez, et rien n'y est écrit sans une simulation préalable.

## Un projet par collection {#projet}

Un projet correspond à une collection : « NES », « Saturn », « Arcade »… Pour en créer un, cliquez **Nouveau projet…** (⌘N) et donnez-lui un nom. Le système et le DAT se choisissent ensuite.

Les projets sont listés dans la barre latérale, à gauche. Cliquer un projet l'ouvre et déplie ses six étapes.

## Le parcours en six étapes {#parcours}

| Étape | Ce que vous y faites |
| --- | --- |
| 1. [Sources](help:sources) | Vous indiquez les dossiers qui contiennent vos roms. |
| 2. [Référence](help:reference) | Vous choisissez le DAT qui décrit la machine. |
| 3. [Analyse](help:analysis) | L'application reconnaît chaque rom et dit ce qui est présent, manquant, en double ou inconnu. |
| 4. [Sélection](help:selection) | Vous choisissez les jeux à garder : régions, une seule version par jeu, exclusions. |
| 5. [Sortie](help:output) | Vous choisissez le dossier cible et son organisation ; une simulation montre ce qui sera écrit. |
| 6. [Exécution et rapport](help:execution) | L'application copie, vérifie chaque fichier et produit un rapport. Tout peut être annulé. |

Pour avancer, un seul bouton, toujours en haut à droite : **Continuer :** suivi du nom de l'étape suivante (⌘]). Il est grisé tant que l'étape n'est pas prête ; laissez le pointeur dessus pour lire ce qui manque.

## Un premier essai {#essai}

Le plus simple est de commencer par une console à cartouches, par exemple la NES.

1. Créez un projet « NES ».
2. Étape Sources : ajoutez le dossier où se trouvent vos roms NES.
3. Étape Référence : importez le DAT de la NES (la page [Référence](help:reference) explique où le trouver), puis sélectionnez-le.
4. Étape Analyse : elle démarre seule. Attendez le résumé.
5. Étape Sélection : gardez les réglages proposés pour un premier essai.
6. Étape Sortie : choisissez un dossier cible vide. La simulation se lance seule et liste les fichiers qui seraient écrits.
7. Étape Exécution : lancez la copie, puis lisez le rapport.

## Se repérer dans la fenêtre {#fenetre}

- **Barre latérale** (à gauche) : vos projets, et les six étapes du projet ouvert. Chaque étape porte une pastille : à faire, en cours, terminée, à revoir.
- **Zone centrale** : l'étape affichée.
- **Inspecteur** (à droite) : le détail du projet, ou du jeu sélectionné à l'étape Sélection. Il se montre et se cache par le bouton en haut à droite.
- **Bouton « ? »** de la barre d'outils : ouvre l'aide à la page de l'étape affichée.

## Revenir en arrière {#retour}

Vous pouvez revenir à une étape précédente à tout moment, en la cliquant dans la barre latérale ou avec ⌘[. Rien n'est perdu : les étapes suivantes passent simplement « à revoir ».

Pour connaître les règles que l'application respecte toujours, lisez la page [Principes](help:principles). Un mot inconnu ? Voyez le [Glossaire](help:glossary).
