#!/usr/bin/env bash
# Ajoute la version qu'on vient de publier au catalogue commun à tous les lots : fichier
# catalogue.json de la branche « catalogue », lu par l'appli (0.60 et plus).
# Usage : scripts/catalogue.sh <lot> <version> <catalog.json>
# Plusieurs lots finissent parfois en même temps : on repart de la branche à jour si l'envoi est refusé.
set -euo pipefail
lot=$1; tag=$2; catalog=$(realpath "$3")
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
gh api "repos/$GITHUB_REPOSITORY/releases/tags/$tag" > "$work/version.json"
# CATALOGUE_URL : autre dépôt, pour les essais hors de GitHub.
url=${CATALOGUE_URL:-https://github.com/$GITHUB_REPOSITORY.git}
for essai in 1 2 3 4 5 6 7 8; do
  rm -rf "$work/b"; mkdir "$work/b"
  git -C "$work/b" init -q -b catalogue
  git -C "$work/b" remote add origin "$url"
  # Jeton de la tâche ($GH_TOKEN), donné par la commande gh sans être écrit sur le disque.
  git -C "$work/b" config credential.helper '!gh auth git-credential'
  if git -C "$work/b" ls-remote --exit-code origin refs/heads/catalogue > /dev/null; then
    git -C "$work/b" fetch -q --depth 1 origin catalogue
    git -C "$work/b" reset -q --hard FETCH_HEAD
  fi
  bin/rusttrip-tool catalogue "$work/b" "$lot" "$catalog" "$work/version.json"
  git -C "$work/b" add -A
  git -C "$work/b" -c user.name="github-actions[bot]" -c user.email="41898282+github-actions[bot]@users.noreply.github.com" \
    commit -q --allow-empty -m "Catalogue : $lot, $tag [skip ci]"
  if git -C "$work/b" push -q origin catalogue; then exit 0; fi
  echo "Catalogue modifié entre-temps par un autre lot, nouvel essai ($essai)"
  sleep $((RANDOM % 10 + 2))
done
echo "Catalogue commun non mis à jour" >&2
exit 1
