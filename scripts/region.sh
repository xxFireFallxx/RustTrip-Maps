#!/usr/bin/env bash
# Génère une carte complète (fond, relief, couverture du sol, itinéraires, recherche, détails,
# transports en commun) dans out/.
# Usage : scripts/region.sh <id> "<sources>"   (écriture des sources : README)
# S'arrête à la première erreur : la génération continue alors avec les autres
# cartes et reprend la version précédente de celle-ci.
#
# Trois chantiers avancent en même temps quand la machine a assez de mémoire (celles de GitHub pour
# un dépôt public : 4 cœurs, 16 Go) : le fond de carte ; les itinéraires et tout ce qui demande
# l'altitude ; la recherche et les lieux.
set -euo pipefail
id=$1
url=$2

# Déjà là quand le tri du mois vient de le télécharger (scripts/trier.sh).
[ -f "data/$id.osm.pbf" ] || scripts/extract.sh "$id" "$url"
day=$(date -u +%Y-%m-%d)

fond() {
  # Réglages par défaut de Planetiler : adaptés aux extraits par pays.
  # (--nodemap-type=array est réservé à la planète entière et remplit le disque.)
  # Numéros de maison (couche « housenumber ») : pas affichés par l'appli, qui trouve
  # les adresses avec son propre index de recherche ; lourds au zoom 14.
  # Natural Earth reste décompressé d'une carte à l'autre. (Essayé et écarté : bâtiments non
  # réunis au zoom 13, un quart de temps en moins, mais des quartiers entiers disparaissaient.)
  local opts=(--maxzoom=14 --exclude-layers=housenumber --keep_unzipped=true)
  # Kanjis : transcrits comme du chinois, ils donneraient une fausse lecture (« dōng jīng » pour Tokyo).
  case "$id" in japon_*) opts+=(--transliterate=false) ;; esac
  java -Xmx5g -jar planetiler.jar --osm-path="data/$id.osm.pbf" --output="out/$id.pmtiles" --download --force "${opts[@]}"
}

itineraires() {
  # Itinéraires (moteur Rust RustTrip) : voiture, à pied et vélo dans un seul fichier, avec
  # l'altitude (Copernicus GLO-30) des cases de 1° où passent routes et sentiers, téléchargée au
  # passage : temps selon la pente et dénivelé.
  bin/rusttrip-tool build "data/$id.osm.pbf" "out/$id.rtg" "$day" --dem "data/dem-$id" --cells "data/$id.cells"
  # Relief, courbes de niveau et couverture du sol ne dépendent pas d'OpenStreetMap : repris
  # de la version précédente si elle couvre déjà toute l'emprise (même version de leur calcul).
  { grep -o 'rasters : [0-9]*' bin/VERSION || echo 'rasters : 0'; cat "data/$id.cells"; } > "out/$id.cells"
  local reused=""
  if [ -z "${RASTERS_REFRESH:-}" ] && scripts/precedente.sh "data/prev-$id" "$id.cells" \
    && [ "$(head -1 "data/prev-$id/$id.cells")" = "$(head -1 "out/$id.cells")" ] \
    && [ -z "$(comm -13 <(tail -n +2 "data/prev-$id/$id.cells" | sort) <(tail -n +2 "out/$id.cells" | sort))" ]; then
    scripts/precedente.sh "data/prev-$id" "$id-relief.pmtiles" "$id-contours.pmtiles" "$id-landcover.pmtiles" || true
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
  # Randonnées balisées et sentiers nommés : longueur, dénivelé, durée, difficulté ; un échec
  # n'empêche pas la carte.
  bin/rusttrip-tool hikes-build "data/$id.osm.pbf" "out/$id.rth" --dem "data/dem-$id" \
    || { echo "::warning::$id : randonnées non produites"; rm -f "out/$id.rth"; }
  rm -rf "data/dem-$id"
}

lieux() {
  # Index de recherche (lieux, rues, adresses).
  bin/rusttrip-tool search-build "data/$id.osm.pbf" "out/$id.rts"
  # Détails des lieux (horaires, téléphone, site web…), élément optionnel dans l'appli.
  bin/rusttrip-tool details-build "data/$id.osm.pbf" "out/$id.rtd"
  # Transports en commun (trains, métros, trams, ferries, bus) : lignes à dessiner et réseau
  # pour les itinéraires, en quelques secondes ; un échec n'empêche pas la carte.
  bin/rusttrip-tool transit "data/$id.osm.pbf" "out/$id-transit.pmtiles" "out/$id.rtt" \
    || { echo "::warning::$id : transports en commun non produits"; rm -f "out/$id-transit.pmtiles" "out/$id.rtt"; }
  # Échantillon des routes et des lieux : dira le mois prochain si la carte a assez changé.
  [ -f "out/$id.ech" ] || bin/rusttrip-tool sample "data/$id.osm.pbf" "out/$id.ech"
}

# Les chantiers à mener de front, selon la mémoire et la taille de l'extrait (Mo).
memoire=${MEMOIRE_MO:-$(awk '/MemTotal/ {print int($2 / 1024)}' /proc/meminfo)}
taille=$(($(stat -c %s "data/$id.osm.pbf") / 1000000))
if [ "$memoire" -lt 14000 ]; then
  equipes=("fond itineraires lieux")
elif [ "$taille" -gt 450 ]; then
  equipes=("fond" "itineraires lieux")
else
  equipes=("fond" "itineraires" "lieux")
fi
mkdir -p data/journaux
pids=()
for e in "${equipes[@]}"; do
  # Un journal par chantier, montré à la fin : mêlés, ils seraient illisibles.
  (for c in $e; do debut=$SECONDS; $c; echo "== $id, $c : $((SECONDS - debut)) s"; done) > "data/journaux/$id-${e%% *}.log" 2>&1 &
  pids+=($!)
done
echec=""
for p in "${pids[@]}"; do wait "$p" || echec=1; done
for e in "${equipes[@]}"; do cat "data/journaux/$id-${e%% *}.log"; done
if [ -n "$echec" ]; then exit 1; fi
echo "== $id ($taille Mo) : $SECONDS s en tout"

# Horodatage de génération : permet à l'appli de détecter les mises à jour. Version de l'outil : une
# carte est refaite au mois suivant si elle a changé.
date -u +"%Y-%m-%d %H:%M" > "out/$id.date"
head -1 bin/VERSION > "out/$id.made"
rm -f "data/$id.osm.pbf"
