#!/usr/bin/env bash
# Fichiers de la version publiée précédente du même lot ($PREV_TAG ; vide : première génération).
# Usage : scripts/precedente.sh <dossier> <motif>…
# Échoue avec 1 s'il n'y a rien à reprendre, 2 si GitHub ne répond pas (après plusieurs essais).
set -euo pipefail
[ -n "${PREV_TAG:-}" ] || exit 1
dir=$1; shift
args=()
for p in "$@"; do args+=(--pattern "$p"); done
for attente in 10 30 60 0; do
  if err=$(gh release download "$PREV_TAG" "${args[@]}" --dir "$dir" --clobber 2>&1); then exit 0; fi
  case "$err" in *"no assets"*) exit 1 ;; esac
  sleep "$attente"
done
echo "Version précédente ($PREV_TAG) : $err" >&2
exit 2
