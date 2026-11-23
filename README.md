# RustTrip-maps

Packs de cartes hors ligne pour l'appli RustTrip (dépôt privé).

- `regions.txt` : liste des cartes proposées (une ligne par région).
- `.github/workflows/build-maps.yml` : génère les cartes avec Planetiler à partir
  des extraits OpenStreetMap et les publie dans une *release* avec `catalog.json`.
  Se lance automatiquement à chaque modification de `regions.txt`, ou manuellement :
  onglet **Actions → Générer les cartes → Run workflow**.
  Rafraîchissement automatique le 1er de chaque mois.

L'appli lit la dernière release avec un jeton GitHub en lecture seule
(*Contents: Read-only*, limité à ce dépôt).

Données © contributeurs OpenStreetMap, licence ODbL.
