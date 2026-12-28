# Guide de fonctionnement — AS-ROMS

Ce document explique, pour quiconque découvre le projet, comment l'application fonctionne et pourquoi. Il est tenu à jour à chaque version. Le cahier des charges et le suivi d'avancement sont des documents de travail, qui ne sont pas publiés avec le code.

## À quoi sert l'application

AS-ROMS est une application macOS native (Apple Silicon, macOS 15 ou plus récent) qui analyse une collection de roms d'émulateurs, la compare à des fichiers de référence (DAT), aide à choisir quoi garder, puis produit un dossier propre, prêt pour un frontend comme RetroBat. Les lots 0 à 6 sont livrés : socle, analyse, disques et BIOS, sélection, sortie et consolidation, arcade, images.

## Principes qui ne changent jamais

- **Les sources sont en lecture seule.** L'application ne crée, ne renomme, ne déplace ni ne supprime jamais un fichier dans un dossier que vous lui donnez à analyser. Tout ce qu'elle écrit va dans le dossier cible (lot 4) ou dans son propre dossier.
- **Aucune suppression de vos fichiers**, nulle part. L'annulation d'une opération (lot 4) déplacera les fichiers dans un dossier « _annulé », elle n'effacera rien.
- **Simulation d'abord.** Avant toute copie réelle (lot 4), une simulation montre fichier par fichier ce qui sera fait, sans rien écrire.
- **Copies vérifiées.** Chaque fichier copié ou converti sera relu et comparé à son empreinte.
- **Pas de télémétrie.** L'application ne contacte que les sites de référence du cahier des charges (Redump, GitHub pour les DAT arcade et la recherche de mise à jour, libretro-thumbnails, ScreenScraper), et seulement quand vous le demandez. Un garde-fou refuse toute autre adresse (voir « Réseau et hors ligne »).
- **Vos identifiants restent chez vous** : trousseau macOS pour les vôtres, fichier local hors Git pour ceux du développeur.

## Où sont les données de l'application


