# RustTrip-maps

Packs de cartes hors ligne pour l'appli RustTrip.

- `regions.txt` : cartes toujours générées (lot « base »), une ligne par carte.
- `lots/*.txt` : le reste de l'Europe (117 cartes, 14 lots), l'outre-mer et le Vanuatu, l'Indonésie, le
  Japon, la Chine, la Corée du Sud, la Thaïlande et le Vietnam (47 cartes, 5 lots). Au plus 2,8 Go
  d'extraits par lot, et 20 lots en tout (tâches que GitHub mène de front). Un lot = une
  tâche GitHub en parallèle = une version publiée (`cartes-<lot>-<date>-<n>`) : une machine n'a ni la
  place ni le temps de tout faire, et une version ne dépasse pas 1 000 fichiers.
  **Ignorés tant que le dépôt est privé** (minutes comptées) ; une de leurs cartes, ou un lot
  entier, peut quand même être demandé par son nom dans « Run workflow ». Pour avoir un pays
  chaque mois dans un dépôt privé : déplacer sa ligne dans `regions.txt`. Pour tout avoir en payant
  les minutes (environ 2 $ par mois, 12 $ la première fois) : variable de dépôt `TOUS_LES_LOTS` = `oui`.
- `.github/workflows/build-maps.yml` : génère les cartes avec Planetiler à partir
  des extraits OpenStreetMap et les publie dans des *releases* avec `catalog.json`.
  Se lance seul dans deux cas seulement : la mise à jour OSM du 1er de chaque mois et l'ajout d'un
  pays ou d'une région dans une liste (cette carte-là).
  **Tout le reste demande un accord** : onglet **Actions → Générer les cartes → Run workflow**, ou
  « [toutes] » dans le message de commit. Une génération trop longue (plus de 200 min) publie ce qui
  est prêt puis se relance d'elle-même pour le reste.
- Branche `catalogue` : `catalogue.json`, liste des cartes de tous les lots avec l'adresse de leurs
  fichiers, refaite à chaque publication (`scripts/catalogue.sh`) et lue par l'appli depuis la 0.60.
  Les applis d'avant lisent la « dernière » version, celle du lot de base.
- Rendre le dépôt public ne lance rien : l'Europe se fait à la mise à jour suivante (le 1er), ou
  aussitôt avec « Run workflow ».

## Mise à jour du mois : seulement ce qui a changé

`scripts/trier.sh` décide, carte par carte, avant tout calcul. Une carte est refaite si :

- 3 % de ses routes et de ses lieux ont changé depuis sa fabrication, d'après un échantillon publié
  avec elle (`<id>.ech`, comparé en quelques secondes) ; mesuré en décembre 2026 sur quinze régions :
  0,2 à 2,5 % en un mois, 2 à 16 % en trois mois ;
- ou elle a près de trois mois ;
- ou la première ligne de `bin/VERSION` a changé (format, ou « Fabrication », à augmenter quand les
  cartes gagnent à être refaites).

Les autres sont reprises telles quelles, avec leur date : l'appli ne propose pas de les retélécharger.
Un lot où rien n'a changé ne publie rien. « Run workflow » et « [toutes] » refont tout ce qu'on demande.

`scripts/region.sh` mène trois chantiers de front quand la machine a 14 Go de mémoire (dépôt public) :
fond de carte ; itinéraires, altitudes et relief ; recherche et lieux.

## Sources d'une carte

Dernière colonne des listes (lue par `rusttrip-tool sources`, tests dans le dépôt RustTrip) :

- `fr:europe/italy/toscana` : extrait d'openstreetmap.fr (adresse complète acceptée aussi) ;
  plusieurs extraits de provinces voisines sont réunis en une carte ;
- `mv:SI`, `mv:DE-BY` : extrait de Movisda (code du pays ou de la région), pour ce qu'openstreetmap.fr
  n'a pas. Coupé net à la frontière, avec un point commun de chaque côté : les itinéraires passent.
  Ne pas en réunir deux voisins, un chemin coupé y perdrait une moitié : pour une partie d'un pays,
  l'extrait du pays et les contours de ses provinces (`mv:TH mv.poly:TH-83 …`) ;
- un extrait suivi de contours (`fr.poly:…`, `mv.poly:…`) ou d'un `bbox=lonmin,latmin,lonmax,latmax` :
  découpé dans l'extrait.

Geofabrik refuse les machines de GitHub ; la mise à jour du mois vérifie que les deux autres répondent.
Secours possible : toute l'Europe chaque jour (36 Go) sur
`ftp5.gwdg.de/pub/misc/openstreetmap/download.geofabrik.de/`.

## Fichiers et calculs

- `bin/rusttrip-tool` : outil du dépôt RustTrip qui prépare les données
  d'itinéraire (`.rtg`, un seul fichier pour voiture, à pied et vélo) à partir des
  mêmes extraits OSM (voir `bin/VERSION`).
- Relief, courbes de niveau et couverture du sol ne dépendent pas d'OSM : repris de la
  version précédente tant que l'emprise de la carte (`.cells`) et leur version de calcul
  (`rasters` dans `bin/VERSION`) ne changent pas. « [toutes] [relief] » dans le message de
  commit les fait recalculer.
- Noms en chinois, japonais, coréen ou thaï : dans les deux écritures, « Renmin Lu (人民路) », d'après
  OSM ou transcrits par l'outil (`core/src/asian.rs`) ; les kanjis japonais sans nom latin restent seuls.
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

L'appli lit les cartes avec un jeton GitHub en lecture seule (*Contents: Read-only*, limité à ce
dépôt), ou sans jeton si le dépôt est public.

## GitHub refuse la publication

`scripts/publier.sh` prépare la version en brouillon, envoie les fichiers, recommence ceux qui manquent (pendant quelques
minutes), puis la publie. Si GitHub refuse toujours, la tâche échoue, mais les cartes sont gardées 14 jours dans ses fichiers
(« cartes-<lot> »), et rien n'est à recalculer. À la main, avec `gh` connecté, depuis ce dépôt :

    gh run download <numéro de la tâche> --name cartes-<lot> --dir out
    scripts/publier.sh <lot> cartes-<lot>-<date>-<numéro> "Cartes du <date> : <lot>" false out
    scripts/catalogue.sh <lot> cartes-<lot>-<date>-<numéro> out/catalog.json

## Données et licences

- Cartes, itinéraires, recherche : © contributeurs OpenStreetMap, licence ODbL 1.0
  (https://www.openstreetmap.org/copyright). Les fichiers publiés ici sont sous la même licence.
- Schéma des tuiles : © OpenMapTiles (CC BY 4.0) ; tuiles générées avec Planetiler (Apache 2.0).
- Relief : Copernicus DEM GLO-30 © DLR e.V. 2010-2014 et © Airbus Defence and Space GmbH 2014-2018,
  fourni dans le cadre du programme Copernicus par l'Union européenne et l'ESA.
- Couverture du sol : © ESA WorldCover 2021, données Copernicus Sentinel modifiées (CC BY 4.0).
- Débuts d'articles : Wikipédia, CC BY-SA 4.0.
