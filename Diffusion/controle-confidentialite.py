#!/usr/bin/env python3
"""Contrôle de confidentialité avant diffusion.

Cherche dans un dossier (application construite, contenu du .dmg, copie des sources à publier)
ce qui identifierait la personne qui construit : nom du compte du Mac, nom et adresse de l'auteur
Git, chemins de dossiers personnels. Ce script ne contient aucune de ces informations : il les lit
sur le Mac au moment du contrôle, et n'affiche jamais les termes trouvés, seulement leur nature.

Les termes viennent : du compte du Mac, de l'auteur Git réglé sur le Mac, des auteurs de l'historique
d'un dépôt privé (option --historique), et d'un fichier local facultatif, hors de tout dépôt :
~/.config/gestionnaire-roms/termes-prives.txt (un terme par ligne). Le nom de publication et les
adresses masquées de GitHub, publics par nature, ne sont pas recherchés.

Usage : controle-confidentialite.py [--historique <dépôt privé>] <dossier> [<dossier>...]
Code de retour : 0 si rien n'est trouvé, 1 sinon.
"""
import os
import re
import subprocess
import sys


# Nom sous lequel le projet est publié, et adresses masquées de GitHub : ils sont publics par nature.
PUBLIC_NAMES = {"adaptedsoft"}
MASKED_MAIL = "@users.noreply.github.com"
EXTRA_TERMS = os.path.expanduser("~/.config/gestionnaire-roms/termes-prives.txt")


def run(*command):
    try:
        return subprocess.run(command, capture_output=True, text=True).stdout.strip()
    except OSError:
        return ""


def terms(histories):
    found = {}

    def add(label, term):
        term = term.strip()
        if len(term) < 3 or term.lower() in PUBLIC_NAMES or MASKED_MAIL in term.lower():
            return
        found.setdefault(term.lower(), label)

    def add_person(label, name, mail):
        for part in name.split():
            if len(part) >= 4:
                add(f"nom ({label})", part)
        if mail and MASKED_MAIL not in mail.lower():
            add(f"adresse ({label})", mail)
            add(f"début d'adresse ({label})", mail.split("@")[0])

    add("nom du compte du Mac", os.environ.get("USER", ""))
    add_person("compte du Mac", run("id", "-F"), "")
    add_person("auteur Git du Mac", run("git", "config", "--global", "user.name"), run("git", "config", "--global", "user.email"))
    # Auteurs de l'historique d'un dépôt privé : ce sont eux qui ne doivent pas sortir.
    for history in histories:
        for line in set(run("git", "-C", history, "log", "--all", "--format=%an|%ae%n%cn|%ce").splitlines()):
            name, _, mail = line.partition("|")
            add_person("historique privé", name, mail)
    # Termes supplémentaires, un par ligne, dans un fichier local jamais suivi par Git.
    if os.path.exists(EXTRA_TERMS):
        for line in open(EXTRA_TERMS, encoding="utf-8").read().splitlines():
            add("terme privé du Mac", line)
    return [(label, term) for term, label in found.items()]


# Écrit en deux morceaux pour que ce fichier ne se signale pas lui-même.
HOME = re.compile(rb"/" + rb"Users/(?!Shared/|exemple/)[^/\x00\s\"']{1,40}/")


def scan(root, wanted):
    total = 0
    for folder, _, files in os.walk(root):
        for name in files:
            path = os.path.join(folder, name)
            if os.path.islink(path):
                continue
            try:
                data = open(path, "rb").read()
            except OSError:
                continue
            lowered = data.lower()
            shown = os.path.relpath(path, root)
            for label, term in wanted:
                needle = term.lower()
                count = lowered.count(needle.encode("utf-8")) + lowered.count(needle.encode("utf-16-le"))
                if count:
                    total += count
                    print(f"  {count:5d}  {label:28s} {shown}")
            homes = len(HOME.findall(data))
            if homes:
                total += homes
                print(f"  {homes:5d}  {'chemin de dossier personnel':28s} {shown}")
    return total


def main():
    arguments = sys.argv[1:]
    histories = []
    while "--historique" in arguments:
        index = arguments.index("--historique")
        histories.append(arguments[index + 1])
        del arguments[index:index + 2]
    if not arguments:
        print(__doc__)
        return 2
    wanted = terms(histories)
    if not wanted:
        print("Aucun terme à chercher : compte et auteur introuvables.")
        return 2
    print(f"Termes recherchés : {len(wanted)} (jamais affichés), plus les chemins de dossiers personnels")
    total = 0
    for root in arguments:
        print(f"Contrôle de : {os.path.basename(os.path.normpath(root))}")
        total += scan(root, wanted)
    print(f"Total : {total} occurrence(s)")
    return 1 if total else 0


if __name__ == "__main__":
    sys.exit(main())
