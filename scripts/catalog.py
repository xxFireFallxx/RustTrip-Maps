#!/usr/bin/env python3
"""Construit catalog.json à partir des fichiers .pmtiles générés.

Usage : catalog.py <regions.txt> <dossier_pmtiles> <date AAAA-MM-JJ> > catalog.json
"""
import json
import os
import struct
import sys


def read_regions(path):
    for line in open(path, encoding="utf-8"):
        line = line.strip()
        if not line or line.startswith("#"):
            continue
        parts = [p.strip() for p in line.split("|")]
        if len(parts) != 4:
            sys.exit(f"Ligne invalide dans {path} : {line}")
        yield dict(zip(("id", "name", "group", "url"), parts))


def pmtiles_bounds(path):
    with open(path, "rb") as f:
        h = f.read(127)
    if h[:7] != b"PMTiles" or h[7] != 3:
        sys.exit(f"{path} n'est pas un PMTiles v3")
    w, s, e, n = (v / 1e7 for v in struct.unpack_from("<4i", h, 102))
    return [round(w, 5), round(s, 5), round(e, 5), round(n, 5)]


def asset(folder, name, magic):
    """Fichier annexe (itinéraires, recherche) : nom, taille et version de format."""
    path = os.path.join(folder, name)
    if not os.path.exists(path):
        return None
    with open(path, "rb") as fh:
        head = fh.read(8)
    if head[:4] != magic:
        return None
    return {"file": name, "size": os.path.getsize(path), "format": struct.unpack_from("<I", head, 4)[0]}


def main():
    regions_file, folder, date = sys.argv[1:4]
    packs = []
    for r in read_regions(regions_file):
        f = os.path.join(folder, r["id"] + ".pmtiles")
        if not os.path.exists(f):
            print(f"Absent, ignoré : {f}", file=sys.stderr)
            continue
        routing = asset(folder, r["id"] + ".rtg", b"RTRG")
        routing_foot = asset(folder, r["id"] + "-foot.rtg", b"RTRG")
        search = asset(folder, r["id"] + ".rts", b"RTSI")
        relief = asset(folder, r["id"] + "-relief.pmtiles", b"PMTi")
        contours = asset(folder, r["id"] + "-contours.pmtiles", b"PMTi")
        date_file = os.path.join(folder, r["id"] + ".date")
        pack_date = open(date_file).read().strip() if os.path.exists(date_file) else date
        packs.append({
            "id": r["id"],
            "name": r["name"],
            "group": r["group"],
            "file": r["id"] + ".pmtiles",
            "size": os.path.getsize(f),
            "date": pack_date,
            "bounds": pmtiles_bounds(f),
            "routing": routing,
            "routing_foot": routing_foot,
            "search": search,
            "relief": relief,
            "contours": contours,
        })
    json.dump({"format": 1, "generated": date, "packs": packs}, sys.stdout, ensure_ascii=False, indent=2)


if __name__ == "__main__":
    main()
