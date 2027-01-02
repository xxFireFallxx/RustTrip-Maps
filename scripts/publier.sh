#!/usr/bin/env bash
# Publie une version de cartes, en insistant quand GitHub répond mal : le 1er janvier 2027, un seul « HTTP 500 » a
# fait perdre une heure de calcul et les 17 cartes d'un lot.
# Usage : scripts/publier.sh <lot> <version> <titre> <dernière : true ou false> <dossier>
# 1. Un brouillon, invisible de l'appli et des générations suivantes ; déjà là (tâche relancée), il est repris.
# 2. Les fichiers qui manquent, ou arrivés incomplets, autant de fois qu'il le faut.
# 3. Le brouillon devient la version, seulement une fois complet.
# PAUSE : secondes après le premier échec, puis deux fois, trois fois… (7 minutes et demie en tout).
set -uo pipefail
lot=$1; tag=$2; titre=$3; derniere=$4; dossier=$5
ESSAIS=6
NOTES="Données © contributeurs OpenStreetMap (ODbL). Relief : Copernicus DEM. Couverture du sol : ESA WorldCover (CC BY 4.0). Débuts d'articles : Wikipédia (CC BY-SA 4.0). Tuiles générées avec Planetiler (schéma OpenMapTiles), itinéraires avec rusttrip-tool."

# insister <quoi> <commande…> : jusqu'à ce qu'elle réussisse.
insister() {
  local quoi=$1 n; shift
  for ((n = 1; n <= ESSAIS; n++)); do
    "$@" && return 0
    [ "$n" -lt "$ESSAIS" ] || break
    echo "::warning::$quoi : refusé par GitHub, nouvel essai ($n)"
    sleep $((n * ${PAUSE:-30}))
  done
  echo "::error::$quoi : toujours refusé après $ESSAIS essais"
  return 1
}

shopt -s nullglob
fichiers=("$dossier"/*.pmtiles "$dossier"/*.rtg "$dossier"/*.rts "$dossier"/*.rtd "$dossier"/*.rtt "$dossier"/*.rth \
  "$dossier"/*.zpatch "$dossier"/*.cells "$dossier"/*.ech "$dossier"/catalog.json)

# Réponse perdue en route : la version existe parfois déjà.
brouillon() {
  gh release view "$tag" --json isDraft > /dev/null 2>&1 || gh release create "$tag" --draft --title "$titre" --notes "$NOTES"
}

manquent=()
comparer() {
  local la f
  manquent=()
  la=$(gh release view "$tag" --json assets --jq '.assets[] | select(.state == "uploaded") | "\(.name) \(.size)"') || return 1
  for f in "${fichiers[@]}"; do
    grep -qxF "$(basename "$f") $(stat -c %s "$f")" <<< "$la" || manquent+=("$f")
  done
}

envoyer() {
  comparer || return 1
  [ "${#manquent[@]}" -gt 0 ] || return 0
  echo "$((${#fichiers[@]} - ${#manquent[@]})) fichiers sur ${#fichiers[@]} déjà envoyés"
  # Complet seulement une fois relu.
  gh release upload "$tag" "${manquent[@]}" --clobber && comparer && [ "${#manquent[@]}" -eq 0 ]
}

insister "Création de la version $tag" brouillon || exit 1
insister "Envoi des fichiers de $tag" envoyer || exit 1
insister "Publication de $tag" gh release edit "$tag" --draft=false --latest="$derniere" || exit 1

# Brouillons du même lot laissés par des générations ratées : remplacés par cette version.
gh release list --limit 200 --json tagName,isDraft --jq '.[] | select(.isDraft) | .tagName' | bin/rusttrip-tool versions "$lot" | while read -r vieux; do
  [ "$vieux" = "$tag" ] || gh release delete "$vieux" --yes || true
done
exit 0
