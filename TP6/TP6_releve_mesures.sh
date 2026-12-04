#!/bin/bash
# TP6 - Relevé horodaté toutes les 5 s : CPU et mémoire du conteneur PostgreSQL (docker stats)
# et valeurs Prometheus (connexions à nova_services, transactions validées/s, up, pg_up).
# Usage dans la VM : bash scripts/tp6_mesures.sh <durée en secondes> <fichier de sortie>
cd ~/nova-services-db
DUREE=${1:-300}; OUT=${2:-tp6/TP6_mesures.txt}
C=$(docker compose -f compose.yaml ps -q postgres)
q() { curl -s http://127.0.0.1:9090/api/v1/query --data-urlencode "query=$1" |
      python3 -c 'import sys,json; r=json.load(sys.stdin)["data"]["result"]; print("%.2f" % float(r[0]["value"][1]) if r else "absent")'; }
printf '%-12s %8s %-22s %11s %14s %4s %6s\n' "heure_UTC" "CPU" "memoire" "connexions" "commits_par_s" "up" "pg_up" > "$OUT"
FIN=$((SECONDS + DUREE))
while [ $SECONDS -lt $FIN ]; do
  s=$(docker stats --no-stream --format '{{.CPUPerc}}|{{.MemUsage}}' "$C")
  printf '%-12s %8s %-22s %11s %14s %4s %6s\n' "$(date -u +%T)" "${s%%|*}" "${s#*|}" \
    "$(q 'pg_stat_database_numbackends{job="postgres",datname="nova_services"}')" \
    "$(q 'rate(pg_stat_database_xact_commit{job="postgres",datname="nova_services"}[2m])')" \
    "$(q 'up{job="postgres"}')" "$(q 'pg_up{job="postgres"}')" >> "$OUT"
  sleep 3
done
