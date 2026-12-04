#!/bin/bash
# TP8 - RLS par agence. Deux terminaux tmux interactifs : admin (psql nova_admin) et commercial.
# Usage dans la VM : bash scripts/tp8_tmux.sh <phase>. Les mots de passe sont lus dans .env et tapés aux
# invites de psql (jamais affichés). Chaque écran est archivé dans tp8/TP8_terminal_<terminal>.txt.
cd ~/nova-services-db
set -a; . ./.env; set +a
P=~/nova-services-db/tp8
CONNECT="docker compose exec postgres psql -X -h postgres -d nova_services -W -U"

S()  {  # taper une ligne (un « ; » final est envoyé à part : tmux le prendrait pour un séparateur)
  local t="$2"; if [ "${t: -1}" = ";" ]; then tmux send-keys -t "$1" -l -- "${t%;}"; tmux send-keys -t "$1" -l '\;'
  else tmux send-keys -t "$1" -l -- "$t"; fi
  tmux send-keys -t "$1" Enter; sleep "${3:-1.5}"; }
PW() { sleep 2; tmux send-keys -t "$1" -l -- "$2"; tmux send-keys -t "$1" Enter; sleep 3; }
archive() {
  local f="$P/lbl_$1"; [ -f "$f" ] || return 0
  { echo; echo "======== $(cat "$f") ========"
    tmux capture-pane -p -J -S - -t "$1" | sed 's/[[:space:]]*$//' | sed -e :a -e '/^\n*$/{$d;N;ba' -e '}'; } >> "$P/TP8_terminal_$1.txt"
}
etape() { archive "$1"; echo "$2 - $(date -u '+%F %T') UTC" > "$P/lbl_$1"
  tmux send-keys -t "$1" C-l; sleep 0.5; tmux clear-history -t "$1"; }
connecter() {  # connecter() <compte> <mot de passe> : nouvelle session psql dans le terminal commercial
  S commercial "$CONNECT $1" 1; PW commercial "$2"; }

POL="EXISTS (SELECT 1 FROM atelier_rls.affectations AS a WHERE a.utilisateur = current_user AND a.agence_id = clients.agence_id)"

case "$1" in
init)
  tmux kill-server 2>/dev/null; rm -rf "$P"; mkdir -p "$P"
  for s in admin commercial; do
    tmux new-session -d -s "$s" -x 143 -y 45 -c ~/nova-services-db
    tmux set -t "$s" status off; tmux set -t "$s" history-limit 100000
    S "$s" "export PS1='vagrant@nova:~/nova-services-db\$ '; clear" 1
  done
  S admin "docker compose exec postgres psql -X -U nova_admin -d nova_services" 4
  ;;
e4a)
  etape admin "ETAPE 4 - Schéma et tables de l'atelier"
  S admin "SELECT current_database(), current_user;"
  S admin "\\set AUTOCOMMIT on"
  S admin "CREATE SCHEMA atelier_rls AUTHORIZATION nova_admin;"
  S admin "REVOKE ALL ON SCHEMA atelier_rls FROM PUBLIC;"
  S admin "CREATE TABLE atelier_rls.agences (id integer PRIMARY KEY, nom varchar(100) NOT NULL UNIQUE);"
  S admin "INSERT INTO atelier_rls.agences (id, nom) VALUES (1, 'Bordeaux'), (2, 'Lyon'), (3, 'Paris');"
  S admin "CREATE TABLE atelier_rls.clients (id bigserial PRIMARY KEY, agence_id integer NOT NULL REFERENCES atelier_rls.agences(id), nom varchar(100) NOT NULL, email varchar(150) NOT NULL);"
  S admin "INSERT INTO atelier_rls.clients (agence_id, nom, email) VALUES (1, 'Client Bordeaux A', 'bordeaux.a@example.test'), (1, 'Client Bordeaux B', 'bordeaux.b@example.test'), (2, 'Client Lyon A', 'lyon.a@example.test'), (2, 'Client Lyon B', 'lyon.b@example.test'), (3, 'Client Paris A', 'paris.a@example.test'), (3, 'Client Paris B', 'paris.b@example.test');"
  S admin "CREATE TABLE atelier_rls.affectations (utilisateur name PRIMARY KEY, agence_id integer NOT NULL REFERENCES atelier_rls.agences(id));"
  ;;
e4b)
  etape admin "ETAPE 4 - Vérification des données"
  S admin "SELECT c.id, a.nom AS agence, c.nom, c.email FROM atelier_rls.clients AS c JOIN atelier_rls.agences AS a ON a.id = c.agence_id ORDER BY c.id;"
  ;;
