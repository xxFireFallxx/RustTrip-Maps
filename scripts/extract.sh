#!/usr/bin/env bash
# Extrait OSM d'une carte dans data/<id>.osm.pbf (commun à region.sh et details.sh).
# Usage : scripts/extract.sh <id> "<url> [contours .poly…] [bbox=…]"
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
  # Pays introuvable pour une région précédente : inutile de réessayer pendant
  # plusieurs minutes pour chacune des suivantes.
  if [ -f "$src.echec" ]; then echo "Extrait du pays indisponible : $1" >&2; exit 1; fi
  if [ ! -f "$src" ]; then
    fetch "$src.part" "$1" || { touch "$src.echec"; exit 1; }
    mv "$src.part" "$src"
  fi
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
