# RustTrip-maps

Packs de cartes hors ligne pour l'appli RustTrip (dépôt privé).

- `regions.txt` : liste des cartes proposées (une ligne par région).
- `.github/workflows/build-maps.yml` : génère les cartes avec Planetiler à partir
  des extraits OpenStreetMap et les publie dans une *release* avec `catalog.json`.
  Se lance seul dans deux cas seulement : la mise à jour OSM du 1er de chaque mois (toutes
  les cartes) et l'ajout d'un pays ou d'une région dans `regions.txt` (cette carte-là).
  **Tout le reste demande un accord** (les minutes GitHub Actions sont comptées) : onglet
  **Actions → Générer les cartes → Run workflow**, ou « [toutes] » dans le message de commit.
  Une génération trop longue (plus de 200 min) publie ce qui est prêt puis se relance
  d'elle-même pour le reste.
- Extraits OSM : openstreetmap.fr (Geofabrik refuse les machines de GitHub) ; les grands pays
  sont découpés en régions dans l'extrait du pays avec les contours `.poly` (France : openstreetmap.fr
  fournit déjà un extrait par ancienne région).
- `bin/rusttrip-tool` : outil du dépôt RustTrip qui prépare les données
  d'itinéraire (`.rtg`, un seul fichier pour voiture, à pied et vélo) à partir des
  mêmes extraits OSM (voir `bin/VERSION`).
- Relief, courbes de niveau et couverture du sol ne dépendent pas d'OSM : repris de la
  version précédente tant que l'emprise de la carte (`.cells`) et leur version de calcul
  (`rasters` dans `bin/VERSION`) ne changent pas. « [toutes] [relief] » dans le message de
  commit les fait recalculer.
- Lignes de transport en commun (`<id>-transit.pmtiles`) : trains, métros, trams, ferries et bus
  d'OSM, avec leur numéro et leur couleur, et leur réseau (`<id>.rtt` : arrêts et parcours)
  pour les itinéraires en transports ; pas de fichier si la région n'en a pas.
- Randonnées (`<id>.rth`) : itinéraires balisés et sentiers nommés d'OSM, avec longueur, dénivelé
  (relief Copernicus), durée et difficulté.
- Débuts d'articles Wikipédia (`rusttrip-tool wiki`) ajoutés aux détails des lieux (`.rtd`) et aux
  randonnées, d'après le jeu de données de Wikimedia sur Hugging Face (textes CC BY-SA 4.0) ; source
  injoignable : ceux de la version précédente.
- Mises à jour légères : correctifs (`.zpatch`) de la carte de base, des itinéraires et de
  l'index de recherche depuis la version précédente, appliqués par l'appli.
- `catalog.json` contient le contour simplifié de chaque région (`outline`, d'après les
  `.poly`), avec lequel l'appli choisit la carte d'un lieu.

L'appli lit la dernière release avec un jeton GitHub en lecture seule
(*Contents: Read-only*, limité à ce dépôt).

Données © contributeurs OpenStreetMap, licence ODbL.
