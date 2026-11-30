#!/bin/bash
# TP4 partie 1 - Plans d'exécution et index (étapes 1 à 12). Dans la VM, depuis ~/nova-services-db.
cd ~/nova-services-db
export TZ=Europe/Paris
titre() { echo; echo "################ $1 ################"; }
sql() { echo; echo "===== $1 ====="; docker compose exec -T postgres psql -U nova_admin -d nova_services -e -c "$2" 2>&1; }

Q_CLIENT="EXPLAIN (ANALYZE, BUFFERS) SELECT id, client_id, date_commande, montant FROM atelier_perf.commandes WHERE client_id = 42;"
Q_DERNIERES="EXPLAIN (ANALYZE, BUFFERS) SELECT id, client_id, date_commande, montant FROM atelier_perf.commandes WHERE client_id = 42 AND date_commande >= TIMESTAMP '2026-07-01' ORDER BY date_commande DESC LIMIT 5;"

mesurer() { # mesurer <libellé> <requête> : 1 préparation + 3 mesures
  sql "$1 - exécution de préparation" "$2" >/dev/null
  for i in 1 2 3; do
    out=$(docker compose exec -T postgres psql -U nova_admin -d nova_services -e -c "$2" 2>&1)
    echo; echo "===== $1 - mesure $i ====="; echo "$out"
    t=$(echo "$out" | grep -oP 'Execution Time: \K[0-9.]+')
    echo "MESURE|$1|$i|$t" >> /tmp/tp4_mesures.txt
  done
}
rm -f /tmp/tp4_mesures.txt

titre "ETAPE 1 - Environnement ($(date '+%F %T'))"
sql "Identité" "SELECT current_database() AS base, session_user AS compte, version() AS version_postgresql;"

titre "ETAPE 2 - Table de travail"
sql "Schéma" "CREATE SCHEMA atelier_perf;"
sql "Table" "CREATE TABLE atelier_perf.commandes (id BIGINT GENERATED ALWAYS AS IDENTITY PRIMARY KEY, client_id INTEGER NOT NULL, date_commande TIMESTAMP NOT NULL, statut VARCHAR(20) NOT NULL, montant NUMERIC(10, 2) NOT NULL, commentaire TEXT NOT NULL, CONSTRAINT perf_montant_positif CHECK (montant >= 0), CONSTRAINT perf_statut_valide CHECK (statut IN ('en_attente', 'validee', 'expediee')));"

titre "ETAPE 3 - 200 000 commandes fictives"
sql "Génération" "INSERT INTO atelier_perf.commandes (client_id, date_commande, statut, montant, commentaire) SELECT (g % 1000) + 1, TIMESTAMP '2026-01-01 00:00:00' + (g % 365) * INTERVAL '1 day' + (g % 86400) * INTERVAL '1 second', CASE WHEN g % 3 = 0 THEN 'en_attente' WHEN g % 3 = 1 THEN 'validee' ELSE 'expediee' END, ((g % 50000) + 100)::NUMERIC / 100, repeat('Commande fictive pour le TP. ', 5) FROM generate_series(1, 200000) AS serie(g);"
sql "Vérification" "SELECT COUNT(*) AS nombre_commandes, COUNT(DISTINCT client_id) AS nombre_clients FROM atelier_perf.commandes;"
sql "Client 42" "SELECT COUNT(*) AS commandes_client_42 FROM atelier_perf.commandes WHERE client_id = 42;"

titre "ETAPE 4 - Statistiques et stockage initial"
sql "ANALYZE" "ANALYZE atelier_perf.commandes;"
TAILLES="SELECT pg_size_pretty(pg_table_size('atelier_perf.commandes')) AS taille_table, pg_size_pretty(pg_indexes_size('atelier_perf.commandes')) AS taille_index, pg_size_pretty(pg_total_relation_size('atelier_perf.commandes')) AS taille_totale;"
sql "Tailles initiales" "$TAILLES"
sql "Index existants" "SELECT indexname, indexdef FROM pg_indexes WHERE schemaname = 'atelier_perf' AND tablename = 'commandes' ORDER BY indexname;"

titre "ETAPE 5 - EXPLAIN vs EXPLAIN ANALYZE"
sql "EXPLAIN (plan estimé)" "EXPLAIN SELECT id, client_id, date_commande, montant FROM atelier_perf.commandes WHERE client_id = 42;"

titre "ETAPE 6 - Mesure AVANT index (client_id = 42)"
mesurer "Recherche client - sans index" "$Q_CLIENT"

titre "ETAPE 7 - Index simple"
sql "Création" "CREATE INDEX idx_perf_commandes_client ON atelier_perf.commandes (client_id);"
sql "ANALYZE" "ANALYZE atelier_perf.commandes;"
sql "Index présents" "SELECT indexname, indexdef FROM pg_indexes WHERE schemaname = 'atelier_perf' AND tablename = 'commandes' ORDER BY indexname;"

titre "ETAPE 8 - Mesure APRES index simple"
mesurer "Recherche client - index simple" "$Q_CLIENT"

titre "ETAPE 9.1 - 5 dernières commandes, index simple seul"
mesurer "Dernières commandes - index simple" "$Q_DERNIERES"

titre "ETAPE 9.2 - Index composé"
sql "Création" "CREATE INDEX idx_perf_commandes_client_date ON atelier_perf.commandes (client_id, date_commande DESC);"
sql "ANALYZE" "ANALYZE atelier_perf.commandes;"

titre "ETAPE 9.3 - 5 dernières commandes, index composé"
mesurer "Dernières commandes - index composé" "$Q_DERNIERES"

titre "ETAPE 10 - Quand un index n'aide pas"
sql "SUM(montant)" "EXPLAIN (ANALYZE, BUFFERS) SELECT SUM(montant) FROM atelier_perf.commandes;"

titre "ETAPE 11 - Coût des index"
sql "Taille de chaque index" "SELECT indexrelname AS index_nom, pg_size_pretty(pg_relation_size(indexrelid)) AS taille FROM pg_stat_user_indexes WHERE schemaname = 'atelier_perf' AND relname = 'commandes' ORDER BY pg_relation_size(indexrelid) DESC;"
sql "Tailles après index" "$TAILLES"

titre "ETAPE 12 - Maintenance"
sql "autovacuum" "SHOW autovacuum;"
sql "VACUUM" "VACUUM (ANALYZE) atelier_perf.commandes;"

titre "RECAPITULATIF DES MESURES (Execution Time, ms)"
cat /tmp/tp4_mesures.txt
