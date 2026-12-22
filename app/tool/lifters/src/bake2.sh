cd "$(dirname "$0")/.."
for a in "$@"; do IFS=: read g sz sp <<< "$a"; s=$(date +%s); SIZE=$sz SPP=$sp nice -n 5 venv/bin/python src/room2.py $g > out2/$g.log 2>&1; echo "$g $? $(( $(date +%s)-s ))s"; done
