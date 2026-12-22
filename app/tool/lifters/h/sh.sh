cd "$(dirname "$0")/.."; out=$1; cols=$2; wd=$3; shift 3; n=$#; h=$(( (n+1)/2 )); rm -rf shots/x1 shots/x2; mkdir -p shots/x1 shots/x2 shots/xa; rm -f shots/xa/*
a=("${@:1:$h}"); b=("${@:$((h+1))}")
SITE=$PWD/viewer timeout 110 node src/shot.js shots/x1 "${a[@]}" 2>&1 | grep -v 'GPU stall\|GL Driver' & [ ${#b[@]} -gt 0 ] && SITE=$PWD/viewer timeout 110 node src/shot.js shots/x2 "${b[@]}" 2>&1 | grep -v 'GPU stall\|GL Driver'; wait
for f in shots/x1/*.png; do cp $f shots/xa/a$(basename $f); done; for f in shots/x2/*.png; do [ -f $f ] && cp $f shots/xa/b$(basename $f); done; venv/bin/python -I src/sheet.py shots/xa $out $cols $wd
