# Glossaire

Les mots techniques que vous rencontrez dans l'application, regroupés par thème.

## Les fichiers {#fichiers}

### Rom {#rom}

La copie, sous forme de fichier, du contenu d'une cartouche, d'une disquette ou d'une puce de borne d'arcade. Par extension, tout fichier de jeu.

### Archive {#archive}

Un fichier qui en contient d'autres, compressés : .zip, .7z, .rar. L'application lit dans les archives sans les extraire.

### Empreinte {#hash}

Une courte signature calculée à partir du contenu d'un fichier (CRC, MD5, SHA-1). Deux fichiers identiques ont la même empreinte, quel que soit leur nom. C'est ainsi qu'un jeu est reconnu, et qu'une copie est vérifiée.

### Dump {#dump}

Le résultat de la copie d'un jeu depuis son support d'origine. Une « copie de référence vérifiée » a été confirmée par plusieurs copies indépendantes. Une « copie défectueuse » (en anglais, « bad dump ») est une copie défectueuse.

### BIOS {#bios}

Un petit programme propre à une machine, dont certains émulateurs ont besoin pour démarrer les jeux (PlayStation, Saturn, Neo Geo…). Il se présente comme un fichier, à ranger là où l'émulateur le cherche.

### CHD {#chd}

Un format qui réunit et compresse, sans perte, tous les fichiers d'un jeu sur disque en un seul fichier .chd. Il est lu directement par la plupart des émulateurs.

## Les catalogues {#catalogues}

### DAT {#dat}

Le catalogue d'une machine : la liste de ses jeux connus, avec le nom officiel et l'empreinte de chaque fichier. L'application compare vos fichiers à ce catalogue.

### No-Intro {#no-intro}

Le groupe qui publie les DAT des consoles à cartouches. Ses DAT se téléchargent à la main sur le site Dat-o-Matic.

### Redump {#redump}

Le groupe qui publie les DAT des consoles à disques. L'application les télécharge elle-même.

### TOSEC {#tosec}

Le groupe qui publie les DAT des ordinateurs rétro, sous forme d'un pack complet.

## La sélection {#selection}

### Parent et clone {#parent-clone}

Quand un jeu existe en plusieurs versions, le DAT en désigne une comme « parent » et les autres comme « clones ». C'est ce lien qui permet de savoir que deux fichiers sont le même jeu.

### Une version par jeu (1G1R) {#1g1r}

La règle qui ne garde qu'une version de chaque jeu, selon vos préférences de région et de langue. En anglais « one game, one ROM », d'où l'abréviation 1G1R.

### Région {#region}

Le pays ou la zone pour lesquels une version d'un jeu a été publiée : Europe, USA, Japon… Elle figure entre parenthèses dans le nom du jeu.

### Exception {#exception}

Un choix que vous posez à la main sur un jeu précis, « toujours garder » ou « toujours exclure ». Il passe avant toutes les règles.

## L'arcade {#arcade}

### Émulateur et cœur {#core}

Un émulateur est le programme qui fait fonctionner les jeux d'une machine ancienne. Dans RetroArch, RetroBat ou Batocera, chaque émulateur est appelé un « cœur ».

### MAME, MAME 2003-Plus, FBNeo {#mame}

Trois émulateurs d'arcade. Chacun attend sa propre version des jeux, donc son propre DAT.

### Set {#set}

En arcade, l'archive d'un jeu, désignée par un nom court (par exemple « pacman »). Elle réunit les fichiers issus des puces de la borne.

### Périphérique {#device}

Un composant partagé par plusieurs bornes d'arcade (une puce de son, par exemple), rangé dans sa propre archive. Les jeux qui en dépendent ne démarrent pas sans elle.

### Samples {#samples}

Des enregistrements sonores qui remplacent, pour quelques vieux jeux, des sons que l'émulateur ne sait pas reproduire.

### Non-merged, split, merged {#layout}

Trois façons de ranger les jeux d'arcade. **Non-merged** : chaque archive contient tout ce qu'il faut à son jeu. **Split** : l'archive d'un clone ne contient que ses fichiers propres, et a besoin de celle du parent. **Merged** : les clones sont rangés dans l'archive du parent.

## La destination {#sortie}

### Frontend {#frontend}

Le programme qui présente votre collection à l'écran et lance les jeux : RetroBat, Batocera, ES-DE…

### Appareil ou logiciel de jeu {#profile}

Aussi appelé profil : le réglage qui range les jeux, les BIOS et les images comme un frontend donné les attend.

### Dossier cible {#target}

Le dossier que vous choisissez pour recevoir la collection triée. C'est le seul endroit, avec le dossier de l'application, où celle-ci écrit.

### Simulation {#simulation}

La liste, fichier par fichier, de ce qui serait écrit dans le dossier cible. Elle n'écrit rien.

### Copie {#consolidation}

L'écriture réelle des jeux retenus vers le dossier cible, avec vérification de chaque fichier.

### TorrentZip {#torrentzip}

Une façon normalisée de fabriquer une archive .zip : le même contenu donne toujours exactement le même fichier, quel que soit l'outil. Deux collections se comparent ainsi sans ambiguïté.

### Clone APFS {#apfs-clone}

Une copie instantanée propre aux disques de macOS : tant que le fichier d'origine et sa copie sont identiques, ils ne prennent la place que d'un seul. À ne pas confondre avec le clone d'un jeu.

### Annulation {#undo}

Le retour en arrière d'une copie. Les fichiers écrits sont déplacés dans un dossier « _annulé », jamais effacés.
