#!/bin/bash
# TP7 rejoué en sessions psql interactives : quatre terminaux tmux (admin, presta_a, presta_b, libre).
# Usage dans la VM : bash scripts/tp7_tmux.sh <phase>. Les mots de passe sont lus dans .env et tapés
# aux invites de psql (jamais affichés). Chaque écran est archivé dans tp7/TP7_terminal_<terminal>.txt.
cd ~/nova-services-db
set -a; . ./.env; set +a
P=~/nova-services-db/tp7
PSQL_PRESTA="docker compose exec postgres psql -X -h postgres -U presta_lea_martin -d nova_services -W"

S()  {  # taper une ligne (un « ; » final est envoyé à part : tmux le prendrait pour un séparateur)
  local t="$2"; if [ "${t: -1}" = ";" ]; then tmux send-keys -t "$1" -l -- "${t%;}"; tmux send-keys -t "$1" -l '\;'
  else tmux send-keys -t "$1" -l -- "$t"; fi
  tmux send-keys -t "$1" Enter; sleep "${3:-1.5}"; }
PW() { sleep 2; tmux send-keys -t "$1" -l -- "$2"; tmux send-keys -t "$1" Enter; sleep 3; }   # répondre à une invite de mot de passe
archive() {  # archive l'écran courant du terminal $1 sous son libellé
  local f="$P/lbl_$1"; [ -f "$f" ] || return 0
  { echo; echo "======== $(cat "$f") ========"
    tmux capture-pane -p -J -S - -t "$1" | sed 's/[[:space:]]*$//' | sed -e :a -e '/^\n*$/{$d;N;ba' -e '}'; } >> "$P/TP7_terminal_$1.txt"
}
etape() {    # nouvelle étape sur le terminal $1 : archive l'écran précédent puis efface
  archive "$1"; echo "$2 - $(date -u '+%F %T') UTC" > "$P/lbl_$1"
  tmux send-keys -t "$1" C-l; sleep 0.5; tmux clear-history -t "$1"
}

case "$1" in
init)
  tmux kill-server 2>/dev/null; rm -rf "$P"; mkdir -p "$P"
  for s in admin presta_a presta_b libre; do
    tmux new-session -d -s "$s" -x 143 -y 45 -c ~/nova-services-db
    tmux set -t "$s" status off; tmux set -t "$s" history-limit 100000
    S "$s" "export PS1='vagrant@nova:~/nova-services-db\$ '; clear" 1
  done
  S admin "docker compose exec postgres psql -X -U nova_admin -d nova_services" 4
  ;;
nettoyage)   # objets laissés par un premier essai : vérifiés puis retirés pour repartir d'une base propre
  etape admin "Préparation : objets d'un premier essai"
  S admin "SELECT nspname FROM pg_namespace WHERE nspname = 'diagnostic_prestataire';"
  S admin "SELECT rolname FROM pg_roles WHERE rolname IN ('nova_diagnostic_temp', 'presta_lea_martin');"
  S admin "SELECT c.relname, c.relkind FROM pg_class c JOIN pg_namespace n ON n.oid = c.relnamespace WHERE n.nspname = 'diagnostic_prestataire';"
  S admin "DROP VIEW diagnostic_prestataire.etat_tables;"
  S admin "DROP SCHEMA diagnostic_prestataire;"
  S admin "REVOKE CONNECT ON DATABASE nova_services FROM nova_diagnostic_temp;"
  S admin "DROP ROLE nova_diagnostic_temp;"
  ;;
e5)
  etape admin "ETAPE 5 - Session administrateur"
  S admin "\\set AUTOCOMMIT on"
  S admin "SELECT current_database(), current_user, clock_timestamp();"
  S admin "SELECT schemaname, tablename FROM pg_tables WHERE schemaname = 'ventes' ORDER BY tablename;"
  S admin "SELECT rolname, rolsuper FROM pg_roles WHERE rolname = current_user;"
  ;;
e6)
  etape admin "ETAPE 6 - Vue de diagnostic limitée"
  S admin "CREATE SCHEMA diagnostic_prestataire AUTHORIZATION nova_admin;"
  S admin "REVOKE ALL ON SCHEMA diagnostic_prestataire FROM PUBLIC;"
  S admin "CREATE VIEW diagnostic_prestataire.etat_tables AS
SELECT schemaname, relname AS table_nom,
       n_live_tup AS lignes_estimees, n_dead_tup AS lignes_mortes_estimees,
       last_analyze, last_autoanalyze, last_vacuum, last_autovacuum
