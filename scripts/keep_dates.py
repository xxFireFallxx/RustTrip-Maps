#!/usr/bin/env python3
"""Génération partielle : les cartes reprises de la version précédente gardent
leur date de génération d'origine. Usage : keep_dates.py <catalog.json précédent> <dossier>"""
import json
import os
import sys

prev, folder = sys.argv[1:3]
for p in json.load(open(prev, encoding="utf-8"))["packs"]:
    f = os.path.join(folder, p["id"] + ".date")
    if not os.path.exists(f):
        with open(f, "w") as out:
            out.write(p["date"])
