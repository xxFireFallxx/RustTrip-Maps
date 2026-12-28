#!/usr/bin/env bash
# Extrait OSM d'une carte dans data/<id>.osm.pbf (commun à region.sh et details.sh).
# Usage : scripts/extract.sh <id> "<sources>"   (écriture des sources : README)
set -euo pipefail
id=$1

# Téléchargement avec reprises : les serveurs d'extraits renvoient parfois une
# erreur passagère (502), qui ne doit pas faire échouer des heures de génération.
fetch() { curl -fsSL --retry 6 --retry-all-errors --retry-delay 30 -o "$1" "$2"; }

list=$(bin/rusttrip-tool sources "$2")
mapfile -t pbfs < <(sed -n 's/^pbf //p' <<< "$list")
mapfile -t polys < <(sed -n 's/^poly //p' <<< "$list")
clip=$(sed -n 's/^clip //p' <<< "$list")

if [ "${#polys[@]}" -gt 0 ]; then
  # Région d'un grand pays : l'extrait du pays (téléchargé une fois pour toutes ses régions),
  # puis les contours .poly de ses provinces, réunis et découpés dans le pays (même version des
  # données partout, chemins frontaliers entiers pour passer d'une région à l'autre).
  src="data/pays-$(basename "${pbfs[0]}")"
  # Pays introuvable pour une région précédente : inutile de réessayer pendant
  # plusieurs minutes pour chacune des suivantes.
  if [ -f "$src.echec" ]; then echo "Extrait du pays indisponible : ${pbfs[0]}" >&2; exit 1; fi
  if [ ! -f "$src" ]; then
    fetch "$src.part" "${pbfs[0]}" || { touch "$src.echec"; exit 1; }
    mv "$src.part" "$src"
  fi
  k=0
  for u in "${polys[@]}"; do fetch "data/$id-$k.poly" "$u"; k=$((k + 1)); done
  # « bbox=… » : ne garder que la partie des contours dans ce rectangle
  # (îles lointaines d'une province, ex. l'île de Pâques avec Valparaíso).
  bin/rusttrip-tool poly-merge "data/$id.poly" data/$id-*.poly $clip
  osmium extract -p "data/$id.poly" -s complete_ways --overwrite -o "data/$id.osm.pbf" "$src"
  rm -f data/$id-*.poly "data/$id.poly"
elif [ "${#pbfs[@]}" -eq 1 ]; then
  fetch "data/$id.osm.pbf" "${pbfs[0]}"
else
  # Provinces voisines, chacune avec son extrait : réunies. Un chemin qui passe de l'une à
  # l'autre est dans les deux ; si elles ne sont pas du même jour, sa version la plus récente
  # est gardée (« time-filter »).
  k=0
  for u in "${pbfs[@]}"; do fetch "data/$id-part$k.osm.pbf" "$u"; k=$((k + 1)); done
  osmium merge --no-progress --overwrite -o "data/$id-tout.osm.pbf" data/$id-part*.osm.pbf
  rm -f data/$id-part*.osm.pbf
  osmium time-filter --no-progress --overwrite -o "data/$id.osm.pbf" "data/$id-tout.osm.pbf"
  rm -f "data/$id-tout.osm.pbf"
fi
