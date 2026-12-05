#!/usr/bin/env bash
# Détails des lieux seuls (horaires, contacts…) pour une carte reprise de la version
# précédente : quelques minutes au lieu de toute la génération.
# Usage : scripts/details.sh <id> "<url> [contours .poly…] [bbox=…]"
set -euo pipefail
id=$1
url=$2
scripts/extract.sh "$id" "$url"
bin/rusttrip-tool details-build "data/$id.osm.pbf" "out/$id.rtd"
rm -f "data/$id.osm.pbf"