Tout est dans le dossier que macOS réserve à l'application, dans votre bibliothèque personnelle : `~/Library/Containers/<identifiant de l'application>/Data/Library/Application Support/Gestionnaire ROMS/`.

| Dossier ou fichier | Contenu |
| --- | --- |
| `Projets/` | Un fichier JSON par projet : sources, DAT choisi, étape atteinte, réglages de sélection, exceptions |
| `Analyses/` | Le dernier rapport d'analyse de chaque projet |
| `DAT/` | Les fichiers DAT importés et leur index |
| `Cache/hashes.json` | Les empreintes déjà calculées (chemin, taille, date), pour ne pas recalculer |
| `Filtres/filters.json` | Les filtres de sélection enregistrés, communs à tous les projets |
| `Consolidations/` | Le journal de chaque opération de copie (un fichier par opération et par projet), pour la reprise et l'annulation |
| `journal.jsonl` | Le journal des opérations, une ligne par événement, jamais purgé |
| `Images/<système>/<type>/` | Les images téléchargées (lot 6b), avec la liste datée des jeux introuvables |
| `Metadonnees/<système>.json` | Les fiches ScreenScraper (année, éditeur, genre…) |

Supprimer un projet n'efface que sa fiche et son rapport d'analyse.

## Les projets

Un projet correspond à une collection, par exemple « NES » ou « Saturn ». La fenêtre principale est unique : la barre latérale à gauche liste les projets, un par ligne, avec la pastille d'état de son étape en cours. **Seul le projet ouvert déplie ses six étapes** : cliquer un autre projet l'ouvre et replie le précédent ; replier le projet ouvert ramène à l'accueil. Les projets se trient (manuellement, par date ou par nom), se rangent dans des groupes, se renomment et se suppriment via le bouton « … » de chaque ligne.

**Exporter et importer un projet.** « Exporter le projet… » (bouton « … » ou menu Fichier) écrit un petit fichier `.projetroms` : nom, groupe, réglages de sélection et de sortie, référence du DAT et, sauf case cochée, emplacement des dossiers. Il ne contient ni rom, ni DAT, ni mot de passe, ni dossier cible. L'application refuse de l'écrire dans un dossier source. « Importer un projet… » (menu Fichier et accueil) crée toujours un nouveau projet. Ses dossiers sont marqués « Accès perdu » : le bouton « Désigner… » les rattache. Son DAT est rattaché s'il est déjà dans la bibliothèque (fichier identique) ; sinon l'étape Catalogue (DAT) nomme celui qu'il faut importer. Un fichier abîmé, plus récent que l'application ou d'une autre sorte est refusé, sans rien créer.

**Supprimer un groupe.** Deux commandes : garder ses projets, ou les supprimer avec lui. La seconde les liste d'abord, « Annuler » étant le choix par défaut. Elle est refusée pendant une copie, arrête une analyse en cours, et n'efface que les données de l'application.

Pour avancer, un seul bouton, toujours au même endroit en bas à droite : **« Continuer : » suivi du nom de l'étape suivante** (raccourci ⌘]). Il est grisé tant que l'étape n'est pas prête, et son infobulle dit ce qui manque. Le bouton **« Retour »**, juste à sa gauche (raccourci ⌘[), revient à l'étape précédente, comme un clic sur une étape dans la barre latérale.

L'inspecteur à droite est fermé au départ. Il s'ouvre de lui-même quand vous sélectionnez un jeu à l'étape Sélection, et se montre ou se cache par le bouton en haut à droite. Hors sélection d'un jeu, il présente le projet : nom, groupe, DAT, dates, sources.

Revenir à une étape précédente ne perd rien : les étapes suivantes passent « à revoir ». Une analyse en cours sur un projet est signalée dans la barre latérale même si vous regardez un autre projet.

## Les six étapes

### 1. Mes dossiers

Deux cadres : les dossiers de roms et, séparément, les dossiers de BIOS. On ajoute un dossier par bouton ou en le glissant dans le cadre. Quand plusieurs dossiers portent le même nom (par exemple trois dossiers « nes » rangés dans des dossiers parents différents), chacun est nommé par le bout de chemin qui le distingue, comme « ROMS_old/nes », partout dans l'application ; le chemin complet s'affiche sous le nom et en info-bulle. L'accès aux dossiers est mémorisé entre deux lancements (bac à sable macOS). Les dossiers d'images locales se désignent à part (voir ci-dessous).

**Dossiers d'images (lot 6).** Les dossiers « images » et « videos » présents dans chaque source (disposition RetroBat / Batocera) sont pris en compte sans rien faire. Tout autre dossier d'images se désigne dans le cadre « Dossiers d'images » : dossier ES-DE (`ES-DE/downloaded_media/<système>`), sortie de Skraper, packs Progetto-Snaps (.zip lus sans extraction). Ces dossiers sont lus seulement, jamais modifiés.

### 2. Catalogue (DAT)

Choix du DAT qui décrit la collection. La bibliothèque DAT (fenêtre ⌘⇧D) accueille les fichiers No-Intro (fichier ou pack zip, glissé ou importé ; No-Intro impose un téléchargement manuel), Redump (téléchargement direct depuis l'application, système par système), et les DAT arcade. Un projet est lié à un DAT ; si le DAT change de version, l'étape Analyse le signale.

**Arcade : un DAT par cœur.** Un jeu MAME est un « set » : une archive dont les roms peuvent dépendre d'un parent, d'un BIOS (Neo Geo…) et de périphériques internes. Chaque émulateur attend sa propre version des sets : un set valable pour MAME 2003-Plus peut être refusé par MAME courant. Le menu « Télécharger des DAT… › Cœurs arcade » ouvre un panneau avec les trois cœurs :

- **MAME courant** : aucun DAT n'est publié en ligne ; on importe le fichier produit par `mame -listxml > mame.xml` ou téléchargé sur Progetto-Snaps. La version de MAME est lue dans le fichier et affichée.
- **MAME 2003-Plus** : XML téléchargé directement depuis le dépôt GitHub du cœur ; sa « version » est la date de sa dernière modification dans le dépôt.
- **FBNeo** : liste des DAT publiés dans le dépôt GitHub (arcade, plus quelques consoles) ; chacun se télécharge d'un clic, la version d'en-tête est complétée par la date du dépôt.

Seuls `raw.githubusercontent.com` et `api.github.com` sont contactés pour ces téléchargements. À l'étape Catalogue (DAT), un DAT arcade affiche son cœur ; il faut prendre celui que RetroBat lance réellement.

### 3. Analyse

L'application parcourt les sources, calcule les empreintes (CRC32, MD5, SHA-1) en arrière-plan, avec progression et bouton d'annulation, puis compare au DAT. Elle lit directement dans les archives .zip, .7z et .rar, reconstruit les pistes des images .chd pour les comparer aux DAT Redump, et regroupe les jeux sur disque (.cue + .bin, .gdi, .ccd, .iso). Les empreintes sont mises en cache : une deuxième analyse ne recalcule que ce qui a changé.

**L'analyse part seule.** En arrivant sur l'étape, elle démarre sans clic s'il n'y a pas encore de rapport, ou si le rapport ne correspond plus au projet : DAT changé ou mis à jour, dossier source ou BIOS ajouté ou retiré. Si vous l'annulez, elle n'est pas relancée dans votre dos : le bouton « Analyser à nouveau » reste à votre disposition.

Chaque fichier reçoit un statut :

- **Conforme** : empreinte et nom correspondent au DAT.
- **Renommée** (nom erroné) : l'empreinte correspond à une rom du DAT, mais le fichier porte un autre nom. Le jeu est reconnu quand même, et affiché partout sous son nom officiel. **Le fichier n'est pas renommé dans la source** (lecture seule). C'est au lot 4, lors de la consolidation, que la rom sera copiée dans le dossier cible sous le nom exact du DAT, après la simulation.
- **Inconnue** : empreinte absente du DAT.
- **Manquante** : rom du DAT absente des sources (onglet « Manquants »).
- **Partielle** : jeu dont certaines roms manquent.
- **Doublon** : même rom présente plusieurs fois ; chaque exemplaire est listé avec sa source.

Les fichiers de BIOS sont vérifiés à part, contre un catalogue de BIOS connus. Les archives corrompues sont signalées sans arrêter l'analyse.

**Collections arcade (DAT MAME, MAME 2003-Plus, FBNeo).** Chaque rom est reconnue par son empreinte, quelle que soit l'archive où elle est rangée. L'onglet « Sets » donne l'état de chaque set :

- **Complet** : toutes les roms exigées existent quelque part dans les sources, celles du parent et des périphériques comprises, les disques .chd attendus sont là, et le BIOS dont le jeu dépend est utilisable.
- **BIOS utilisable** : un BIOS arcade (Neo Geo…) regroupe souvent plusieurs variantes interchangeables (Europe, Japon, UniBIOS…), dont une seule sert à la fois. Il est jugé utilisable quand ses roms communes sont toutes là avec au moins une variante complète ; quand le DAT ne déclare pas de variantes, quand au moins les trois quarts de ses roms sont là. Les variantes absentes restent listées comme manquantes sous le BIOS, mais ne rendent plus chaque jeu incomplet. Si le BIOS n'est pas utilisable, il apparaît dans les « Dépendances manquantes » du jeu.
- **Partiel** : des roms propres au set sont présentes, mais il en manque (ou un périphérique requis manque : colonne « Dépendances manquantes »).
- **Manquant** : aucune rom propre au set.

Les BIOS et les périphériques sont listés à part des jeux (filtre « Type ») ; les machines mécaniques (flippers) et les sets non exécutables ne comptent pas comme jeux. Le résumé indique l'**organisation détectée** de la collection : *non-merged* (chaque archive contient toutes les roms de son jeu), *split* (les roms communes au parent ne sont que dans l'archive du parent), *merged* (les clones sont rangés dans l'archive du parent), ou mixte. Dans l'onglet « Manquants », une rom partagée (par exemple une rom du BIOS Neo Geo) n'est listée qu'une fois, sous le set qui la possède. Les samples sont repérés par une archive du même nom que le set de samples. Les sets s'exportent en CSV et en PDF (avec année, fabricant, joueurs, boutons, orientation de l'écran, qui serviront aux listes de sélection).

**Fichiers ignorés** : images, vidéos, mp3, manuels et textes, fichiers de configuration des frontends et téléchargements inachevés (.tmp) ne sont jamais des roms. Ils sont sautés sans être lus, sur disque comme dans les archives, pour ne pas polluer la liste des inconnus. Les pistes audio de jeux sur disque (.wav, .ogg, .flac), les .xml et les .dat ne sont pas ignorés.

Si une source ne contient aucun fichier analysable (dossier vide, mal choisi, ou ne contenant que des fichiers ignorés), un bandeau le signale en tête de l'étape Analyse, avec un bouton vers l'étape Mes dossiers.

Le rapport s'exporte en CSV ou en PDF (état complet, roms manquantes, fichiers inconnus). Une analyse annulée conserve ce qui a été fait.

### 4. Sélection

La liste des jeux présents, construite à partir du rapport et du DAT, avec des colonnes configurables (clic droit sur l'en-tête ; le choix est mémorisé). Le nom de chaque jeu est décomposé : titre, régions, langues, révision, numéro de disque, catégories (bêta, prototype, démo, hack, non licencié, mauvais dump…), genre deviné d'après le titre (cartes, mahjong, casino…). Un jeu est « complet » quand toutes ses roms sont là, « vérifié » quand le DAT marque son dump vérifié. Les noms No-Intro et Redump ne contiennent pas l'année : elle viendra des DAT MAME (lot 5) et des métadonnées ScreenScraper (lot 6), de même que les images.

Les règles se combinent dans cet ordre :

1. **Exclusions** (bouton « Exclure ») : catégories, genres, régions (celles présentes dans la collection ; un jeu « Japan, USA » reste tant qu'une de ses régions n'est pas exclue), et autres règles (jeux complets seulement, dumps vérifiés seulement, fichiers inconnus exclus). Par défaut : mauvais dumps exclus, inconnus exclus, complets seulement.
2. **Une version par jeu** (règle dite 1G1R) : quand un jeu existe en plusieurs versions (régions, langues, révisions), une seule est gardée. Les versions d'un même jeu sont reconnues par les liens parent/clone du DAT No-Intro ; sans ces liens (Redump), par le titre. Les disques d'un jeu multi-disques vont ensemble. La version gardée est celle qui satisfait le mieux les critères, dans l'ordre choisi : région préférée, langue préférée, standard vidéo (PAL / NTSC), dump vérifié, jeu complet, révision la plus récente. Les préréglages France (par défaut), Europe, USA et Japon fixent les régions, langues et standard ; le bouton « Règles… » permet de tout modifier.
3. **Exceptions par nom**, prioritaires sur tout : « Toujours garder » et « Toujours exclure ». Elles se posent avec la case à cocher d'une ligne (cochée : gardé ; décochée : exclu ; si plusieurs lignes sont sélectionnées, la case agit sur toutes ; aucune exception n'est créée quand les règles donnent déjà l'état voulu), par le menu contextuel sur une ou plusieurs lignes, ou dans l'inspecteur du jeu. Une exception vaut pour tous les disques du jeu. « Toujours exclure » l'emporte sur « toujours garder ».

Au-dessus de la liste : filtre texte (nom, région, parent), menu « Région affichée » (n'agit que sur l'affichage), affichage Tous / Retenus / Exclus, résumé (jeux retenus, fichiers, taille). La colonne « Motif » et l'inspecteur disent pourquoi un jeu est écarté, par exemple « Autre version retenue : … ».

Les **fichiers inconnus du DAT** ne sont pas mêlés aux jeux : ils sont masqués, et une ligne au-dessus du tableau indique leur nombre avec un bouton « Afficher ». Affichés, ils viennent après les jeux. Si vous choisissez d'inclure les inconnus dans la sélection (panneau Exclure), ils sont toujours montrés, puisqu'ils seront copiés.

**Filtres enregistrés** (menu « Filtres ») : les réglages d'exclusion et de « une version par jeu » se sauvegardent sous un nom et se réappliquent à n'importe quel projet. Les exceptions par nom, propres à chaque collection, n'en font pas partie.

Tous les réglages sont enregistrés dans le projet ; la même sélection rejouée sur les mêmes fichiers donne toujours le même résultat.

**Collections arcade (lot 5b).** Avec un DAT MAME ou FBNeo, la liste ne montre que les jeux jouables présents : les BIOS, les périphériques, les flippers et les sets absents n'y figurent pas (les BIOS et périphériques nécessaires seront copiés automatiquement à la sortie). Chaque jeu porte son titre complet, son set (nom court MAME), l'année, le fabricant, le nombre de joueurs et de boutons, et l'orientation de l'écran. La règle « une version par jeu » s'appuie sur les liens parent/clone du DAT : à région égale, le set parent (version de référence de MAME) passe avant ses clones.

Le panneau « Exclure » gagne une colonne « Arcade » : écran horizontal ou vertical, jeux bien émulés seulement, joueurs et boutons minimum. Le bouton **« Listes… »** ouvre l'assistant des listes (F-20) :

- **Critères thématiques** : écran vertical, 4 boutons ou plus, multijoueur, bien émulés, avec le nombre de jeux concernés dans votre collection.
- **Listes de classiques** : Top 50, Top 200, meilleurs jeux des années 80, des années 90, tirés d'une liste de 200 titres embarquée ; un clone compte comme son parent.
- **Liste importée (CSV)** : un jeu par ligne, nom de set ou titre ; chaque ligne est résolue contre le DAT (reconnu et présent, reconnu mais absent, inconnu du DAT).

L'assistant affiche le **rapport des jeux absents** de la collection avant toute copie, exportable en CSV. Une liste appliquée écarte les jeux qui n'en font pas partie (motif « Hors de la liste »), elle se cumule avec les autres filtres et la règle « une version par jeu ».

**Images d'un jeu (lot 6a, F-02, F-11).** Les images sont rattachées à chaque jeu par leur nom : nom du jeu dans le DAT, nom de set pour l'arcade, ou nom de fichier de la rom. Le type est deviné d'après le suffixe du nom (RetroBat : -thumb jaquette, -image capture, -marquee, -fanart, -video) ou le dossier qui contient l'image (ES-DE : covers, screenshots, titlescreens, marquees, 3dboxes, miximages, fanart, physicalmedia, videos ; libretro : Named_Boxarts, Named_Snaps, Named_Titles ; Progetto-Snaps : snap, titles, flyers, cabinets). Une image dont le type n'est pas reconnu est quand même rattachée, classée « autre ». Les fichiers inachevés (.tmp) sont ignorés.

L'inspecteur d'un jeu affiche une section « Images » : une vignette par type affiché, avec le nom du type ; un jeu sans image montre un emplacement vide barré. Un clic sur une image la révèle dans le Finder. Les types affichés se choisissent dans Réglages › Images (jaquette, capture, écran-titre et marquee par défaut). Une colonne « Vignette », masquée par défaut (clic droit sur l'en-tête du tableau), montre la jaquette, sinon la capture, dans la liste. Les vidéos sont repérées et comptées mais pas lues dans l'application.

**Images en ligne (lot 6b, F-03).** Le bouton « Images en ligne… » de l'étape Sélection cherche les images manquantes des jeux retenus (ou de tous les jeux connus du DAT), pour les types choisis : capture, jaquette, écran-titre. Deux sources, et seulement elles :

- **libretro-thumbnails**, sans compte, toujours : le système est déduit du DAT (« Nintendo - Nintendo Entertainment System », « Sega - Saturn », « MAME » pour MAME et MAME 2003-Plus, « FBNeo - Arcade Games »), le fichier porte le nom du jeu (ou la description du set pour l'arcade).
- **ScreenScraper**, si vos identifiants sont saisis dans Réglages › ScreenScraper (trousseau macOS) et si l'application a été compilée avec ses identifiants développeur : identification par empreinte de la rom, images complémentaires, et fiche du jeu (année, éditeur, développeur, genre, joueurs, résumé) affichée dans l'inspecteur. Ces métadonnées donnent la colonne « Année » et « Éditeur » pour les consoles et le filtre « Années » du panneau Exclure.

Les images reçues vont dans le dossier de l'application (`Images/<système>/<type>/`), jamais ailleurs, et sont rattachées aux jeux comme les images locales. Une image déjà reçue n'est jamais retéléchargée ; un jeu introuvable n'est pas redemandé avant trente jours. Progression, annulation et bilan (téléchargées, déjà présentes, introuvables, échecs, fiches) dans la feuille.

### 5. Destination

À gauche, les réglages, enregistrés dans le projet :

- **Dossier cible** : choisi par le panneau système, accès mémorisé. Tout ce que l'application écrit va sous ce dossier. Il doit être séparé des dossiers du projet (roms, BIOS, images) : l'application refuse une cible qui est l'un d'eux, qui est placée dedans ou qui en contient un. Le contrôle est refait à l'ajout d'un dossier et juste avant la copie. La place libre affichée vaut aussi pour les disques externes.
- **Appareil ou logiciel de jeu** (profil) : RetroBat (par défaut), Batocera, ES-DE, RetroDECK, MiSTer, Analogue Pocket, ou aucun. Le profil fixe l'arborescence : « roms/nes/… » pour RetroBat, « ROMs/nes/… » pour ES-DE, les BIOS dans « bios/ ». Le nom du dossier système est déduit du DAT du projet ; si le DAT n'est pas dans la table, un nom est dérivé du nom du DAT et un avertissement le signale.
- **RetroDECK, MiSTer, Analogue Pocket** (25 décembre 2026, d'après la documentation de chacun, jamais essayés sur l'appareil). RetroDECK : « roms/ », « bios/ » et images dans « ES-DE/downloaded_media/ », la cible étant le dossier « retrodeck ». MiSTer : « games/NES/… » ; les .7z et .rar sont extraits, un jeu sur disque a son dossier avec tous ses disques, les archives MAME vont dans « games/mame/ ». Analogue Pocket : « Assets/nes/common/… » ; toutes les archives sont extraites, les .chd et l'arcade ne sont pas pris en charge. Sur ces deux appareils, les BIOS sont renommés et rangés avec les jeux, aucune image n'est copiée, et un système sans emplacement connu n'est pas exporté : la simulation le dit.
- **Format** : copie à l'identique ; compression .zip au format TorrentZip (même contenu → archive identique au bit près, quel que soit l'outil, et un zip source déjà conforme est copié tel quel) ; compression .7z (LZMA2) ; conversion .chd sans perte des jeux .cue/.bin et .iso, comme chdman (les .chd existants sont copiés tels quels, les .gdi et .ccd aussi). Une rom mal nommée à l'intérieur d'une archive source reprend son nom du DAT dans l'archive produite.
- **Sous-dossiers de classement** : par lettre (A, B, …, # pour les titres commençant par un chiffre), par région, ou les deux dans l'ordre choisi, à l'intérieur du dossier système.
- **BIOS** : copie des BIOS trouvés à l'analyse dans le dossier bios, sous leur nom attendu.
- **Remplacer les fichiers déjà présents** : décoché par défaut, un fichier existant dans la cible n'est jamais écrasé.

Seules les options qui s'appliquent au projet sont proposées : la conversion en .chd n'apparaît que s'il contient des jeux sur disque, la case de copie des BIOS seulement si des BIOS ont été trouvés.

À droite, la **simulation**, qui se fait seule dès qu'un dossier cible est choisi et se refait à chaque changement de réglage ou de sélection : la liste de tout ce qui sera fait, fichier par fichier, sans rien écrire. Pour chaque fichier : état (à écrire, déjà présent, présent avec une taille différente), jeu, destination, action, taille, source, remarques. Les totaux donnent le nombre de jeux, de fichiers à écrire, le volume et l'espace libre de la cible. La simulation n'écrit jamais rien. Le bouton « Relire la cible » ne sert que si des fichiers ont été ajoutés dans le dossier cible entre-temps. Règles appliquées :

- Un seul exemplaire par rom, même si le jeu est présent dans plusieurs sources.
- Une rom nue est copiée sous le nom exact du DAT, ce qui corrige les noms erronés. Une archive ou un .chd est copié tel quel, sous le nom du jeu ; si une entrée est mal nommée à l'intérieur d'une archive, la remarque le dit (le renommage interne demande une recompression, prévue au 4c).
- Les fichiers inconnus ne sont copiés que si la sélection les inclut, sous leur nom d'origine.
- La même simulation sur les mêmes fichiers et réglages donne toujours la même liste.

**Collections arcade (lot 5c).** Avec un DAT MAME ou FBNeo, l'étape Destination remplace le choix du format et des sous-dossiers par une section « Sets arcade » :

- **Organisation** : *non-merged* (recommandé : chaque jeu est autonome, son archive contient toutes ses roms, celles partagées avec le parent comprises), *split* (le clone ne contient que ses roms propres et l'archive du parent est exportée avec lui, même s'il n'est pas retenu), ou *merged* (les clones retenus sont rangés dans l'archive du parent).
- **Seulement les jeux complets** : un jeu dont il manque une rom, un disque ou un périphérique n'est pas exporté ; la simulation liste ces sets dans un bandeau. Décoché, le jeu est reconstruit avec ce qui existe, avec la remarque « set incomplet ».

Chaque archive est **reconstruite** en TorrentZip d'après le DAT : les roms sont prises dans n'importe quelle archive des sources, sous leur nom officiel, puis relues et comparées aux empreintes du DAT. Les **fichiers annexes** requis par les jeux retenus sont ajoutés automatiquement (F-19) : archives de BIOS (neogeo.zip… ; un BIOS utilisable mais incomplet est exporté avec les roms trouvées, remarque « variantes facultatives manquantes ») et de périphériques dans le dossier des jeux, disques .chd dans un sous-dossier au nom du set (`roms/mame/area51/area51.chd`), samples dans `bios/<cœur>/samples/` (`bios/mame/samples`, `bios/mame2003-plus/samples`, `bios/fbneo/samples`). Le dossier système dépend du cœur du DAT : `roms/mame` pour MAME et MAME 2003-Plus, `roms/fbneo` pour FBNeo. Ces emplacements sont ceux attendus par RetroBat avec les cœurs libretro. Recette du 15 novembre 2026 : un clone non-merged sans son parent et un jeu Neo Geo avec son BIOS exporté à côté démarrent avec le moteur FBNeo de RetroArch ; l'emplacement des samples et un cœur MAME n'ont pas pu être essayés sur ce Mac.

**Images (lot 6c, F-11, F-13).** La section « Images » de l'étape Destination copie, pour chaque jeu retenu, une image par type coché (capture, jaquette, écran-titre, marquee, vidéo), prise d'abord dans vos dossiers puis dans les images téléchargées. L'emplacement suit le profil : RetroBat et Batocera `roms/<système>/images/<jeu>-image.png` (capture), `-thumb` (jaquette), `-title`, `-marquee` et `videos/<jeu>-video.mp4` ; ES-DE `ES-DE/downloaded_media/<système>/screenshots`, `covers`, `titlescreens`, `marquees`, `videos` ; sans profil `images/<jeu>-<type>.png`. Pour l'arcade, l'image porte le nom du set et n'est copiée que si le set l'est. Une image rangée dans un pack .zip (Progetto-Snaps) est extraite à la volée, le pack n'est pas modifié. Comme tout fichier écrit, chaque image est relue et vérifiée, et l'annulation la déplace dans « _annulé ».

Les modèles de dossiers (F-33) acceptent désormais aussi l'**éditeur** et l'**année** (métadonnées ScreenScraper ou DAT arcade ; « Other » quand l'information manque), dans l'ordre où les cases sont cochées.

### 6. Copie et rapport

L'exécution suit exactement le plan simulé ; sans simulation, rien ne démarre. Le récapitulatif rappelle la cible, le nombre de jeux et de fichiers, le volume et l'espace libre. Si des fichiers déjà présents doivent être remplacés, une confirmation est demandée avant de lancer. En arrivant sur l'étape, le plan est recalculé s'il n'est plus en mémoire (application relancée, consolidation terminée ou annulée) : le récapitulatif et le bouton de lancement sont toujours là, la dernière opération en dessous.

Pendant la copie : progression, fichier en cours, bouton « Arrêter ». Chaque fichier est d'abord écrit sous un nom temporaire, par clone APFS quand la source et la cible sont sur le même volume (instantané, sans espace supplémentaire), sinon par copie classique. Il est ensuite relu et comparé à son empreinte ; en cas de différence, le fichier n'est pas livré et l'erreur est signalée. Un fichier qui occupait déjà la destination est déplacé dans « _annulé/<date de l'opération>/remplacés/ » avant d'être remplacé. Rien n'est jamais effacé, en dehors des fichiers temporaires de l'opération elle-même.

Le journal de l'opération est enregistré après chaque fichier dans le dossier de l'application. Une copie arrêtée ou interrompue par une fermeture reprend là où elle s'était arrêtée, sans recopier ce qui l'a déjà été. La reprise suit les réglages et le dossier cible du départ, même s'ils ont changé depuis.

Une archive qui contient plusieurs jeux, ou un jeu réparti sur plusieurs archives, est livrée par extraction des seuls fichiers du jeu voulu. Un BIOS rangé dans une archive est livré extrait, sous son nom attendu.

Sur une clé FAT32 ou exFAT, macOS ajoute à côté de chaque fichier un fichier caché « ._nom ». L'application ne peut pas les retirer (protection de macOS). RetroBat et Batocera les ignorent, sauf si l'affichage des fichiers cachés y est activé. Pour les retirer, dans le Terminal : `dot_clean -m` suivi du chemin du dossier copié.

Règles de sûreté ajoutées en décembre 2026 : l'avancement est enregistré avant et après la mise en place de chaque fichier, et la copie s'arrête si cet enregistrement échoue ; « Arrêter » agit au milieu d'un gros fichier ; le Mac ne se met pas en veille ; quitter pendant une copie demande confirmation ; un projet en cours de copie ne peut pas être supprimé ; un fichier apparu dans la cible après la simulation n'est jamais remplacé ; si une conversion .chd échoue, les fichiers d'origine sont copiés à la place. La place exigée comprend une marge de 1 % (100 Mo au moins). Avec le profil RetroBat, les caractères que Windows refuse dans un nom deviennent un tiret.

L'annulation exige que le disque cible soit branché. Un fichier modifié depuis la copie est laissé en place et signalé. Si des déplacements échouent, l'annulation peut être relancée.

« Annuler cette copie » déplace les fichiers copiés par l'opération dans « _annulé/<date de l'opération>/ » et remet à leur place les fichiers qu'elle avait remplacés. Le dossier « _annulé » reste à votre disposition ; l'application n'y touche plus. Des boutons « Ouvrir dans le Finder » donnent accès au dossier cible et au dossier « _annulé » depuis l'étape Copie et rapport, au dossier cible depuis l'étape Destination, et à chaque dossier source depuis l'étape Mes dossiers ou l'inspecteur (clic droit).

Pour une archive ou un .chd produit, la vérification relit chaque entrée ou chaque piste et la compare à son empreinte ; un .chd est de plus contrôlé par son SHA-1 interne.

Le menu « Exporter le rapport » de la dernière opération enregistre un CSV ou un PDF : état de l'opération, comptes, volume, clones, puis chaque fichier avec son état, sa destination, sa source, ses empreintes et son erreur éventuelle. L'étape Analyse exporte de même l'état de la collection (complet, manquant, inconnu) en CSV ou en PDF.

## Réseau et hors ligne

**Tout fonctionne sans connexion, sauf les téléchargements et la recherche de mise à jour.** Projets, analyse, sélection, simulation, consolidation, rapports, journal, images déjà présentes : rien de tout cela n'ouvre de connexion. Au repos, l'application n'en ouvre aucune.

**Ce qui passe par Internet**, et seulement à votre demande :

| Action | Adresse contactée |
| --- | --- |
| Télécharger un DAT Redump (Bibliothèque DAT) | redump.org |
| Ouvrir la fenêtre des DAT arcade (liste des DAT FBNeo), télécharger un DAT MAME 2003-Plus ou FBNeo | api.github.com, raw.githubusercontent.com |
| Chercher des images en ligne (étape Sélection) | thumbnails.libretro.com, puis ScreenScraper si un compte est saisi (api.screenscraper.fr, screenscraper.fr, neoclone.screenscraper.fr) |
| Rechercher les mises à jour (menu de l'application) | api.github.com |

Les liens vers Dat-o-Matic, TOSEC et Progetto-Snaps, comme la page de téléchargement d'une nouvelle version, s'ouvrent dans votre navigateur : ce n'est pas l'application qui s'y connecte.

**Le garde-fou.** Une seule porte de sortie existe dans le code. Elle refuse, avant toute connexion, une adresse qui n'est pas dans la liste ci-dessus, et ne suit pas un serveur qui renverrait ailleurs. Les connexions sont chiffrées (https), à une exception près : redump.org ne propose pas de connexion chiffrée ; le fichier reçu est contrôlé (archive zip, puis lecture du DAT) avant d'être importé. Aucun cookie, aucun cache réseau, aucune télémétrie.

**Sans connexion.**
- Un téléchargement de DAT affiche « Pas de connexion à Internet… » ; rien n'est modifié, on relance une fois connecté. La fenêtre des DAT arcade propose alors une liste de secours des DAT FBNeo.
- La recherche d'images s'arrête d'elle-même au premier constat (« Arrêté : pas de connexion »), ou après trois pannes d'affilée si le serveur ne répond plus. Les images déjà reçues sont gardées.
- Une panne n'est jamais retenue comme « image introuvable » : seule une réponse nette du serveur (« cette image n'existe pas ») est mémorisée 30 jours. Après une coupure, une panne du serveur ou une connexion à un Wi-Fi d'hôtel avec page d'accueil, il suffit de relancer la recherche.
- La recherche de mise à jour affiche « Recherche impossible », avec la raison ; le reste de l'application n'est pas touché.

## Rechercher les mises à jour

L'application ne se met pas à jour toute seule et ne cherche jamais seule une nouvelle version : ni au lancement, ni à intervalles.

**Menu AS-ROMS › Rechercher les mises à jour…** (sous « À propos »). L'application demande à GitHub le numéro de la dernière version publiée du projet, le compare au sien, et affiche l'un de ces résultats dans une petite fenêtre :

| Résultat | Ce que vous voyez |
| --- | --- |
| À jour | « Vous avez la dernière version », avec la version installée et la dernière version publiée |
| Nouvelle version | « La version X est disponible », et le bouton **Ouvrir la page de téléchargement**, qui l'affiche dans votre navigateur |
| Aucune version publiée | « Aucune version publiée pour l'instant », avec la version installée : il n'y a rien à mettre à jour |
| Recherche impossible | La raison (pas de connexion, serveur injoignable), et le bouton **Réessayer** |

**Ce que la commande ne fait pas.** Elle ne télécharge rien et n'installe rien : vous téléchargez la nouvelle version, quittez l'application et la remplacez dans le dossier Applications ; vos projets et vos données sont conservés. Elle n'envoie rien sur vous, votre collection ou votre Mac : seule la question « quelle est la dernière version ? » part. Seule une page de téléchargement appartenant au projet peut être ouverte.

Chaque recherche est inscrite au journal (« Recherche de mise à jour »).

**Tant qu'aucune version n'est publiée**, la commande interroge la page du projet (`AdaptedSoft/AS-roms` sur GitHub), qui répond qu'il n'y a rien, et l'application affiche « Aucune version publiée pour l'instant ».

## L'aide intégrée

L'application embarque son aide, lisible sans connexion, en français ou en anglais selon la langue de l'interface.

- **Menu Aide** : « Aide d'AS-ROMS » (⌘?) ouvre l'aide à la page de l'étape affichée, ou aux premiers pas si aucun projet n'est ouvert ; « Premiers pas », « Glossaire » et « Notice d'installation et de premier lancement » ouvrent directement ces pages.
- **Bouton « ? »** de la barre d'outils : même effet que ⌘?, la page de l'étape affichée.
- **Fenêtre d'aide** : la liste des pages à gauche, dans l'ordre du parcours (pour commencer, les six étapes, pour aller plus loin, à consulter) ; la page à droite. Les liens d'une page mènent à une autre page de l'aide ; aucun lien ne sort de l'application.

Les pages sont des fichiers texte rangés dans l'application, un par page et par langue (`Gestionnaire ROMS/Resources/fr.lproj/help-*.md` et `en.lproj/help-*.md`). Ce guide reste la source du contenu français : toute modification du guide qui change le comportement décrit doit être reportée dans la page d'aide correspondante, dans les deux langues. Des tests vérifient que les deux langues ont les mêmes pages, le même plan et aucun lien cassé.

Les quatorze pages : Premiers pas, Principes, une page par étape (1. Mes dossiers à 6. Copie et rapport), Arcade, Images, Fenêtres annexes, Limites connues, Glossaire, Notice d'installation et de premier lancement.

**Le glossaire dans les écrans.** Un petit bouton « i » suit les termes techniques là où ils apparaissent : DAT (étape Catalogue (DAT)), empreinte et organisation des sets (Analyse), une version par jeu (Sélection), appareil ou logiciel de jeu, sets arcade et format de sortie (Sortie). Il affiche la définition du glossaire dans une bulle, avec un lien « Voir le glossaire » qui ouvre l'aide sur ce terme. La définition affichée est celle du fichier du glossaire : il n'y a qu'un seul texte à tenir à jour.

**L'accueil de premier lancement.** Tant qu'aucun projet n'existe, la zone centrale présente l'application : les six étapes avec une ligne chacune, les trois principes (dossiers d'origine seulement lus, rien d'écrit sans simulation, aucun fichier supprimé), et deux boutons, « Lire les premiers pas » et « Créer mon premier projet… ». Dès qu'un projet existe, la liste des projets reprend sa place.

## Fenêtres annexes


- **Bibliothèque DAT** (⌘⇧D) : DAT importés, versions, téléchargements Redump et arcade (MAME 2003-Plus, FBNeo), guide d'import No-Intro.
- **Journal** (⌘⇧J) : historique des opérations, filtrable.
- **Réglages** : langue (français, anglais ; sinon celle du Mac), types d'images affichés et vignette de la liste, compte ScreenScraper (identifiants dans le trousseau, bouton « Vérifier » ; visible mais grisé tant que l'application est construite sans identifiants développeur).

## Langues

Toute l'interface existe en français et en anglais, selon la langue du Mac ou le choix fait dans Réglages › Langue. C'est aussi le cas des messages d'erreur, des problèmes signalés par l'analyse et des lignes du journal. Une ligne du journal reste dans la langue où elle a été écrite.

## Diffusion

L'application est distribuée sous la forme d'un fichier d'installation `.dmg`, non signé par Apple : chaque utilisateur l'autorise une fois au premier lancement (voir la notice, menu **Aide**, reprise dans `README.md` et sur le disque du `.dmg`).

**Fabriquer le fichier.** Une seule commande, depuis le dossier du projet : `Diffusion/fabriquer-dmg.sh`. Elle :

1. construit l'application en version Release (les symboles de débogage en sont retirés, donc aucun chemin du Mac de construction n'y reste) ;
2. en fait une copie propre, hors du dossier du projet, et vérifie sa signature au contrôle strict ;
3. lance le **contrôle de confidentialité** (`Diffusion/controle-confidentialite.py`) : recherche du nom du compte du Mac, du nom et de l'adresse de l'auteur Git, et de tout chemin de dossier personnel. Le script ne contient aucune de ces informations, il les lit sur le Mac au moment du contrôle. S'il trouve quoi que ce soit, rien n'est fabriqué ;
4. assemble le disque : l'application, un raccourci vers Applications, les notices `LISEZ-MOI.txt` et `READ-ME.txt`, la licence ;
5. vérifie le `.dmg` produit (intégrité, signature de l'application qu'il contient, second contrôle de confidentialité) et affiche son empreinte SHA-256.

Le fichier est écrit dans `build/diffusion/`, qui n'est pas suivi par Git.

**Ce que contient une version publiée.** Aucun identifiant développeur ScreenScraper : le script refuse de fabriquer le `.dmg` si l'application construite en contient (fichier `Config/Secrets.xcconfig` présent au moment de la construction) ; les images viennent des dossiers de l'utilisateur et de libretro-thumbnails. Aucun jeu, aucun BIOS, aucun DAT.

## Le nom de l'application

L'application s'appelait « Gestionnaire ROMS » jusqu'à la version 1.0. L'identifiant technique, le dossier de données, le trousseau et le projet Xcode gardent l'ancien nom : l'application renommée retrouve ainsi les projets, les DAT et les réglages existants. Installée à côté de la version 1.0, elle partage ses données ; l'ancienne se met à la corbeille.

## Limites connues

- Redump est contacté sans chiffrement : le site ne répond pas en https. Un DAT pourrait en théorie être modifié pendant le téléchargement.
- Le glisser-déposer d'un projet d'un groupe à un autre dans la barre latérale ne fonctionne pas ; utiliser le menu « … ».
- Sans lien parent/clone dans le DAT, deux jeux différents portant le même titre seraient confondus par la règle « une version par jeu ».
- La complétude multi-disques ne vaut que pour les DAT qui listent chaque disque.
- Partages réseau et NAS sont reportés à une version ultérieure.
- Arcade : la taille affichée d'un jeu à l'étape Sélection ne compte que ses roms propres (celles du BIOS et du parent sont comptées une fois, sous leur set) ; la taille à écrire exacte est celle de la simulation.
- Arcade : les disques .chd d'un clone partagés avec son parent ne sont copiés qu'une fois, dans le dossier du parent (MAME les y cherche aussi). Les sets « merged » rangent une rom de clone homonyme d'une rom du parent sous un sous-dossier au nom du clone.
- Arcade : le DAT de MAME courant (-listxml, plusieurs centaines de Mo) est lu en flux mais chargé en mémoire à chaque analyse ; un set est jugé sur les empreintes de ses roms, pas sur le nom de son archive. Les disques .chd arcade sont reconnus par le SHA-1 de leur en-tête (celui des DAT), ce qui impose une nouvelle lecture des .chd déjà analysés avant ce lot (cache des empreintes renouvelé).