FROM pg_catalog.pg_stat_user_tables
WHERE schemaname = 'ventes';" 2
  S admin "REVOKE ALL ON diagnostic_prestataire.etat_tables FROM PUBLIC;"
  S admin "SELECT * FROM diagnostic_prestataire.etat_tables;"
  ;;
e7)
  etape admin "ETAPE 7 - Rôle de permissions, compte nominatif et mot de passe"
  S admin "CREATE ROLE nova_diagnostic_temp NOLOGIN;"
  S admin "GRANT CONNECT ON DATABASE nova_services TO nova_diagnostic_temp;"
  S admin "GRANT USAGE ON SCHEMA diagnostic_prestataire TO nova_diagnostic_temp;"
  S admin "GRANT SELECT ON diagnostic_prestataire.etat_tables TO nova_diagnostic_temp;"
  S admin "CREATE ROLE presta_lea_martin WITH NOLOGIN INHERIT NOSUPERUSER NOCREATEDB NOCREATEROLE NOREPLICATION NOBYPASSRLS CONNECTION LIMIT 2;"
  S admin "GRANT nova_diagnostic_temp TO presta_lea_martin;"
  S admin "SET password_encryption = 'scram-sha-256';"
  S admin "\\password presta_lea_martin" 1
  PW admin "$PRESTA_LEA_PASSWORD"; PW admin "$PRESTA_LEA_PASSWORD"
  S admin "SELECT rolname, split_part(rolpassword, '\$', 1) AS type_hachage FROM pg_authid WHERE rolname = 'presta_lea_martin';"
  S admin "\\du presta_lea_martin"
  ;;
e8)
  etape admin "ETAPE 8 - Journalisation ciblée et activation pendant dix minutes"
  S admin "ALTER ROLE presta_lea_martin SET log_statement = 'all';"
  S admin "DO \$\$
BEGIN
    EXECUTE format('ALTER ROLE presta_lea_martin LOGIN VALID UNTIL %L',
                   clock_timestamp() + interval '10 minutes');
END
\$\$;" 2
  S admin "SELECT rolname, rolcanlogin, rolconnlimit, rolvaliduntil, clock_timestamp() AS heure_serveur FROM pg_roles WHERE rolname = 'presta_lea_martin';"
  ;;
e9)
  etape presta_b "ETAPE 9 - PRESTATAIRE B : mauvais mot de passe"
  S presta_b "$PSQL_PRESTA" 1; PW presta_b "mauvais-mot-de-passe"
  ;;
e10)
  etape presta_a "ETAPE 10 - PRESTATAIRE A : connexion et tests"
  S presta_a "$PSQL_PRESTA" 1; PW presta_a "$PRESTA_LEA_PASSWORD"
  S presta_a "SET application_name = 'tp11_prestataire_a';"
  S presta_a "SELECT session_user, current_user, current_database(), pg_backend_pid(), clock_timestamp();"
  S presta_a "SELECT * FROM diagnostic_prestataire.etat_tables;"
  S presta_a "SELECT * FROM ventes.clients LIMIT 1;"
  S presta_a "UPDATE ventes.produits SET stock = stock WHERE false;"
  S presta_a "CREATE TABLE diagnostic_prestataire.test_intervention (id integer);"
  ;;
e11)
  etape admin "ETAPE 11 - Observation de la session"
  S admin "SELECT pid, usename, application_name, client_addr, backend_start, state FROM pg_stat_activity WHERE usename = 'presta_lea_martin';"
  etape libre "ETAPE 11 - Journaux PostgreSQL"
  S libre "docker compose logs --no-log-prefix --since=10m postgres | grep -E 'presta_lea_martin|statement:|ERROR:'" 4
  ;;
e12)
  etape admin "ETAPE 12 - Échéance ramenée à deux minutes"
  S admin "DO \$\$
BEGIN
    EXECUTE format('ALTER ROLE presta_lea_martin VALID UNTIL %L',
                   clock_timestamp() + interval '2 minutes');
END
\$\$;" 2
  S admin "SELECT clock_timestamp() AS maintenant, rolvaliduntil AS expiration, rolvaliduntil - clock_timestamp() AS temps_restant FROM pg_roles WHERE rolname = 'presta_lea_martin';"
  ;;
