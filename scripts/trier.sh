#!/usr/bin/env bash
# Mise à jour du mois : quelles cartes du lot refaire ? Celles que l'outil sait mieux faire, celles
# de près de trois mois, et celles dont assez de routes et de lieux ont changé (3 %, voir
# tool/src/maps/changes.rs). Les autres sont gardées telles quelles : rien à recalculer ici, rien à
# retélécharger pour ceux qui les ont.
# Usage : scripts/trier.sh <liste> <fichier des cartes à refaire>
# Les extraits des cartes à refaire restent dans data/ pour la suite. Dans le doute (extrait ou
# échantillon indisponible), la carte est refaite.
set -euo pipefail
liste=$1; sortie=$2
mkdir -p data out data/avant
: > "$sortie"
if ! scripts/precedente.sh data/avant catalog.json; then
  echo "Aucune version précédente : tout est à faire"
  grep -v '^\s*#' "$liste" | grep -v '^\s*$' | cut -d'|' -f1 | xargs -n1 > "$sortie"
  exit 0
fi
scripts/precedente.sh data/avant '*.ech' || true
while read -r id quoi raison; do
  if [ "$quoi" = refaire ]; then
    echo "$id : à refaire, $raison"
    echo "$id" >> "$sortie"
    continue
  fi
  url=$(grep -v '^\s*#' "$liste" | awk -F'|' -v id="$id" '{k = $1; gsub(/ /, "", k)} k == id {print $4}')
  if [ -f "data/avant/$id.ech" ] && scripts/extract.sh "$id" "$url" < /dev/null \
    && bin/rusttrip-tool sample "data/$id.osm.pbf" "out/$id.ech" 2> /dev/null \
    && change=$(bin/rusttrip-tool changed "data/avant/$id.ech" "out/$id.ech"); then
    if [ "${change%% *}" = non ]; then
      echo "$id : gardée, ${change#* } % de changement"
      rm -f "data/$id.osm.pbf" "out/$id.ech"
      continue
    fi
    echo "$id : à refaire, ${change#* } % de changement"
  else
    echo "$id : à refaire, comparaison impossible"
    rm -f "data/$id.osm.pbf" "out/$id.ech"
  fi
  echo "$id" >> "$sortie"
done < <(bin/rusttrip-tool to-build "$liste" data/avant/catalog.json bin/VERSION "$(date -u +%Y-%m-%d)")
rm -rf data/avant data/pays-*