e5)
  etape admin "ETAPE 5 - Comptes des commerciaux"
  S admin "CREATE ROLE rls_commercial NOLOGIN;"
  S admin "CREATE ROLE rls_alice_bordeaux WITH LOGIN INHERIT NOSUPERUSER NOCREATEDB NOCREATEROLE NOREPLICATION NOBYPASSRLS;"
  S admin "CREATE ROLE rls_bob_lyon WITH LOGIN INHERIT NOSUPERUSER NOCREATEDB NOCREATEROLE NOREPLICATION NOBYPASSRLS;"
  S admin "CREATE ROLE rls_chloe_paris WITH LOGIN INHERIT NOSUPERUSER NOCREATEDB NOCREATEROLE NOREPLICATION NOBYPASSRLS;"
  S admin "\\password rls_alice_bordeaux" 1; PW admin "$RLS_ALICE_PASSWORD"; PW admin "$RLS_ALICE_PASSWORD"
  S admin "\\password rls_bob_lyon" 1; PW admin "$RLS_BOB_PASSWORD"; PW admin "$RLS_BOB_PASSWORD"
  S admin "\\password rls_chloe_paris" 1; PW admin "$RLS_CHLOE_PASSWORD"; PW admin "$RLS_CHLOE_PASSWORD"
  S admin "GRANT rls_commercial TO rls_alice_bordeaux, rls_bob_lyon, rls_chloe_paris;"
  S admin "INSERT INTO atelier_rls.affectations (utilisateur, agence_id) VALUES ('rls_alice_bordeaux', 1), ('rls_bob_lyon', 2), ('rls_chloe_paris', 3);"
  S admin "SELECT f.utilisateur, a.nom AS agence FROM atelier_rls.affectations f JOIN atelier_rls.agences a ON a.id = f.agence_id ORDER BY a.id;"
  ;;
e6)
  etape admin "ETAPES 6 et 7 - Permissions classiques et RLS des affectations"
  S admin "REVOKE ALL ON ALL TABLES IN SCHEMA atelier_rls FROM PUBLIC;"
  S admin "REVOKE ALL ON ALL SEQUENCES IN SCHEMA atelier_rls FROM PUBLIC;"
  S admin "GRANT CONNECT ON DATABASE nova_services TO rls_commercial;"
  S admin "GRANT USAGE ON SCHEMA atelier_rls TO rls_commercial;"
  S admin "GRANT SELECT ON atelier_rls.agences TO rls_commercial;"
  S admin "GRANT SELECT ON atelier_rls.affectations TO rls_commercial;"
  S admin "GRANT SELECT, INSERT, UPDATE ON atelier_rls.clients TO rls_commercial;"
  S admin "GRANT USAGE ON SEQUENCE atelier_rls.clients_id_seq TO rls_commercial;"
  S admin "ALTER TABLE atelier_rls.affectations ENABLE ROW LEVEL SECURITY;"
  S admin "CREATE POLICY affectation_personnelle ON atelier_rls.affectations FOR SELECT TO rls_commercial USING (utilisateur = current_user);"
  ;;
e8)
  etape commercial "ETAPE 8 - Alice avant la RLS sur les clients"
  connecter rls_alice_bordeaux "$RLS_ALICE_PASSWORD"
  S commercial "SELECT session_user, current_user, current_database();"
  S commercial "SELECT * FROM atelier_rls.affectations;"
  S commercial "SELECT id, agence_id, nom FROM atelier_rls.clients ORDER BY id;"
  ;;
e9)
  etape admin "ETAPE 9 - Activation de la RLS sur les clients"
  S admin "ALTER TABLE atelier_rls.clients ENABLE ROW LEVEL SECURITY;"
  etape commercial "ETAPE 9 - Alice après activation, sans politique"
  S commercial "SELECT * FROM atelier_rls.clients;"
  ;;
e10)
  etape admin "ETAPE 10 - Politiques de lecture, d'insertion et de modification"
  S admin "CREATE POLICY clients_lecture_agence ON atelier_rls.clients FOR SELECT TO rls_commercial USING ($POL);"
  S admin "CREATE POLICY clients_insertion_agence ON atelier_rls.clients FOR INSERT TO rls_commercial WITH CHECK ($POL);"
  S admin "CREATE POLICY clients_modification_agence ON atelier_rls.clients FOR UPDATE TO rls_commercial USING ($POL) WITH CHECK ($POL);"
  S admin "\\d atelier_rls.clients"
  ;;
e11a)
  etape commercial "ETAPE 11.1 - Lecture avec Alice (Bordeaux)"
  S commercial "SELECT current_user;"
  S commercial "SELECT id, agence_id, nom FROM atelier_rls.clients ORDER BY id;"
  S commercial "SELECT * FROM atelier_rls.clients WHERE agence_id = 2;"
  S commercial "SELECT * FROM atelier_rls.clients WHERE true;"
  ;;
