# Faux « gh » : une version dans un dossier, et des refus commandés par $REFUS (numéros d'appels).
set -u
W=$(mktemp -d); cd "$W"; mkdir -p bin faux out v scripts; cp "$1" scripts/publier.sh
cat > faux/gh <<'G'
#!/usr/bin/env bash
n=$(($(cat n 2>/dev/null || echo 0) + 1)); echo $n > n; echo "$n $*" | cut -c1-90 >> appels
refus() { [[ " $REFUS " == *" $n "* ]]; }
case "$2" in
  view) [ -d "v/$3" ] || exit 1; refus && { echo "HTTP 500" >&2; exit 1; }
    case "$*" in *assets*) for f in "v/$3"/*; do [ -e "$f" ] && echo "$(basename "$f") $(stat -c %s "$f")"; done; true;; esac;;
  create) refus && [ "${PERDUE:-}" = "" ] && { echo "HTTP 500" >&2; exit 1; }; mkdir "v/$3" || exit 1; echo brouillon > "etat-$3"; refus && exit 1; true;;
  upload) t=$3; shift 3; i=0; for f in "$@"; do [ "$f" = --clobber ] && continue; i=$((i+1)); if refus && [ $i = 2 ]; then head -c 1 "$f" > "v/$t/$(basename "$f")"; echo "HTTP 502" >&2; exit 1; fi; cp "$f" "v/$t/"; done;;
  edit) refus && exit 1; echo publiee > "etat-$3";;
  list) for e in etat-*; do [ "$(cat "$e")" = brouillon ] && echo "${e#etat-}"; done; true;;
  delete) rm -rf "v/$3" "etat-$3";;
esac
G
printf '#!/usr/bin/env bash\ngrep "^cartes-$2-" || true\n' > bin/rusttrip-tool; chmod +x faux/gh bin/rusttrip-tool scripts/publier.sh
for i in a b c; do echo "$i$i$i" > out/$i.pmtiles; echo "$i" > out/$i.rtg; done; echo '{}' > out/catalog.json
export PATH="$W/faux:$PATH" PAUSE=0
essai() { # nom, refus, attendu
  rm -rf v n appels etat-*; mkdir v; [ "${RESTE:-}" ] && { mkdir "v/$RESTE"; echo brouillon > "etat-$RESTE"; }
  REFUS="$2" bash scripts/publier.sh iberie cartes-iberie-X "Titre" false out > sortie 2>&1; c=$?
  e=$(cat etat-cartes-iberie-X 2>/dev/null || echo rien); d=$(diff -rq out v/cartes-iberie-X > /dev/null 2>&1 && echo complete || echo incomplete)
  [ "$c $e $d" = "$3" ] && echo "ok   $1 ($(cat n) appels)" || { echo "RATÉ $1 : $c $e $d"; cat sortie appels; }
}
essai "sans refus" "" "0 publiee complete"
essai "création refusée une fois" "2" "0 publiee complete"
PERDUE=1 essai "créée, mais réponse perdue" "2" "0 publiee complete"
essai "envoi coupé au milieu, deux fois" "4 6" "0 publiee complete"
essai "liste illisible, publication refusée" "3 7" "0 publiee complete"
essai "GitHub en panne" "$(seq -s' ' 1 40)" "1 rien incomplete"
essai "panne pendant l'envoi : reste un brouillon" "$(seq -s' ' 4 40)" "1 brouillon incomplete"
RESTE=cartes-iberie-X essai "tâche relancée : brouillon repris" "" "0 publiee complete"
RESTE=cartes-iberie-W essai "vieux brouillon du lot effacé" "" "0 publiee complete"; [ -d v/cartes-iberie-W ] && echo "RATÉ : encore là"
RESTE=cartes-asie-W essai "brouillon d'un autre lot gardé" "" "0 publiee complete"; [ -d v/cartes-asie-W ] || echo "RATÉ : effacé"
rm -rf "$W"
