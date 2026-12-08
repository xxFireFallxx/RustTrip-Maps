#!/usr/bin/env bash
# Génère une carte complète (fond, relief, couverture du sol, itinéraires, recherche, détails) dans out/.
# Usage : scripts/region.sh <id> "<url> [contours .poly…] [bbox=…]"
# S'arrête à la première erreur : la génération continue alors avec les autres
# cartes et reprend la version précédente de celle-ci.
set -euo pipefail
id=$1
url=$2

scripts/extract.sh "$id" "$url"
# Réglages par défaut de Planetiler : adaptés aux extraits par pays.
# (--nodemap-type=array est réservé à la planète entière et remplit le disque.)
java -Xmx5g -jar planetiler.jar \
  --osm-path="data/$id.osm.pbf" \
  --output="out/$id.pmtiles" \
  --download --force --maxzoom=14
day=$(date -u +%Y-%m-%d)
# Données d'itinéraire (moteur Rust RustTrip).
bin/rusttrip-tool build "data/$id.osm.pbf" "out/$id.rtg" "$day"
# Altitude (Copernicus GLO-30) sur les cases de 1° couvertes par le réseau routier.
bin/rusttrip-tool cells "out/$id.rtg" > "data/$id.cells"
bin/rusttrip-tool dem-fetch "data/$id.cells" "data/dem-$id"
bin/rusttrip-tool relief "data/dem-$id" "out/$id-relief.pmtiles"
bin/rusttrip-tool contours "data/dem-$id" "out/$id-contours.pmtiles"
# Couverture du sol (ESA WorldCover) : un échec n'empêche pas la carte (sans végétation).
bin/rusttrip-tool landcover "data/$id.cells" "out/$id-landcover.pmtiles" \
  || { echo "::warning::$id : couverture du sol non produite"; rm -f "out/$id-landcover.pmtiles"; }
# Itinéraires à pied / randonnée, avec temps selon la pente.
bin/rusttrip-tool build "data/$id.osm.pbf" "out/$id-foot.rtg" "$day" --profile foot --dem "data/dem-$id"
# Itinéraires à vélo (route et VTT), avec temps selon la pente.
bin/rusttrip-tool build "data/$id.osm.pbf" "out/$id-bike.rtg" "$day" --profile bike --dem "data/dem-$id"
# Voiture : reconstruit avec l'altitude (dénivelé, ralentissement dans les fortes pentes).
bin/rusttrip-tool build "data/$id.osm.pbf" "out/$id.rtg" "$day" --dem "data/dem-$id"
rm -rf "data/dem-$id"
# Index de recherche (lieux, rues, adresses).
bin/rusttrip-tool search-build "data/$id.osm.pbf" "out/$id.rts"
# Détails des lieux (horaires, téléphone, site web…), élément optionnel dans l'appli.
bin/rusttrip-tool details-build "data/$id.osm.pbf" "out/$id.rtd"
# Horodatage de génération : permet à l'appli de détecter les mises à jour.
date -u +"%Y-%m-%d %H:%M" > "out/$id.date"
rm -f "data/$id.osm.pbf"