e11b)
  etape commercial "ETAPE 11.2 - Lecture avec Bob (Lyon)"
  S commercial "\\q" 2
  connecter rls_bob_lyon "$RLS_BOB_PASSWORD"
  S commercial "SELECT current_user;"
  S commercial "SELECT id, agence_id, nom FROM atelier_rls.clients ORDER BY id;"
  ;;
e11c)
  etape commercial "ETAPE 11.3 - Lecture avec Chloé (Paris)"
  S commercial "\\q" 2
  connecter rls_chloe_paris "$RLS_CHLOE_PASSWORD"
  S commercial "SELECT current_user;"
  S commercial "SELECT id, agence_id, nom FROM atelier_rls.clients ORDER BY id;"
  ;;
e12)
  etape commercial "ETAPE 12 - Insertions avec Alice"
  S commercial "\\q" 2
  connecter rls_alice_bordeaux "$RLS_ALICE_PASSWORD"
  S commercial "SELECT current_user;"
  S commercial "INSERT INTO atelier_rls.clients (agence_id, nom, email) VALUES (1, 'Nouveau client Bordeaux', 'nouveau.bordeaux@example.test') RETURNING id, agence_id, nom;"
  S commercial "SELECT id, agence_id, nom FROM atelier_rls.clients ORDER BY id;"
  S commercial "INSERT INTO atelier_rls.clients (agence_id, nom, email) VALUES (2, 'Client interdit', 'interdit@example.test');"
  ;;
e13)
  etape commercial "ETAPE 13 - Modifications et transfert avec Alice"
  S commercial "UPDATE atelier_rls.clients SET email = 'contact.bordeaux.a@example.test' WHERE nom = 'Client Bordeaux A' RETURNING id, agence_id, nom, email;"
  S commercial "UPDATE atelier_rls.clients SET email = 'modification.interdite@example.test' WHERE agence_id = 2 RETURNING id, agence_id, nom;"
  S commercial "UPDATE atelier_rls.clients SET agence_id = 2 WHERE nom = 'Client Bordeaux A' RETURNING id, agence_id, nom;"
  S commercial "SELECT agence_id, nom, email FROM atelier_rls.clients WHERE nom = 'Client Bordeaux A';"
  ;;
e14)
  etape commercial "ETAPE 14 - Alice tente de changer son agence"
  S commercial "UPDATE atelier_rls.affectations SET agence_id = 2 WHERE utilisateur = current_user;"
  S commercial "SELECT * FROM atelier_rls.affectations;"
  ;;
e15)
  etape admin "ETAPE 15 - Comptes privilégiés"
  S admin "SELECT id, agence_id, nom FROM atelier_rls.clients ORDER BY id;"
  S admin "SELECT rolname, rolsuper, rolbypassrls FROM pg_roles WHERE rolname IN ('nova_admin', 'rls_alice_bordeaux', 'rls_bob_lyon', 'rls_chloe_paris') ORDER BY rolname;"
  S admin "SELECT c.relname AS table_nom, pg_get_userbyid(c.relowner) AS proprietaire, c.relrowsecurity AS rls_active, c.relforcerowsecurity AS rls_forcee FROM pg_class AS c JOIN pg_namespace AS n ON n.oid = c.relnamespace WHERE n.nspname = 'atelier_rls' AND c.relname IN ('clients', 'affectations');"
  ;;
e16a)
  etape admin "ETAPE 16 - Bonus : retrait de l'affectation d'Alice"
  S admin "DELETE FROM atelier_rls.affectations WHERE utilisateur = 'rls_alice_bordeaux';"
  etape commercial "ETAPE 16 - Bonus : Alice sans affectation"
  S commercial "SELECT * FROM atelier_rls.clients;"
  S commercial "INSERT INTO atelier_rls.clients (agence_id, nom, email) VALUES (1, 'Client sans affectation', 'sans.affectation@example.test');"
  ;;
e16b)
  etape admin "ETAPE 16 - Bonus : affectation restaurée"
  S admin "INSERT INTO atelier_rls.affectations (utilisateur, agence_id) VALUES ('rls_alice_bordeaux', 1);"
  etape commercial "ETAPE 16 - Bonus : Alice après restauration"
  S commercial "SELECT id, agence_id, nom FROM atelier_rls.clients ORDER BY id;"
  ;;
e17)
  etape admin "ETAPE 17 - Contrôle des politiques"
  S admin "\\x on"
  S admin "SELECT schemaname, tablename, policyname, roles, cmd, qual AS condition_using, with_check AS condition_with_check FROM pg_policies WHERE schemaname = 'atelier_rls' ORDER BY tablename, policyname;"
  S admin "\\x off"
  ;;
fin)
  for s in admin commercial; do archive "$s"; rm -f "$P/lbl_$s"; done
  S commercial "\\q" 1; S admin "\\q" 1; tmux kill-server
  ls -l "$P"
  ;;
esac
