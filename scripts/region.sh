#!/usr/bin/env bash
# Génère une carte complète (fond, relief, itinéraires, recherche) dans out/.
# Usage : scripts/region.sh <id> "<url> [contours .poly…] [bbox=…]"
# S'arrête à la première erreur : la génération continue alors avec les autres
# cartes et reprend la version précédente de celle-ci.
set -euo pipefail
id=$1
url=$2

# Téléchargement avec reprises : les serveurs d'extraits renvoient parfois une
# erreur passagère (502), qui ne doit pas faire échouer des heures de génération.
fetch() { curl -fsSL --retry 6 --retry-all-errors --retry-delay 30 -o "$1" "$2"; }

# Une URL : l'extrait de la carte. Région d'un grand pays : l'extrait du pays
# (téléchargé une fois pour toutes ses régions), puis les contours .poly de
# ses provinces, réunis et découpés dans le pays (même version des données
# partout, chemins frontaliers entiers pour passer d'une région à l'autre).
set -- $url
if [ "$#" -eq 1 ]; then
  fetch "data/$id.osm.pbf" "$1"
else
  src="data/pays-$(basename "$1")"
  if [ ! -f "$src" ]; then fetch "$src.part" "$1" && mv "$src.part" "$src"; fi
  shift
  k=0; clip=""
  # « bbox=… » : ne garder que la partie des contours dans ce rectangle
  # (îles lointaines d'une province, ex. l'île de Pâques avec Valparaíso).
  for u in "$@"; do
    case "$u" in
      bbox=*) clip="$u" ;;
      *) fetch "data/$id-$k.poly" "$u"; k=$((k + 1)) ;;
    esac
  done
  bin/rusttrip-tool poly-merge "data/$id.poly" data/$id-*.poly $clip
  osmium extract -p "data/$id.poly" -s complete_ways --overwrite -o "data/$id.osm.pbf" "$src"
  rm -f data/$id-*.poly "data/$id.poly"
fi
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
# Itinéraires à pied / randonnée, avec temps selon la pente.
bin/rusttrip-tool build "data/$id.osm.pbf" "out/$id-foot.rtg" "$day" --profile foot --dem "data/dem-$id"
# Itinéraires à vélo (route et VTT), avec temps selon la pente.
bin/rusttrip-tool build "data/$id.osm.pbf" "out/$id-bike.rtg" "$day" --profile bike --dem "data/dem-$id"
# Voiture : reconstruit avec l'altitude (dénivelé, ralentissement dans les fortes pentes).
bin/rusttrip-tool build "data/$id.osm.pbf" "out/$id.rtg" "$day" --dem "data/dem-$id"
rm -rf "data/dem-$id"
# Index de recherche (lieux, rues, adresses).
bin/rusttrip-tool search-build "data/$id.osm.pbf" "out/$id.rts"
# Horodatage de génération : permet à l'appli de détecter les mises à jour.
date -u +"%Y-%m-%d %H:%M" > "out/$id.date"
rm -f "data/$id.osm.pbf"
