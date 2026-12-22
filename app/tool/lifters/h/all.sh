cd "$(dirname "$0")/.."; export OMP_NUM_THREADS=2; w=$1; P=venv/bin/python; t(){ s=$(date +%s); "$@" >> p_$w.log 2>&1 || echo "$w FAILED $*"; echo "$w $2 $(( $(date +%s)-s ))s"; }; : > p_$w.log
case $2 in a) t $P h/skin.py $w; t $P h/groom.py $w; t $P h/paint.py $w;; b) t $P h/simskin.py $w;; c) t $P h/w1.py $w; t $P h/pack.py $w; t $P h/glb.py $w viewer;; esac
grep -i 'error:\|glb \|clearance \[\|accel\|p99' p_$w.log | cut -c1-170
