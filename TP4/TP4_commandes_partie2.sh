#!/bin/bash
# TP4 partie 2 - Tablespace (étapes 13 à 17). Dans la VM, depuis ~/nova-services-db, après mise à jour de compose.yaml.
cd ~/nova-services-db
export TZ=Europe/Paris
titre() { echo; echo "################ $1 ################"; }
sql() { echo; echo "===== $1 ====="; docker compose exec -T postgres psql -U nova_admin -d nova_services -e -c "$2" 2>&1; }

EMPLACEMENTS="SELECT c.relname AS objet, CASE c.relkind WHEN 'r' THEN 'table' WHEN 'i' THEN 'index' END AS type_objet, t.spcname AS tablespace_effectif FROM pg_class AS c JOIN pg_namespace AS n ON n.oid = c.relnamespace JOIN pg_database AS d ON d.datname = current_database() JOIN pg_tablespace AS t ON t.oid = CASE WHEN c.reltablespace = 0 THEN d.dattablespace ELSE c.reltablespace END WHERE n.nspname = 'atelier_perf' AND c.relkind IN ('r', 'i') ORDER BY type_objet, objet;"
Q_DERNIERES="EXPLAIN (ANALYZE, BUFFERS) SELECT id, client_id, date_commande, montant FROM atelier_perf.commandes WHERE client_id = 42 AND date_commande >= TIMESTAMP '2026-07-01' ORDER BY date_commande DESC LIMIT 5;"

titre "ETAPE 13 - Nouveau volume ($(date '+%F %T'))"
echo "\$ grep -n tablespace compose.yaml"; grep -n tablespace compose.yaml
echo "\$ docker compose up -d"; docker compose up -d 2>&1
echo "Attente de l'état healthy..."
for i in $(seq 1 30); do
  st=$(docker inspect -f '{{.State.Health.Status}}' nova-services-db-postgres-1 2>/dev/null)
  [ "$st" = "healthy" ] && break; sleep 2
done
echo "\$ docker compose ps"; docker compose ps --format '{{.Service}} : {{.Status}}'
echo "\$ docker volume ls"; docker volume ls | grep nova
docker compose exec -u root postgres chown postgres:postgres /var/lib/postgresql/tablespaces/atelier
docker compose exec -u root postgres chmod 700 /var/lib/postgresql/tablespaces/atelier
echo "\$ ls -ld /var/lib/postgresql/tablespaces/atelier"
docker compose exec postgres ls -ld /var/lib/postgresql/tablespaces/atelier
sql "Données toujours présentes après recréation" "SELECT COUNT(*) FROM atelier_perf.commandes;"

titre "ETAPE 14 - Création du tablespace"
sql "CREATE TABLESPACE" "CREATE TABLESPACE tp4_stockage OWNER nova_admin LOCATION '/var/lib/postgresql/tablespaces/atelier';"
sql "Vérification" "SELECT spcname AS tablespace, pg_tablespace_location(oid) AS emplacement FROM pg_tablespace WHERE spcname = 'tp4_stockage';"

titre "ETAPE 15 - Déplacement de l'index composé puis de la table"
sql "ALTER INDEX" "ALTER INDEX atelier_perf.idx_perf_commandes_client_date SET TABLESPACE tp4_stockage;"
sql "Emplacement de l'index" "SELECT c.relname AS objet, t.spcname AS tablespace, pg_relation_filepath(c.oid) AS chemin_relatif FROM pg_class AS c JOIN pg_namespace AS n ON n.oid = c.relnamespace LEFT JOIN pg_tablespace AS t ON t.oid = c.reltablespace WHERE n.nspname = 'atelier_perf' AND c.relname = 'idx_perf_commandes_client_date';"
sql "ALTER TABLE" "ALTER TABLE atelier_perf.commandes SET TABLESPACE tp4_stockage;"
sql "Emplacement de tous les objets" "$EMPLACEMENTS"
echo "\$ du -sh /var/lib/postgresql/tablespaces/atelier"
docker compose exec postgres du -sh /var/lib/postgresql/tablespaces/atelier

titre "ETAPE 16 - Vérifications après déplacement"
sql "Total" "SELECT COUNT(*) FROM atelier_perf.commandes;"
sql "Client 42" "SELECT COUNT(*) FROM atelier_perf.commandes WHERE client_id = 42;"
sql "Requête optimisée (préparation)" "$Q_DERNIERES" >/dev/null
sql "Requête optimisée" "$Q_DERNIERES"

titre "ETAPE 17 - Retour au stockage initial"
sql "Table -> pg_default" "ALTER TABLE atelier_perf.commandes SET TABLESPACE pg_default;"
sql "Index -> pg_default" "ALTER INDEX atelier_perf.idx_perf_commandes_client_date SET TABLESPACE pg_default;"
sql "Emplacement de tous les objets" "$EMPLACEMENTS"
sql "DROP TABLESPACE" "DROP TABLESPACE tp4_stockage;"
sql "Vérification (aucune ligne attendue)" "SELECT spcname FROM pg_tablespace WHERE spcname = 'tp4_stockage';"

titre "ETAT FINAL ($(date '+%F %T'))"
sql "atelier_perf conservé" "SELECT COUNT(*) AS commandes, COUNT(DISTINCT client_id) AS clients FROM atelier_perf.commandes;"
sql "Index conservés" "SELECT indexname FROM pg_indexes WHERE schemaname = 'atelier_perf' ORDER BY 1;"
sql "Schéma ventes intact" "SELECT 'clients' AS t, COUNT(*) FROM ventes.clients UNION ALL SELECT 'lignes_commande', COUNT(*) FROM ventes.lignes_commande;"
