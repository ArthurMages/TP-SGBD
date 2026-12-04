#!/bin/bash
# TP6 - Supervision avec postgres-exporter, Prometheus et Grafana.
# Terminaux tmux interactifs : admin (bash du projet), stats (docker stats), sessa / sessb (mini-défi TP5).
# Usage dans la VM : bash scripts/tp6_tmux.sh <phase>. Les mots de passe sont lus dans .env et tapés aux
# invites (jamais affichés). Chaque écran est archivé dans tp6/TP6_terminal_<terminal>.txt.
cd ~/nova-services-db
set -a; . ./.env; set +a
P=~/nova-services-db/tp6

S()  {  # taper une ligne (un « ; » final est envoyé à part : tmux le prendrait pour un séparateur)
  local t="$2"; if [ "${t: -1}" = ";" ]; then tmux send-keys -t "$1" -l -- "${t%;}"; tmux send-keys -t "$1" -l '\;'
  else tmux send-keys -t "$1" -l -- "$t"; fi
  tmux send-keys -t "$1" Enter; sleep "${3:-1.5}"; }
PW() { sleep 2; tmux send-keys -t "$1" -l -- "$2"; tmux send-keys -t "$1" Enter; sleep 3; }
archive() {
  local f="$P/lbl_$1"; [ -f "$f" ] || return 0
  { echo; echo "======== $(cat "$f") ========"
    tmux capture-pane -p -J -S - -t "$1" | sed 's/[[:space:]]*$//' | sed -e :a -e '/^\n*$/{$d;N;ba' -e '}'; } >> "$P/TP6_terminal_$1.txt"
}
etape() { archive "$1"; echo "$2 - $(date -u '+%F %T') UTC" > "$P/lbl_$1"
  tmux send-keys -t "$1" C-l; sleep 0.5; tmux clear-history -t "$1"; }
DC='dc() { docker compose --env-file .env -f compose.yaml -f compose.monitoring.yml "$@"; }'
nouvelle() { tmux new-session -d -s "$1" -x 143 -y 45 -c ~/nova-services-db
  tmux set -t "$1" status off; tmux set -t "$1" history-limit 100000
  S "$1" "export PS1='vagrant@nova:~/nova-services-db\$ '; $DC; clear" 1; }

case "$1" in
init)
  tmux kill-server 2>/dev/null; rm -rf "$P"; mkdir -p "$P"
  nouvelle admin; nouvelle stats
  ;;
e4)
  etape admin "ETAPE 4 - Prérequis"
  S admin "docker compose ps" 3
  S admin "docker compose exec postgres psql -U nova_admin -d nova_services -c \"SELECT current_database(), current_user;\"" 3
  ;;
e6)
  etape admin "ETAPE 6.1 - Compte de supervision nova_exporter"
  S admin "docker compose exec postgres psql -U nova_admin -d nova_services" 4
  S admin 'DO $$ BEGIN IF NOT EXISTS (SELECT 1 FROM pg_roles WHERE rolname = '"'nova_exporter'"') THEN CREATE ROLE nova_exporter WITH LOGIN NOSUPERUSER NOCREATEDB NOCREATEROLE NOREPLICATION; END IF; END $$;'
  S admin "GRANT CONNECT ON DATABASE nova_services TO nova_exporter;"
  S admin "GRANT pg_monitor TO nova_exporter;"
  S admin "ALTER ROLE nova_exporter SET search_path = pg_catalog;"
  S admin "\\password nova_exporter" 1; PW admin "$POSTGRES_EXPORTER_PASSWORD"; PW admin "$POSTGRES_EXPORTER_PASSWORD"
  S admin "SELECT rolname, rolsuper, rolcreatedb, rolcreaterole, rolreplication, rolcanlogin, pg_has_role('nova_exporter', 'pg_monitor', 'member') AS membre_pg_monitor, has_database_privilege('nova_exporter', 'nova_services', 'CONNECT') AS connect FROM pg_roles WHERE rolname = 'nova_exporter';"
  S admin "\\drds nova_exporter"
  S admin "\\q" 2
  ;;
e6env)
  etape admin "ETAPE 6.2 - Variables ajoutées au .env (valeurs masquées)"
  S admin "grep -E '^(GRAFANA_ADMIN_USER|GRAFANA_ADMIN_PASSWORD|POSTGRES_EXPORTER_PASSWORD)=' .env | sed -E 's/(PASSWORD)=.*/\\1=********/'"
  ;;
e10a)
  etape admin "ETAPE 10 - Fonction dc, fichiers et validations"
  S admin "type dc"
  S admin "ls -l compose.yaml compose.monitoring.yml monitoring/"
  S admin "dc config --quiet && echo 'dc config : aucune erreur'" 5
  S admin "dc run --rm --no-deps --entrypoint promtool prometheus check config /etc/prometheus/prometheus.yml" 12
  ;;
