# RustTrip-maps

Packs de cartes hors ligne pour l'appli RustTrip (dépôt privé).

- `regions.txt` : liste des cartes proposées (une ligne par région).
- `.github/workflows/build-maps.yml` : génère les cartes avec Planetiler à partir
  des extraits OpenStreetMap et les publie dans une *release* avec `catalog.json`.
  Se lance automatiquement à chaque modification de `regions.txt`, ou manuellement :
  onglet **Actions → Générer les cartes → Run workflow**.
  Rafraîchissement automatique le 1er de chaque mois. Une génération trop longue
  (plus de 200 min) publie ce qui est prêt puis se relance d'elle-même pour le reste.
- Extraits OSM : openstreetmap.fr (Geofabrik refuse les machines de GitHub) ; les grands pays
  sont découpés en régions dans l'extrait du pays avec les contours `.poly`.
- `bin/rusttrip-tool` : outil du dépôt RustTrip qui prépare les données
  d'itinéraire (`.rtg`) à partir des mêmes extraits OSM (voir `bin/VERSION`).

L'appli lit la dernière release avec un jeton GitHub en lecture seule
(*Contents: Read-only*, limité à ce dépôt).

Données © contributeurs OpenStreetMap, licence ODbL.
