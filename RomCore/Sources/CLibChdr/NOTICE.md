# CLibChdr — lecture des fichiers .chd (F-27, lot 2)

Sources de **libchdr** (https://github.com/rtissera/libchdr), copiées telles quelles, sans modification,
pour être compilées par Swift Package Manager. Licence : BSD-3-Clause (`LICENSE.txt`).

Dépendances embarquées :

| Composant | Rôle | Licence |
| --- | --- | --- |
| LZMA SDK 26.02 (`deps/lzma-26.02`) | décodage LZMA (codecs cdlz, lzma) | domaine public (`deps/lzma-26.02/LICENSE`) |
| zstd 1.5.7 (`deps/zstd-1.5.7`, fichier unique) | décodage Zstandard (codecs cdzs, zstd) | BSD-3-Clause |
| dr_flac (`include/dr_libs/dr_flac.h`) | décodage FLAC (codecs cdfl, flac) | domaine public ou MIT-0 |

La zlib embarquée (miniz) n'est pas utilisée : la bibliothèque est compilée avec `CHDR_SYSTEM_ZLIB`
et la zlib fournie par macOS. Le décodeur FLAC alternatif « microflac » (C++) n'est pas inclus.

Toutes ces licences sont compatibles avec la GPLv3 du projet.
