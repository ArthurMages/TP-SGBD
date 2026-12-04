#!/bin/bash
# TP7 - fonctions communes. Chargé par chaque phase, dans la VM, depuis ~/nova-services-db.
cd ~/nova-services-db
set -a; . ./.env; set +a          # mots de passe lus dans .env (jamais écrits dans les preuves)
P=~/nova-services-db/tp7; mkdir -p "$P"
etape() { echo; echo "################ $1 ($(date -u '+%F %T') UTC) ################"; }
# Terminal ADMIN : SQL lu sur l'entrée standard, autocommit actif, requêtes affichées (-a)
admin() { docker compose exec -T postgres psql -X -a -U nova_admin -d nova_services 2>&1; }
# Terminal PRESTATAIRE B : nouvelle connexion TCP (-h postgres) avec le bon ou un mauvais mot de passe
presta_b() {
  local pw; if [ "$1" = bon ]; then pw="$PRESTA_LEA_PASSWORD"; else pw="mauvais-mot-de-passe"; fi
  echo "\$ docker compose exec -e PGPASSWORD=<$1 mot de passe> postgres psql -X -h postgres -U presta_lea_martin -d nova_services -c 'SELECT session_user, clock_timestamp();'"
  docker compose exec -T -e PGPASSWORD="$pw" postgres psql -X -h postgres -U presta_lea_martin -d nova_services \
    -c "SELECT session_user, clock_timestamp();" 2>&1
  echo "(code retour psql : $?)"
}
# Terminal PRESTATAIRE A : session psql gardée ouverte en arrière-plan ; les requêtes sont ajoutées à A_cmds.sql
sessionA_start() {
  : > "$P/A_cmds.sql"; : > "$P/TP7_session_A.txt"
  PGPW="$PRESTA_LEA_PASSWORD" setsid nohup bash -c 'cd ~/nova-services-db; tail -n +1 -f '"$P"'/A_cmds.sql | docker compose exec -T -e PGPASSWORD="$PGPW" postgres psql -X -a -h postgres -U presta_lea_martin -d nova_services >> '"$P"'/TP7_session_A.txt 2>&1; echo "[psql session A terminé, code $?, $(date -u "+%F %T") UTC]" >> '"$P"'/TP7_session_A.txt' >/dev/null 2>&1 &
  sleep 3
}
sessionA() { cat >> "$P/A_cmds.sql"; sleep 3; }
