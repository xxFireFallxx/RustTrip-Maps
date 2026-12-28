#!/usr/bin/env bash
# Génère une carte complète (fond, relief, couverture du sol, itinéraires, recherche, détails,
# transports en commun) dans out/.
# Usage : scripts/region.sh <id> "<url> [contours .poly…] [bbox=…]"
# S'arrête à la première erreur : la génération continue alors avec les autres
# cartes et reprend la version précédente de celle-ci.
set -euo pipefail
id=$1
url=$2

scripts/extract.sh "$id" "$url"
# Réglages par défaut de Planetiler : adaptés aux extraits par pays.
# (--nodemap-type=array est réservé à la planète entière et remplit le disque.)
# Numéros de maison (couche « housenumber ») : pas affichés par l'appli, qui trouve
# les adresses avec son propre index de recherche ; lourds au zoom 14.
java -Xmx5g -jar planetiler.jar \
  --osm-path="data/$id.osm.pbf" \
  --output="out/$id.pmtiles" \
  --download --force --maxzoom=14 --exclude-layers=housenumber
day=$(date -u +%Y-%m-%d)
# Itinéraires (moteur Rust RustTrip) : voiture, à pied et vélo dans un seul fichier,
# d'abord sans l'altitude pour connaître l'emprise.
bin/rusttrip-tool build "data/$id.osm.pbf" "out/$id.rtg" "$day"
# Altitude (Copernicus GLO-30) sur les cases de 1° couvertes par les routes et sentiers.
bin/rusttrip-tool cells "out/$id.rtg" > "data/$id.cells"
bin/rusttrip-tool dem-fetch "data/$id.cells" "data/dem-$id"
# Relief, courbes de niveau et couverture du sol ne dépendent pas d'OpenStreetMap : repris
# de la version précédente si elle couvre déjà toute l'emprise (même version de leur calcul).
{ grep -o 'rasters : [0-9]*' bin/VERSION || echo 'rasters : 0'; cat "data/$id.cells"; } > "out/$id.cells"
reused=""
if [ -z "${RASTERS_REFRESH:-}" ] && gh release download --pattern "$id.cells" --dir "data/prev-$id" 2>/dev/null \
  && [ "$(head -1 "data/prev-$id/$id.cells")" = "$(head -1 "out/$id.cells")" ] \
  && [ -z "$(comm -13 <(tail -n +2 "data/prev-$id/$id.cells" | sort) <(tail -n +2 "out/$id.cells" | sort))" ]; then
  gh release download --pattern "$id-relief.pmtiles" --pattern "$id-contours.pmtiles" \
    --pattern "$id-landcover.pmtiles" --dir "data/prev-$id" 2>/dev/null || true
  for f in relief contours landcover; do
    if [ -f "data/prev-$id/$id-$f.pmtiles" ]; then
      mv "data/prev-$id/$id-$f.pmtiles" out/
      reused="$reused $f"
    fi
  done
  # Cases en trop dans l'ancienne version (ports au bout des ferries) : ses fichiers en gardent la liste.
  [ -z "$reused" ] || cp "data/prev-$id/$id.cells" "out/$id.cells"
  echo "Emprise déjà couverte : repris de la version précédente :${reused:- rien}"
fi
rm -rf "data/prev-$id"
case "$reused" in *relief*) ;; *) bin/rusttrip-tool relief "data/dem-$id" "out/$id-relief.pmtiles" ;; esac
case "$reused" in *contours*) ;; *) bin/rusttrip-tool contours "data/dem-$id" "out/$id-contours.pmtiles" ;; esac
# Couverture du sol (ESA WorldCover) : un échec n'empêche pas la carte (sans végétation).
case "$reused" in *landcover*) ;; *)
  bin/rusttrip-tool landcover "data/$id.cells" "out/$id-landcover.pmtiles" \
    || { echo "::warning::$id : couverture du sol non produite"; rm -f "out/$id-landcover.pmtiles"; } ;;
esac
# Itinéraires refaits avec l'altitude : temps selon la pente (marche, vélo, fortes pentes
# en voiture) et dénivelé.
bin/rusttrip-tool build "data/$id.osm.pbf" "out/$id.rtg" "$day" --dem "data/dem-$id"
# Randonnées balisées et sentiers nommés : longueur, dénivelé, durée, difficulté ; un échec
# n'empêche pas la carte.
bin/rusttrip-tool hikes-build "data/$id.osm.pbf" "out/$id.rth" --dem "data/dem-$id" \
  || { echo "::warning::$id : randonnées non produites"; rm -f "out/$id.rth"; }
rm -rf "data/dem-$id"
# Index de recherche (lieux, rues, adresses).
bin/rusttrip-tool search-build "data/$id.osm.pbf" "out/$id.rts"
# Détails des lieux (horaires, téléphone, site web…), élément optionnel dans l'appli.
bin/rusttrip-tool details-build "data/$id.osm.pbf" "out/$id.rtd"
# Transports en commun (trains, métros, trams, ferries, bus) : lignes à dessiner et réseau
# pour les itinéraires, en quelques secondes ; un échec n'empêche pas la carte.
bin/rusttrip-tool transit "data/$id.osm.pbf" "out/$id-transit.pmtiles" "out/$id.rtt" \
  || { echo "::warning::$id : transports en commun non produits"; rm -f "out/$id-transit.pmtiles" "out/$id.rtt"; }
# Horodatage de génération : permet à l'appli de détecter les mises à jour.
date -u +"%Y-%m-%d %H:%M" > "out/$id.date"
rm -f "data/$id.osm.pbf"
