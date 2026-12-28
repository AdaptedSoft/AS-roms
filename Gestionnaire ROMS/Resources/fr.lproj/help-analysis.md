# 3. Analyse

À cette étape, l'application lit vos dossiers, reconnaît chaque fichier grâce au [DAT](help:glossary#dat) et vous dit ce que contient vraiment votre collection.

## Ce que fait l'analyse {#role}

Elle calcule l'[empreinte](help:glossary#hash) de chaque fichier, puis la cherche dans le DAT. Un jeu est donc reconnu par son contenu, pas par son nom.

Elle lit directement dans les archives .zip, .7z et .rar, sans rien extraire sur le disque. Elle sait aussi lire les jeux sur disque : .cue avec ses .bin, .gdi, .ccd, .iso et .chd.

## Elle démarre seule {#auto}

En arrivant sur l'étape, l'analyse se lance sans clic quand il n'y a pas encore de rapport, ou quand le rapport ne correspond plus au projet : DAT changé, dossier ajouté ou retiré.

Le bouton **Arrêter** l'arrête ; ce qui a déjà été calculé est conservé. Une analyse arrêtée n'est pas relancée dans votre dos : utilisez **Analyser à nouveau** quand vous le voulez.

Les empreintes sont gardées en mémoire d'une fois sur l'autre. Une deuxième analyse ne recalcule que les fichiers nouveaux ou modifiés : elle est beaucoup plus rapide que la première.

## Niveau d'analyse {#niveau}

| Niveau | Ce qui est calculé |
| --- | --- |
| **Rapide** | L'empreinte courte (CRC), lue directement dans les archives .zip quand c'est possible. |
| **Complète** | Les trois empreintes (CRC, MD5, SHA-1) pour chaque fichier. Plus long, plus sûr. |

## Le statut de chaque fichier {#statuts}

| Statut | Ce que cela veut dire |
| --- | --- |
| **Conforme** | Le contenu et le nom correspondent au DAT. |
| **Mal nommée** | Le contenu est bon, mais le fichier porte un autre nom. Le jeu est reconnu quand même. |
| **Incomplet** | Il manque une partie des fichiers du jeu. |
| **Inconnue** | Le contenu n'existe pas dans le DAT. |
| **Manquante** | Le DAT connaît ce fichier, vos dossiers ne l'ont pas. |
| **Doublon** | Le même fichier est présent plusieurs fois ; chaque exemplaire est listé avec son dossier. |

> Un fichier mal nommé n'est jamais renommé dans vos dossiers. Il sera copié sous son nom officiel dans le dossier cible, à l'étape Copie et rapport.

## Les onglets {#onglets}

- **Roms** : tous les fichiers trouvés, avec leur statut. Le filtre accepte un nom, un chemin ou une empreinte.
- **Manquantes** : ce que le DAT connaît et que vous n'avez pas.
- **Problèmes** : archives corrompues ou illisibles. Elles sont signalées sans arrêter l'analyse.
- **BIOS** : les [BIOS](help:glossary#bios) connus pour cette machine, et leur état : présent, invalide, manquant.
- **Sets** : pour l'arcade seulement, l'état de chaque jeu. Voir la page [Arcade](help:arcade#sets).

## Fichiers ignorés {#ignores}

Images, vidéos, musiques .mp3, manuels, fichiers de configuration et téléchargements inachevés ne sont pas des jeux. Ils sont sautés sans être lus, pour ne pas encombrer la liste des fichiers inconnus.

## Si un dossier ne contient rien d'analysable {#source-vide}

Un bandeau le signale en haut de l'étape, avec deux boutons : **Voir les sources** pour corriger, **Retirer du projet** pour l'enlever de la liste.

## Exporter le rapport {#export}

Le menu d'export enregistre un fichier CSV (pour un tableur) ou PDF : état complet, roms manquantes ou fichiers inconnus.

## Étape suivante {#suite}

Quand l'analyse est terminée, **Continuer : Sélection** s'active. Voir [4. Sélection](help:selection).