e10b)
  etape admin "ETAPE 10.5 - Démarrage de la supervision"
  S admin "dc up -d prometheus grafana postgres-exporter" 25
  S admin "dc ps" 3
  ;;
e10c)
  etape admin "ETAPE 10.5 - Journaux de Prometheus et de l'exporter"
  S admin "dc logs --tail=50 prometheus postgres-exporter" 4
  ;;
e14a)
  etape admin "ETAPE 14.1 - Préparation de la charge"
  S admin "cat monitoring/charge.sql"
  S admin "dc exec postgres pgbench --version" 3
  S admin "dc cp monitoring/charge.sql postgres:/tmp/tp6-charge.sql" 4
  S admin "dc exec postgres ls -l /tmp/tp6-charge.sql" 3
  etape stats "ETAPE 14.2 - docker stats du conteneur PostgreSQL"
  S stats 'docker stats "$(docker compose -f compose.yaml ps -q postgres)"' 1
  ;;
e14b)
  etape admin "ETAPE 14.3 - Charge pgbench (60 s, 2 connexions)"
  S admin 'dc exec -T -e PGOPTIONS="-c statement_timeout=5000" postgres pgbench -U nova_admin -d nova_services -n -c 2 -j 2 -T 60 -P 10 -f /tmp/tp6-charge.sql' 1
  ;;
e14c)
  etape stats "ETAPE 14 - Deuxième charge, docker stats pendant le test"
  S stats 'docker stats "$(docker compose -f compose.yaml ps -q postgres)"' 1
  etape admin "ETAPE 14 - Deuxième charge identique (capture de docker stats)"
  S admin 'dc exec -T -e PGOPTIONS="-c statement_timeout=5000" postgres pgbench -U nova_admin -d nova_services -n -c 2 -j 2 -T 60 -P 10 -f /tmp/tp6-charge.sql' 1
  ;;
stats_stop)
  tmux send-keys -t stats C-c; sleep 1
  ;;
e15a)
  etape admin "ETAPE 15 - Arrêt de l'exporter"
  S admin "date -u '+%F %T UTC'; dc stop postgres-exporter" 6
  S admin "dc ps" 3
  ;;
e15b)
  etape admin "ETAPE 15 - Rétablissement de l'exporter"
  S admin "date -u '+%F %T UTC'; dc start postgres-exporter" 6
  S admin "dc ps" 3
  ;;
e16a)
  for s in sessa sessb; do nouvelle "$s"; done
  etape sessa "ETAPE 16 - Mini-défi : session A"
  etape sessb "ETAPE 16 - Mini-défi : session B"
  for s in sessa sessb; do
    S "$s" "docker compose exec postgres psql -X -h postgres -d nova_services -W -U nova_app" 1; PW "$s" "$NOVA_APP_PASSWORD"
    S "$s" "SET statement_timeout = '5min';"
    S "$s" "SET idle_in_transaction_session_timeout = '10min';"
  done
  S sessa "SELECT pg_backend_pid();"
  S sessa "BEGIN;"
  S sessa "UPDATE ventes.produits SET stock = stock + 1 WHERE nom = 'Clavier' RETURNING id, nom, stock;"
  S sessb "SELECT pg_backend_pid();"
  S sessb "BEGIN;"
  S sessb "UPDATE ventes.produits SET stock = stock + 1 WHERE nom = 'Clavier' RETURNING id, nom, stock;" 1
  ;;
e16obs)
  etape admin "ETAPE 16 - Observation de l'attente depuis l'administrateur (sans pager)"
  S admin "dc exec postgres psql -X -P pager=off -U nova_admin -d nova_services -c \"SELECT pid, usename, state, wait_event_type, wait_event, pg_blocking_pids(pid) AS bloque_par, now() - query_start AS duree, left(query, 60) AS requete FROM pg_stat_activity WHERE datname = 'nova_services' AND usename = 'nova_app' ORDER BY pid;\"" 4
  S admin 'docker stats --no-stream "$(docker compose -f compose.yaml ps -q postgres)"' 5
  ;;
e16b)
  S sessa "ROLLBACK;" 3
  S sessb "ROLLBACK;" 2
  S sessb "SELECT nom, stock FROM ventes.produits WHERE nom = 'Clavier';"
  ;;
e18)
  etape admin "ETAPE 18 - Nettoyage et arrêt de la supervision"
  S admin "dc exec postgres rm -f /tmp/tp6-charge.sql" 3
  S admin "dc exec postgres ls -l /tmp/tp6-charge.sql" 3
  S admin "dc stop grafana prometheus postgres-exporter" 15
  S admin "dc ps" 3
  ;;
fin)
  for s in admin stats sessa sessb; do archive "$s"; done
  for s in sessa sessb; do tmux send-keys -t "$s" '\q' Enter 2>/dev/null; done; sleep 2
  tmux kill-server; rm -f "$P"/lbl_*; ls -l "$P"
  ;;
*) echo "phase inconnue : $1"; exit 1 ;;
esac
