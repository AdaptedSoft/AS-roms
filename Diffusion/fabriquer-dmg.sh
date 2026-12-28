#!/bin/zsh
# Fabrique le fichier d'installation « AS-ROMS-<version>.dmg » (non signé par Apple).
#
# 1. construit l'application en Release ;
# 2. la copie hors du dossier du projet, sans les attributs que macOS pose dans un dossier synchronisé
#    (ils font échouer le contrôle strict de la signature) ;
# 3. contrôle la signature, l'absence d'identifiant développeur, puis de toute information personnelle ;
# 4. assemble le disque : application, raccourci vers Applications, notices, licence ;
# 5. vérifie le .dmg produit.
#
# Rien n'est fabriqué si un contrôle échoue. Usage : Diffusion/fabriquer-dmg.sh
set -euo pipefail

ROOT="${0:A:h:h}"
cd "$ROOT"
PROJECT="Gestionnaire ROMS"
NAME="AS-ROMS"
STAGE="$(mktemp -d "${TMPDIR:-/tmp}/gestionnaire-roms-dmg.XXXXXX")"
trap 'rm -rf "$STAGE"' EXIT

echo "== Construction (Release)"
xcodebuild -project "$PROJECT.xcodeproj" -scheme "$PROJECT" -configuration Release \
    -derivedDataPath build/DerivedData -destination 'platform=macOS' build 2>&1 \
    | grep -E "error:|\*\* BUILD" || true
BUILT="build/DerivedData/Build/Products/Release/$NAME.app"
[[ -d "$BUILT" ]] || { echo "Application introuvable : construction échouée."; exit 1; }
VERSION="$(/usr/libexec/PlistBuddy -c 'Print :CFBundleShortVersionString' "$BUILT/Contents/Info.plist")"

echo "== Identifiants développeur"
# Une version diffusée ne doit contenir aucun identifiant développeur ScreenScraper : ils seraient
# lisibles en clair dans Info.plist. Ils y arrivent si Config/Secrets.xcconfig existe au moment de
# la construction. Les valeurs ne sont jamais affichées.
for KEY in ScreenScraperDevID ScreenScraperDevPassword; do
    VALUE="$(/usr/libexec/PlistBuddy -c "Print :$KEY" "$BUILT/Contents/Info.plist" 2>/dev/null || true)"
    if [[ -n "${VALUE//[[:space:]]/}" ]]; then
        echo "Refus : l'application contient l'identifiant développeur ScreenScraper ($KEY)."
        echo "Renommez Config/Secrets.xcconfig (par exemple en Secrets.xcconfig.off), puis relancez ce script."
        exit 1
    fi
done
echo "Aucun identifiant développeur dans l'application"

echo "== Copie propre"
mkdir "$STAGE/disque"
ditto --noextattr --norsrc "$BUILT" "$STAGE/disque/$NAME.app"
codesign --verify --deep --strict "$STAGE/disque/$NAME.app"
echo "Signature : valide (contrôle strict)"

echo "== Contrôle de confidentialité"
python3 Diffusion/controle-confidentialite.py "$STAGE/disque"

echo "== Assemblage du disque"
ln -s /Applications "$STAGE/disque/Applications"
cp Diffusion/LISEZ-MOI.txt Diffusion/READ-ME.txt "$STAGE/disque/"
cp LICENSE "$STAGE/disque/LICENCE.txt"
mkdir -p build/diffusion
FINAL="build/diffusion/AS-ROMS-$VERSION.dmg"
# Fabriqué et vérifié hors du dossier synchronisé, puis déposé à sa place.
DMG="$STAGE/AS-ROMS-$VERSION.dmg"
hdiutil create -quiet -volname "$NAME $VERSION" -srcfolder "$STAGE/disque" -fs HFS+ -format UDZO -ov "$DMG"

echo "== Vérification du .dmg"
hdiutil verify -quiet "$DMG"
MOUNT="$STAGE/monte"
mkdir "$MOUNT"
hdiutil attach -quiet -nobrowse -readonly -mountpoint "$MOUNT" "$DMG"
{
    ls -1 "$MOUNT"
    codesign --verify --deep --strict "$MOUNT/$NAME.app" && echo "Signature dans le .dmg : valide"
    python3 Diffusion/controle-confidentialite.py "$MOUNT"
} || { hdiutil detach -quiet "$MOUNT"; exit 1; }
hdiutil detach -quiet "$MOUNT"
cp "$DMG" "$FINAL"
cmp "$DMG" "$FINAL"
DMG="$FINAL"

echo "== Terminé"
echo "$DMG ($(du -h "$DMG" | cut -f1 | tr -d ' ')), version $VERSION"
shasum -a 256 "$DMG" | cut -d' ' -f1