e12b)
  etape admin "ETAPE 12 - Contrôle de l'échéance"
  S admin "SELECT clock_timestamp() AS maintenant, rolvaliduntil, clock_timestamp() > rolvaliduntil AS mot_de_passe_expire FROM pg_roles WHERE rolname = 'presta_lea_martin';"
  etape presta_b "ETAPE 12.1 - PRESTATAIRE B : bon mot de passe après expiration"
  S presta_b "$PSQL_PRESTA" 1; PW presta_b "$PRESTA_LEA_PASSWORD"
  etape presta_a "ETAPE 12.2 - PRESTATAIRE A : session ouverte après expiration"
  S presta_a "SELECT clock_timestamp();"
  S presta_a "SELECT * FROM diagnostic_prestataire.etat_tables;"
  ;;
e13)
  etape admin "ETAPE 13.1 - Désactivation des nouvelles connexions"
  S admin "ALTER ROLE presta_lea_martin NOLOGIN PASSWORD NULL;"
  S admin "SELECT rolname, rolcanlogin FROM pg_roles WHERE rolname = 'presta_lea_martin';"
  etape presta_a "ETAPE 13.1 - PRESTATAIRE A : session ouverte après NOLOGIN"
  S presta_a "SELECT clock_timestamp();"
  S presta_a "SELECT * FROM diagnostic_prestataire.etat_tables;"
  ;;
e13b)
  etape admin "ETAPE 13.2 - Fermeture explicite des sessions"
  S admin "SELECT pid, datname, usename, application_name, state FROM pg_stat_activity WHERE usename = 'presta_lea_martin';"
  S admin "SELECT pid, pg_terminate_backend(pid, 5000) AS session_terminee FROM pg_stat_activity WHERE usename = 'presta_lea_martin' AND pid <> pg_backend_pid();" 2
  etape presta_a "ETAPE 13.2 - PRESTATAIRE A : requête après pg_terminate_backend"
  S presta_a "SELECT clock_timestamp();" 4
  ;;
e14)
  etape admin "ETAPE 14 - Retrait des permissions et contrôle de clôture"
  S admin "REVOKE nova_diagnostic_temp FROM presta_lea_martin;"
  S admin "SELECT rolname, rolcanlogin, pg_has_role(rolname, 'nova_diagnostic_temp', 'MEMBER') AS membre_diagnostic FROM pg_roles WHERE rolname = 'presta_lea_martin';"
  S admin "SELECT has_table_privilege('presta_lea_martin', 'diagnostic_prestataire.etat_tables', 'SELECT') AS lecture_vue_autorisee;"
  S admin "SELECT count(*) AS sessions_restantes FROM pg_stat_activity WHERE usename = 'presta_lea_martin';"
  S admin "SELECT clock_timestamp() AS heure_cloture;"
  etape presta_b "ETAPE 14 - PRESTATAIRE B : nouvelle connexion après clôture"
  S presta_b "$PSQL_PRESTA" 1; PW presta_b "$PRESTA_LEA_PASSWORD"
  # journaux complets conservés avant la suppression du compte
  { echo "\$ docker compose logs --since=30m postgres   ($(date -u '+%F %T') UTC)"
    docker compose logs --no-log-prefix --since=30m postgres 2>&1; } > "$P/TP7_journaux_postgres.txt"
  ;;
e16)
  etape admin "ETAPE 16 - Vérifications puis suppression du compte"
  S admin "SELECT c.relname FROM pg_class c JOIN pg_roles r ON r.oid = c.relowner WHERE r.rolname = 'presta_lea_martin';"
  S admin "SELECT d.datname, s.classid::regclass AS catalogue, s.deptype FROM pg_shdepend s JOIN pg_roles r ON r.oid = s.refobjid LEFT JOIN pg_database d ON d.oid = s.dbid WHERE r.rolname = 'presta_lea_martin';"
  S admin "SELECT roleid::regrole AS role_parent, member::regrole AS membre FROM pg_auth_members WHERE roleid = 'presta_lea_martin'::regrole OR member = 'presta_lea_martin'::regrole;"
  S admin "DROP ROLE presta_lea_martin;"
  S admin "SELECT count(*) AS compte_restant FROM pg_roles WHERE rolname = 'presta_lea_martin';"
  ;;
fin)
  for s in admin presta_a presta_b libre; do archive "$s"; rm -f "$P/lbl_$s"; done
  S admin "\\q" 1; tmux kill-server
  ls -l "$P"
  ;;
esac
